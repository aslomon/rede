import Foundation

/// Sync keyboard controls only. Vocabulary and other app settings stay owned by rede.
struct KeyboardAdjustments: Codable, Equatable {
    let entry: KeyboardEntry?
    let dictationStart: DictationStart?
    let feedback: Bool?
    let autoCorrect: Bool?
    let nextWords: Bool?
    let suggestions: Bool?
    let smartKeys: Bool?
    let mode: WritingMode?
    let variants: Bool?
    let size: KeySize
    let layout: ThumbLayout
    let largerLetters: Bool
    let compactAlphabet: Bool
    let numberRow: Bool
    let previews: Bool

    init(_ options: KeyboardOptions) {
        entry = options.entry
        dictationStart = options.dictationStart
        feedback = options.feedback
        autoCorrect = options.autoCorrect
        nextWords = options.nextWords
        suggestions = options.suggestions
        smartKeys = options.smartKeys
        mode = options.mode
        variants = options.variants
        size = options.size
        layout = options.layout
        largerLetters = options.largerLetters
        compactAlphabet = options.compactAlphabet
        numberRow = options.numberRow
        previews = options.previews
    }

    struct Pending: Codable {
        let baseline: UUID?
        let appearance: KeyboardAdjustments
    }
}

extension KeyboardOptions {
    /// An older extension session cannot overwrite a newer choice in the app.
    mutating func adoptAdjustments() -> Bool {
        guard let pending: KeyboardAdjustments.Pending = VoiceLink.read(.adjustments) else { return false }
        return apply(pending)
    }

    mutating func apply(_ pending: KeyboardAdjustments.Pending) -> Bool {
        guard pending.baseline == basis, pending.appearance != KeyboardAdjustments(self) else { return false }
        let change = pending.appearance
        entry = change.entry ?? entry
        dictationStart = change.dictationStart ?? dictationStart
        feedback = change.feedback ?? feedback
        autoCorrect = change.autoCorrect ?? autoCorrect
        nextWords = change.nextWords ?? nextWords
        suggestions = change.suggestions ?? suggestions
        smartKeys = change.smartKeys ?? smartKeys
        mode = change.mode ?? mode
        variants = change.variants ?? variants
        size = change.size
        layout = change.layout
        largerLetters = change.largerLetters
        compactAlphabet = change.compactAlphabet
        numberRow = change.numberRow
        previews = change.previews
        return true
    }
}
