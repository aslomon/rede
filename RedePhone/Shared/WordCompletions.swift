import UIKit

/// Local system suggestions and the user's own dictionary. Only the unfinished word is checked.
@MainActor
final class WordCompletions {
    private let checker = UITextChecker()

    func candidates(for fragment: String, language code: String, terms: [String]) -> [String] {
        let language = code.replacingOccurrences(of: "-", with: "_")
        let range = NSRange(fragment.startIndex..., in: fragment)
        let personal = terms.filter { $0.lowercased().hasPrefix(fragment.lowercased()) }
        let guesses = checker.guesses(forWordRange: range, in: fragment, language: language) ?? []
        let endings = checker.completions(forPartialWordRange: range, in: fragment, language: language) ?? []
        var picks: [String] = []
        for word in personal + Array(guesses.prefix(1)) + endings + guesses where word != fragment {
            if !picks.contains(word) && word.count < 30 { picks.append(word) }
            if picks.count == 3 { break }
        }
        return picks
    }
}
