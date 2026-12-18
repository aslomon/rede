import Foundation
import FoundationModels
#if canImport(UIKit)
import UIKit
#endif

/// The only field metadata eligible for routing. Never collect host identity or surrounding text.
enum WritingDestination: String, Codable, Sendable {
    case standard, send, social, literal

    #if canImport(UIKit)
    init(type: UIKeyboardType, action: UIReturnKeyType) {
        switch type {
        case .URL, .emailAddress, .webSearch, .phonePad, .numberPad, .decimalPad,
             .asciiCapableNumberPad, .namePhonePad, .numbersAndPunctuation: self = .literal
        case .twitter: self = .social
        default:
            switch action {
            case .search, .google, .yahoo: self = .literal
            case .send: self = .send
            default: self = .standard
            }
        }
    }
    #endif
}

/// Run once on the final transcript, including late corrections and drafting instructions.
enum ModeDecision {
    private static let choices = [
        ["value": "dictation", "description": "Already worded text, ordinary chat, notes or uncertainty."],
        ["value": "english", "description": "Explicit request to translate this message into English."],
        ["value": "mail", "description": "Email or instructions to compose a private message to a person."],
        ["value": "prompt", "description": "A task or prompt intended for an AI, not a request to draft a message."],
        ["value": "social", "description": "A public post, caption or announcement on a social network."]
    ]

    private static func instructions(_ field: WritingDestination) -> String {
        """
        Classify the intended final output of the entire dictation. Respect late changes of mind.
        Instructions to draft an email or message, including tone, are mail, not an AI prompt.
        An explicit request for a prompt about email is prompt. Mentioning email alone is not mail.
        "Schreib Lisa, dass ich später komme" and "turn this into a short email to John" are mail.
        A direct request to a friend like 'Schreib mir wenn du da bist' is dictation. If unsure use dictation.
        English words, names or a mention of English are not a translation request. Only choose english
        if the speaker asks to translate their words into English. A prompt about translation stays prompt.
        A recipient asked to translate a file is not a request to translate the dictation.
        Field hint: \(field.rawValue). A send key may mean chat. The hint never overrides spoken intent.
        """
    }

    static func choose(_ requested: WritingMode, words: String, field: WritingDestination,
                       cloud: CloudPermit?) async throws -> WritingMode {
        guard requested == .automatic else { return requested }
        guard field != .literal else { return .dictation }
        do {
            try Task.checkCancellation()
            if let cloud { return try await remote(words, field, cloud) }
            if SystemLanguageModel.default.isAvailable {
                let mode = try await local(words, field)
                if let mode {
                    if mode == .dictation {
                        return SpeechModeRouter.draftingRequest(words) ?? .dictation
                    }
                    return mode
                }
            }
        } catch {
            try Task.checkCancellation()
            if let cloud, !cloud.allowed() { throw CloudPermit.Failure.unavailable }
        }
        // Unavailable models, refused or malformed answers never get to supply generated text.
        return SpeechModeRouter.resolve(.automatic, words: words)
    }

    private static func mode(_ label: String) -> WritingMode? {
        switch label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "dictation": .dictation
        case "english": .english
        case "mail": .mail
        case "prompt": .prompt
        case "social": .social
        default: nil
        }
    }

    private static func local(_ words: String, _ field: WritingDestination) async throws -> WritingMode? {
        let session = LanguageModelSession(instructions: instructions(field) + """

            Output exactly one word. Valid answers:
            dictation = literal wording or notes, mail = private correspondence,
            english = translate the message into English, social = public post, prompt = AI task.
            Do not write or answer the message.
            """)
        #if compiler(>=6.4)
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 12)
        #else
        let options = GenerationOptions(sampling: .greedy, maximumResponseTokens: 12)
        #endif
        let answer = try await session.respond(to: "Transcript:\n\(words)", options: options)
        return mode(answer.content)
    }

    private static func remote(_ words: String, _ field: WritingDestination,
                               _ cloud: CloudPermit) async throws -> WritingMode {
        let options = choices.compactMap { option -> DecisionChoiceOption? in
            guard let label = option["value"] else { return nil }
            return DecisionChoiceOption(value: .string(label), description: option["description"])
        }
        let question = DecisionChoiceQuestion(name: "writing_mode", instructions: instructions(field),
                                              choices: options)
        let transport = OpenAIDecisionsTransport(isRemoteAllowed: cloud.allowed, apiKey: { cloud.key })
        let client = DecisionsClient(isRemoteAllowed: cloud.allowed, transport: { try await transport.send($0) })
        let result = try await client.choose(input: words, question: question)
        guard cloud.allowed() else { throw CloudPermit.Failure.unavailable }
        guard case .choice(let answer) = result, case .string(let label) = answer.choice,
              answer.confidence >= 0.65,
              let selected = answer.probabilities.first(where: { $0.value == answer.choice }),
              answer.probabilities.allSatisfy({ $0.value == answer.choice
                  || $0.probability + 0.1 <= selected.probability }) else {
            return SpeechModeRouter.draftingRequest(words) ?? .dictation
        }
        if label == "dictation" { return SpeechModeRouter.draftingRequest(words) ?? .dictation }
        return mode(label) ?? .dictation
    }
}
