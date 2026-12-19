import UIKit

@MainActor
final class WordCompletions {
    private let checker = UITextChecker()

    init() {
        // Load immutable public ranks outside the first key's touch handler.
        Task.detached(priority: .userInitiated) {
            _ = GermanTouchWeights.shared
            _ = GermanVocabulary.shared
        }
    }

    func isMisspelled(_ word: String, language: String) -> Bool {
        let locale = language.replacingOccurrences(of: "-", with: "_")
        let range = NSRange(word.startIndex..., in: word)
        return checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0,
                                               wrap: false, language: locale) == range
    }

    /// Only run this check at an explicit word break. A valid English word
    /// or a German spelling that differs only in case wins over a nearby key.
    func verifiedCorrection(_ candidate: String, in context: WordContext, language: String) -> String? {
        let word = context.fragment
        guard isMisspelled(word, language: language), isMisspelled(word, language: "en-US") else { return nil }
        let locale = language.replacingOccurrences(of: "-", with: "_")
        let range = NSRange(word.startIndex..., in: word)
        let guesses = checker.guesses(forWordRange: range, in: word, language: locale) ?? []
        let key = candidate.lowercased()
        // A remote surname match far down the list should not veto the
        // strongest spelling of a common verb typed in lowercase.
        let originals = word.first?.isUppercase == true ? guesses[...] : guesses.prefix(3)
        guard !originals.contains(where: { $0.lowercased() == word.lowercased() }) else { return nil }
        if word.count <= 4 {
            // A short brand and a common noun may differ by just one key.
            // Dictionaries vary by device, so keep that choice manual.
            guard GermanVocabulary.shared.spelling(key)?.first?.isUppercase != true,
                  guesses.prefix(4).contains(where: { $0.lowercased() == key }) else { return nil }
        }
        let phrase = GermanVocabulary.shared.continuations(after: context.preceding)
        if let match = phrase.first(where: { $0.lowercased() == key }) {
            return WordContext.cased(match, like: word)
        }
        // For a noun/verb pair like Leben/leben, keep the user's initial
        // unless the phrase above provides stronger evidence.
        if guesses.contains(key) && guesses.contains(key.capitalized) {
            return WordContext.cased(key, like: word)
        }
        return candidate
    }

    /// Enrich the immediate results with system-only words, including vocabulary
    /// outside the frequency tables. The surrounding text never leaves this process.
    func enrich(_ base: GermanSuggestions, for word: String, language: String) -> [WordOption] {
        let locale = language.replacingOccurrences(of: "-", with: "_")
        let range = NSRange(word.startIndex..., in: word)
        let endings = checker.completions(forPartialWordRange: range, in: word, language: locale) ?? []
        let guesses = base.known ? [] : checker.guesses(forWordRange: range, in: word, language: locale) ?? []
        var result = base.choices
        let matches = endings.prefix(8).filter { $0.lowercased().hasPrefix(word.lowercased()) }
        let preferGuess = word.count >= 4 && matches.isEmpty
        let alternatives = Array(guesses.prefix(3))
        let added = preferGuess ? alternatives + matches : matches + alternatives
        for option in added where result.count < 3 {
            guard option.count < 45, option.allSatisfy(\.isLetter) else { continue }
            let candidate = WordContext.cased(option, like: word)
            guard candidate != word, !result.contains(where: {
                $0.word.lowercased() == candidate.lowercased()
            }) else { continue }
            result.append(WordOption(original: word, word: candidate))
        }
        return result
    }
}
