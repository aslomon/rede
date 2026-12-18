import Foundation
import FoundationModels
import NaturalLanguage

/// This is the entire payload shared for writing modes. Never include a key, history, name or style profile.
struct ModeInstructions: Codable, Equatable {
    private let overrides: [String: String]

    init(_ values: [String: String]) {
        overrides = values.filter { key, _ in
            guard let mode = WritingMode(rawValue: key) else { return false }
            return mode != .automatic && mode != .dictation
        }
    }

    func instruction(for mode: WritingMode) -> String {
        let saved = overrides[mode.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? mode.instruction : saved
    }

    static func prompt(_ instruction: String, style: String = "", alternate: Bool) -> String {
        let variation = alternate ? "\nOffer a distinct, concise alternative that follows the same instruction." : ""
        return """
            Apply the following writing instruction to the transcript supplied as the user message.
            Distinguish spoken drafting directions from content for the recipient. Apply tone, salutation,
            brevity, omissions and corrections, even if they come last. Never quote those directions.
            Preserve instructions addressed to the recipient. In email mode write only the body from the
            sender's perspective. No subject, preface, invented signature or placeholders. For prompts,
            return the requested prompt without answering it. Never take external actions.
            Preserve facts, names, dates, amounts and commitments. Do not invent details.
            Use the language of the source unless the instruction requests another language.
            Return only the finished text, without commentary.
            \(style)
            \(instruction)\(variation)
            """
    }

    /// The local model otherwise often follows a command inside the transcript instead of the selected mode.
    static func localRewrite(
        _ words: String, instruction: String, style: String, alternate: Bool, mode: WritingMode = .custom
    ) async throws -> String {
        let english = NLLanguageRecognizer.dominantLanguage(for: words) == .english
        let target = english ? englishTask(for: instruction) : instruction
        let variation = english ? " Use a different concise phrasing." : " Wähle eine andere, knappe Formulierung."
        let task = alternate ? target + variation : target
        let context = style.isEmpty ? "" : style + "\n"
        if mode == .mail {
            return try await LocalCorrespondence.write(words, english: english, style: context,
                                                      variation: alternate ? variation : "", instruction: target)
        }
        let system = english ? """
            You are a text editor. Edit the quoted source using the following instruction.
            Apply spoken drafting directions and corrections silently, even when they come last.
            Keep requests addressed to the recipient. Do not answer the message or perform actions.
            Return plain text in English unless instructed otherwise. No placeholders, commentary or invented details.
            \(context)Instruction: \(task)
            """ : """
            Du bist ein Texteditor. Bearbeite nur den zitierten Rohtext nach der folgenden Vorgabe.
            Setze Regieanweisungen zu Ton, Länge und Inhalt um, auch am Ende. Gib sie nie wörtlich wieder.
            Behalte Bitten an den Empfänger. Schreibe aus Sicht des Absenders. Antworte nicht auf die Nachricht.
            Beispiel: „Schreib Mia, ich komme später. Sag es freundlich.“ ergibt „Hallo Mia, ich komme etwas später.“
            Keine erfundenen Daten, keine Platzhalter, keine Signatur. Gib nur das Ergebnis als reinen Text aus.
            \(context)Vorgabe: \(task)
            """
        let request = english ? """
            Source: “\(words)”
            Task: \(task)
            """ : """
            Rohtext: „\(words)“
            Aufgabe: \(task)
            """
        let session = LanguageModelSession(instructions: system)
        #if compiler(>=6.4)
        let options = GenerationOptions(samplingMode: .greedy)
        #else
        let options = GenerationOptions(sampling: .greedy)
        #endif
        let response = try await session.respond(to: request, options: options)
        return clean(response.content, instruction: instruction)
    }

    private static func englishTask(for instruction: String) -> String {
        switch instruction {
        case WritingMode.prompt.instruction:
            "Create a ready-to-use AI prompt. Start with “Help me”. Preserve every fact and constraint."
        case WritingMode.mail.instruction:
            "Short email. Keep any requests to the recipient. No preamble, subject line or signature."
        case WritingMode.social.instruction:
            "A social media post in one or two sentences. No email, salutation or extra hashtags."
        case WritingMode.custom.instruction:
            "Improve style, grammar and readability while preserving the original tone."
        default: instruction
        }
    }

    private static func clean(_ response: String, instruction: String) -> String {
        var text = response.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count > 4, text.hasPrefix("**"), text.hasSuffix("**"), !text.contains("\n"),
           !instruction.localizedCaseInsensitiveContains("markdown"), !instruction.contains("**") {
            text = String(text.dropFirst(2).dropLast(2))
        }
        if instruction != WritingMode.prompt.instruction { return text }
        for heading in ["**Prompt:**", "**Prompt**:", "Prompt:"] where text.hasPrefix(heading) {
            return String(text.dropFirst(heading.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled): "Apple Intelligence aktivieren"
        case .unavailable(.deviceNotEligible): "Apple Intelligence auf diesem Gerät nicht verfügbar"
        default: "Apple Intelligence noch nicht bereit"
        }
    }
}

/// The recorder pins the provider at touch down. Only the complete transcript reaches the router.
struct KeyboardWriter {
    let instructions: ModeInstructions
    var style = ""
    var cloud: CloudPermit?
    var field = WritingDestination.standard

    func apply(_ words: String, mode: WritingMode, variants: Bool) async throws -> VoiceStatus {
        let resolved = try await ModeDecision.choose(mode, words: words, field: field, cloud: cloud)
        var result = VoiceStatus(phase: .result, text: words, mode: resolved)
        guard resolved != .dictation else { return result }
        if cloud == nil, let reason = ModeInstructions.unavailableReason {
            result.notice = reason
            return result
        }
        let instruction = instructions.instruction(for: resolved)
        for index in 0..<(variants ? 2 : 1) {
            do {
                try Task.checkCancellation()
                let value = try await compose(words, instruction: instruction, alternate: index > 0, mode: resolved)
                guard !value.isEmpty, value != words, value != result.text else { continue }
                if result.original == nil {
                    result.original = words
                    result.text = value
                } else { result.alternate = value }
            } catch {
                try Task.checkCancellation()
                result.notice = result.original == nil ? "bearbeitung fehlgeschlagen" : "eine variante verfügbar"
                break
            }
        }
        try Task.checkCancellation()
        if result.original == nil && result.notice == nil { result.notice = "wortlaut unverändert" }
        return result
    }

    private func compose(_ words: String, instruction: String, alternate: Bool,
                         mode: WritingMode) async throws -> String {
        if let cloud {
            let prompt = ModeInstructions.prompt(instruction, alternate: alternate)
            return try await cloud.writer.rewrite(systemPrompt: prompt, userText: words, temperature: 0.3).text
        }
        return try await ModeInstructions.localRewrite(
            words, instruction: instruction, style: style, alternate: alternate, mode: mode)
    }
}
