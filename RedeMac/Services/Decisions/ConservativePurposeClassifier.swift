import Foundation

/// Recognizes clear artifact requests, quoted speech and explicit corrections.
enum ConservativePurposeClassifier {
    private static let writingCommand =
        #"(?:(?:bitte|please|kannst du|könntest du|can you|could you) )?"#
        + #"(?:schreibe?|erstelle?|verfasse?|formuliere?|entwirf|draft|write|compose|create|generate) "#
        + #"(?:(?:mir|uns|me|us) )?"#
    private static let framing =
        #"(?:(?:bitte|please) )?(?:(?:ein(?:e[nr]?)?|a|an|the|den|die|das) )?"#
        + #"(?:(?:kurze?[nr]?|freundliche?[nr]?|höfliche?[nr]?|short|friendly|polite),? ){0,2}"#
    private static let trailingCommand =
        #"(?:^|[.!?;,]\s+|\b(?:und|and) )(?:bitte |please )?"#
        + #"(?:(?:mach(?:e)?|formuliere|schreibe?) (?:mir )?(?:daraus|das als)|(?:turn|make) (?:that|this|it) into) "#
    private static let artifact = [
        (DictationPurpose.aiPrompt, #"(?:ki[- ]|ai[- ])?(?:system[- ]?)?prompt\b"#),
        (.email, #"(?:e[- ]?)?mail\b"#),
        (.social,
         #"(?:linkedin|instagram|facebook|tiktok|social[- ]media) ?[- ]?(?:post|beitrag|caption|story|reel)\b"#)
    ]

    static func classify(_ transcript: String, destination: PasteContextCategory?) -> DictationPurpose {
        if EnglishRequest.matches(transcript) { return .english }
        if let purpose = explicitPurpose(in: transcript) { return purpose }
        guard destination != .chat, !isQuotedStatement(transcript) else { return .other }
        let namedRecipient =
            #"^(?i:(?:bitte |please )?(?:schreibe?|write to) )\p{Lu}[\p{L}’'’-]+(?: \p{Lu}[\p{L}’'’-]+)?"#
            + #"(?i:,? (?:dass|that)\b)"#
        let formalGreeting = #"^(?:sehr geehrte[rn]? |guten tag (?:herr|frau) )"#
        let isNamedMessage = transcript.range(of: namedRecipient, options: .regularExpression) != nil
        let isMailGreeting = matches(transcript, formalGreeting)
            || (destination == .email && matches(transcript, #"^(?:hallo|hi|dear) \p{L}+[,\s]"#))
        return isNamedMessage || isMailGreeting ? .email : .other
    }

    private static func explicitPurpose(in transcript: String) -> DictationPurpose? {
        if let correction = explicitCorrection(in: transcript) { return correction }
        let startingPurpose = explicitPurpose(in: transcript, after: "^" + writingCommand + framing)
            ?? explicitPurpose(in: transcript, after: #"^(?:als |as )?"#, requiresQualifier: true)
        // Do not guess if two explicit artifacts disagree or an apparent correction is quoted.
        let correction = trailingPurpose(in: transcript)
        if let startingPurpose, let correction, startingPurpose != correction { return nil }
        return correction ?? startingPurpose
    }

    static func isQuotedStatement(_ text: String) -> Bool {
        matches(text, #"^(?:ich zitiere|i quote)\s*:\s*["„“«][^"„“”«»]*["“”»][.!?]?$"#)
    }

    /// Honor an explicit change of artifact when the model has latched onto the opening request.
    static func explicitCorrection(in text: String) -> DictationPurpose? {
        guard !text.contains(where: { "\"„“”«»".contains($0) }) else { return nil }
        let marker = #"[.!?;,]\s+(?:nein|korrektur|no|actually)[,:]?\s+"#
        let newRequest = #"(?:(?:ich (?:brauche|möchte|will)|i (?:need|want)) |"#
            + writingCommand + ")"
        return explicitPurpose(in: text, after: marker + newRequest + framing)
    }

    private static func trailingPurpose(in text: String) -> DictationPurpose? {
        guard !text.contains(where: { "\"„“”«»".contains($0) }) else { return nil }
        return explicitPurpose(in: text, after: trailingCommand + framing)
    }

    private static func explicitPurpose(
        in text: String, after prefix: String, requiresQualifier: Bool = false
    ) -> DictationPurpose? {
        let matches = artifact.filter { purpose, cue in
            let qualifier = requiresQualifier && purpose != .social ? #" (?:an|für|to|for)\b"# : ""
            return Self.matches(text, prefix + cue + qualifier)
        }
        return matches.count == 1 ? matches.first?.0 : nil
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
