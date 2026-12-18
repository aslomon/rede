import Foundation

/// Offline fallback for unavailable models. Read late drafting requests before the opening words.
enum SpeechModeRouter {
    static func resolve(_ requested: WritingMode, words: String) -> WritingMode {
        guard requested == .automatic else { return requested }
        let text = words.lowercased()
            .replacingOccurrences(of: "e-mail", with: "email")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
        if let explicit = draftingRequest(text) { return explicit }
        return infer(text)
    }

    static func draftingRequest(_ words: String) -> WritingMode? {
        let text = words.lowercased().replacingOccurrences(of: "e-mail", with: "email")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
        let closing = String(text.suffix(240))
        let directive = #"\b(?:mach(?:e)? (?:daraus|das)|formuliere?(?: mir| das)?|"#
            + #"(?:als kurze|als freundliche)|turn (?:it|this) into) (?:bitte )?(?:eine?n? |an? )?"#
            + #"(?:(?:kurze|kurzen|freundliche|höfliche|short|brief|polite|friendly) ){0,2}"#
        if matches(closing, directive + #"(?:e ?mail|mail)\b"#) { return .mail }
        if matches(closing, directive + #"(?:(?:ki|ai) )?prompt\b"#) { return .prompt }
        let post = #"(?:linkedin|instagram|social media|tweet|post|beitrag|caption|reel|story)\b"#
        if matches(closing, directive + post) { return .social }
        let target = #"(?:ins englische|auf englisch)"#
        let translate = #"(?:übersetze? (?:mir |das |dies |es |folgendes |bitte )*"# + target
            + #"|translate (?:this )?(?:to|into) english)"#
        if matches(text, #"^(?:bitte )?"# + translate + #"\b"#)
            || matches(closing, #"\b"# + translate + #"(?: bitte)?$"#)
            || matches(closing, #"\b"# + target + #" übersetzen$"#) { return .english }
        let named = #"^(?:bitte )?schreibe? (?:bitte )?(?:an )?(?!(?:mir|uns|dir|ihm|ihr) )"#
            + #"(?:(?:herrn?|frau) )?\p{L}+ (?:dass|ich|wir|er|sie)\b"#
        if matches(text, named) { return .mail }
        return nil
    }

    private static func infer(_ text: String) -> WritingMode {
        let intro = String(text.prefix(125))
        let prefix = #"^(?:(?:bitte|please|kannst du|könntest du|can you|würdest du|ich möchte|ich brauche) )?"#
            + #"(?:(?:mir|uns|bitte) ){0,2}"#
        let action = #"(?:schreibe?|erstelle?|mache?|generiere?|verfasse?|formuliere?|entwirf|"#
            + #"write|create|draft|make|compose|generate)\b"#
        let command = matches(intro, prefix + action)
        let request = command || matches(intro, prefix + #"(?:ein|eine|einen|den|die|das) .{0,55}"#
            + #"(?:schreiben|erstellen|formulieren|verfassen|entwerfen)\b"#)
        let role = #"^(?:(?:als |mein |neuer )?prompt|du bist (?:ab jetzt |ein |eine |mein |meine )|"#
            + #"act as |you are (?:a |an |my ))\b"#
        let post = #"^(?:als )?(?:linkedin|instagram|facebook|tiktok|social media|insta) ?"#
            + #"(?:post|beitrag|caption|reel|story)\b"#
        let signature = #"\b(?:mit freundlichen grüßen|beste grüße|viele grüße|liebe grüße|"#
            + #"kind regards|best regards|yours sincerely)\b(?: \w+){0,4}$"#
        let task = #"(?:analysiere|erkläre? mir|summarize|fasse .{0,70}zusammen|übersetze|"#
            + #"translate|vergleiche|entwickle|optimiere)\b"#
        let prompt = #"\b(?:prompt|systemprompt|system prompt|ki anweisung)\b"#
        let social = #"\b(?:linkedin|instagram|tiktok|tweet|social media|facebook|insta|bluesky|threads)\b"#
        let mail = #"\b(?:mail|email|e mail)\b"#
        if matches(intro, role) { return .prompt }
        if request, let intent = earliestCue(in: intro, prompt: prompt, mail: mail, social: social) {
            return intent
        }
        if matches(intro, post)
            || matches(intro, #"^(?:als )?(?:tweet|post für |beitrag für |post auf |caption für )\b"#) {
            return .social
        }
        if matches(intro, #"^(?:als )?(?:e ?mail|mail) (?:an|für|to|for)\b"#)
            || matches(intro, #"^(?:sehr geehrte[rn]?|dear |guten tag (?:herr|frau))\b"#)
            || matches(String(text.suffix(100)), signature) { return .mail }
        let deliverable = #"\b(?:programm|funktion|skript|script|code|plan|anleitung|analyse|konzept|"#
            + #"zusammenfassung|checkliste|tabelle|liste|tutorial|summary|algorithmus)\b"#
        if matches(intro, prefix + task) || (command && matches(intro, deliverable)) {
            return .prompt
        }
        return .dictation
    }

    private static func earliestCue(in text: String, prompt: String, mail: String, social: String) -> WritingMode? {
        let cues: [(WritingMode, String)] = [(.prompt, prompt), (.mail, mail), (.social, social)]
        var first: (WritingMode, String.Index)?
        for (mode, pattern) in cues {
            if let range = text.range(of: pattern, options: .regularExpression),
               range.lowerBound < (first?.1 ?? text.endIndex) {
                first = (mode, range.lowerBound)
            }
        }
        return first?.0
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
