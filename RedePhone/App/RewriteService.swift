import Foundation
import FoundationModels

struct RewriteService {
    let preferences: WritingPreferences
    let cloud: CloudPermit?

    static var availability: String {
        switch SystemLanguageModel.default.availability {
        case .available: "bereit"
        case .unavailable(.appleIntelligenceNotEnabled): "Apple Intelligence in den einstellungen einschalten"
        case .unavailable(.deviceNotEligible): "auf diesem gerät nicht verfügbar"
        default: "sprachmodell noch nicht bereit"
        }
    }

    func rewrite(_ input: String, mode: WritingMode, instruction: String,
                 alternate: Bool) async throws -> RewriteOutcome {
        let style = [RhythmGuide.current, preferences.authorStyle].filter { !$0.isEmpty }.joined(separator: "\n")
        if let cloud {
            let prompt = ModeInstructions.prompt(instruction, style: style, alternate: alternate, mode: mode)
            let source = mode.cloudInput(input, instruction: instruction)
            return try await cloud.writer.rewrite(systemPrompt: prompt, userText: source, temperature: 0.3)
        }
        guard SystemLanguageModel.default.isAvailable else {
            throw LLMError.localModelUnavailable("Apple Intelligence · " + Self.availability)
        }
        let result = try await ModeInstructions.localRewrite(
            input, instruction: instruction, style: style, alternate: alternate, mode: mode)
        guard !result.isEmpty else { throw LLMError.noContent }
        return RewriteOutcome(text: result, usedModelID: nil, requestedModelID: nil)
    }
}

struct RewriteChoices {
    var values: [String]
    var note: String?
}

extension RewriteService {
    func choices(for input: String, mode requested: WritingMode) async throws -> RewriteChoices {
        let choice = try await ModeDecision.choose(requested, words: input, field: .standard, cloud: cloud)
        let rhythm = RhythmGuide.current
        if requested == .dictation && rhythm.isEmpty {
            return RewriteChoices(values: [input])
        }
        let mode = choice == .dictation && rhythm.isEmpty ? WritingMode.custom : choice
        let instruction = preferences.instruction(for: mode)
        guard !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LLMError.noContent
        }
        let pair = try await RewritePair.generate(two: preferences.variants, online: cloud != nil) { alternate in
            try await rewrite(input, mode: mode, instruction: instruction, alternate: alternate)
        }
        try Task.checkCancellation()
        if let cloud, !cloud.allowed() { throw CloudPermit.Failure.unavailable }
        let first = pair.first
        if RhythmGuide.current != rhythm || (mode == .dictation && !WritingRhythm.preservesDetails(input, first.text)) {
            return RewriteChoices(values: [input], note: "zur sicherheit bleibt dein wortlaut erhalten.")
        }
        let note = RewriteModelRegistry.fallbackNote(requested: first.requestedModelID, used: first.usedModelID)
        var choices = RewriteChoices(values: [first.text], note: note)
        if let second = pair.second, second.text != first.text,
           mode != .dictation || WritingRhythm.preservesDetails(input, second.text) {
            choices.values.append(second.text)
        }
        if pair.missingAlternate {
            choices.note = [note, "zweite variante nicht verfügbar."].compactMap { $0 }.joined(separator: " ")
        }
        return choices
    }
}
