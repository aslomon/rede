import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// This router has no credentials, network transport, tools or persistent model session.
struct LocalPurposeRouter: PurposeRouting {
    private static let timeout: Duration = .seconds(4)
    private static let maximumDictationBytes = 6000

    static var isAppleIntelligenceAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    func route(_ context: DecisionContext) async -> PurposeDecision {
        if Task.isCancelled { return .neutral(.cancelled) }
        let transcript = PurposeRoutingInput.cleaned(context.dictatedText)
        if EnglishRequest.matches(transcript) {
            return PurposeDecision(purpose: .english, confidence: nil, neutralReason: nil)
        }
        guard transcript.split(whereSeparator: \.isWhitespace).count >= 3 else { return .neutral(.tooShort) }

        let destination = context.destination
        let purpose = transcript.utf8.count <= Self.maximumDictationBytes
            ? await Self.applePurpose(transcript, destination: destination) : nil
        if Task.isCancelled { return .neutral(.cancelled) }
        let isQuote = ConservativePurposeClassifier.isQuotedStatement(transcript)
        let correction = ConservativePurposeClassifier.explicitCorrection(in: transcript)
        let resolved = isQuote ? .other : correction ?? purpose
            ?? ConservativePurposeClassifier.classify(transcript, destination: destination)
        return PurposeDecision(
            purpose: resolved, confidence: nil, neutralReason: nil)
    }

    private static func applePurpose(
        _ transcript: String, destination: PasteContextCategory?
    ) async -> DictationPurpose? {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), isAppleIntelligenceAvailable {
            let operation = BoundedContextOperation<DictationPurpose?> {
                try? await classifyWithAppleIntelligence(transcript, destination: destination)
            }
            return await operation.value(timeout: timeout) ?? nil
        }
        #endif
        return nil
    }

    #if canImport(FoundationModels)
    @available(macOS 26, *)
    static func classifyWithAppleIntelligence(
        _ transcript: String, destination: PasteContextCategory?
    ) async throws -> DictationPurpose? {
        try Task.checkCancellation()
        let session = LanguageModelSession(
            model: .default, instructions: ApplePurposeAssessment.instructions)
        // A mail destination can corroborate an addressed draft. It cannot turn a topic into a request.
        let isMailDraft = destination == .email
            && ConservativePurposeClassifier.classify(transcript, destination: destination) == .email
        let hint = isMailDraft ? "The destination is a mail app.\n" : ""
        #if compiler(>=6.4)
        let options = GenerationOptions(samplingMode: .greedy)
        #else
        let options = GenerationOptions(sampling: .greedy)
        #endif
        let response = try await session.respond(
            to: "\(hint)Transcript: \(transcript)",
            generating: ApplePurposeAssessment.self, options: options)
        let purpose = response.content.artifact.purpose
        if purpose == .other { return .other }
        let evidence = response.content.evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !evidence.isEmpty, transcript.range(of: evidence, options: .caseInsensitive) != nil else {
            return nil
        }
        return purpose
    }
    #endif
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
private enum ApplePurpose {
    case ordinaryText
    case recipientEmail
    case instructionForAI
    case publicSocialPost

    var purpose: DictationPurpose {
        switch self {
        case .ordinaryText: return .other
        case .recipientEmail: return .email
        case .instructionForAI: return .aiPrompt
        case .publicSocialPost: return .social
        }
    }
}

@available(macOS 26, *)
@Generable
private struct ApplePurposeAssessment {
    @Guide(description: "Quote brief evidence of the requested output. Leave empty if unclear.")
    var evidence: String
    @Guide(description: "Use ordinaryText unless a specific output is requested or clearly implied.")
    var artifact: ApplePurpose

    static let instructions = """
        Identify what text the speaker wants to end up with. Read the entire transcript. If they change \
        their mind, use the final request. Return one class only.
        recipientEmail: a draft or recognizable email-style correspondence to a recipient.
        instructionForAI: a prompt for an AI, even if its subject is to write or organize emails.
        publicSocialPost: a post intended for a social-media platform.
        ordinaryText: regular speech, a conversation, a quote, a description, a note, or any unclear case.
        Mentioning an email does not make ordinary speech an email. Mentioning a task does not make \
        speech an AI prompt. Never classify quoted words as a new request.
        "Schreib Anna, dass ich später komme, bitte freundlich" -> recipientEmail.
        "Erstelle einen Prompt zum Beantworten von Mails" -> instructionForAI.
        "Ich habe meine Mails heute schon beantwortet." -> ordinaryText.
        "Schreib mir, wenn du ankommst" -> ordinaryText.
        "Wir eröffnen im Mai. Mach daraus einen Instagram-Post." -> publicSocialPost.
        """
}
#endif
