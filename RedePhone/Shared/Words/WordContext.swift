import Foundation

/// A short-lived edit anchor. Only the unfinished word is given to the system checker.
struct WordContext: Equatable {
    let document: UUID
    let before: String
    let after: String
    let fragment: String
    let preceding: [String]
    let isPlain: Bool

    init(document: UUID, before text: String, after suffix: String) {
        self.document = document
        before = String(text.suffix(80))
        after = String(suffix.prefix(8))
        fragment = String(before.reversed().prefix(while: \.isLetter).reversed())
        let left = before.dropLast(fragment.count)
        let boundary = left.last
        isPlain = (boundary?.isWhitespace ?? true) || "„«(“\"".contains(boundary ?? " ")
        let phrase = left.suffixWhile { $0.isLetter || $0 == " " }
        preceding = phrase.split(separator: " ").suffix(2).map { $0.lowercased() }
    }

    var atWordEnd: Bool {
        guard let next = after.first else { return true }
        return next.isWhitespace || ",!?;:…)»”".contains(next)
    }

    var acceptsCompletion: Bool {
        guard atWordEnd, fragment.count <= 40 else { return false }
        if fragment.isEmpty { return before.last == " " && !preceding.isEmpty }
        return isPlain
    }

    var trailingSpace: String { after.isEmpty ? " " : "" }

    /// The only multiword edits are explicit user choices. Do not repair arbitrary domains.
    func phraseRepair(using vocabulary: GermanVocabulary) -> WordOption? {
        let key = fragment.lowercased()
        let left = before.dropLast(fragment.count)
        if left.last == ".", ["der", "die", "das", "du", "wir", "ich", "und", "es", "ist", "dass"].contains(key) {
            let first = left.dropLast().reversed().prefix(while: \.isLetter).reversed()
            let prefix = left.dropLast(first.count + 1)
            guard (3...24).contains(first.count), prefix.last?.isWhitespace ?? true else { return nil }
            let word = String(first)
            let previous = prefix.split(separator: " ").suffix(2).map { $0.lowercased() }
            let likely = vocabulary.continuations(after: previous)
            var spelling = GermanSpelling(word.lowercased(), after: likely, lexicon: vocabulary)
            let replacement = vocabulary.spelling(word.lowercased()) ?? spelling.matches().first?.word
            guard let replacement else { return nil }
            return WordOption(original: word + "." + fragment,
                              word: Self.cased(replacement, like: word) + " " + fragment)
        }
        return nil
    }

    static func cased(_ word: String, like source: String) -> String {
        if source.count > 1 && source.allSatisfy(\.isUppercase) { return word.uppercased() }
        guard source.first?.isUppercase == true else { return word }
        return word.prefix(1).uppercased() + String(word.dropFirst())
    }
}

struct WordOption: Equatable {
    let original: String
    let word: String
}

private extension Substring {
    func suffixWhile(_ include: (Character) -> Bool) -> Substring {
        let count = reversed().prefix(while: include).count
        return suffix(count)
    }
}
