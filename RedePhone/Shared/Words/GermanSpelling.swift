import Foundation

/// A bounded error model for the German thumb layout. A rare word or a tie
/// can still be useful in the suggestion bar without authorizing an edit.
struct GermanSpelling {
    struct Match {
        let word: String
        let score: Int
        let confident: Bool
    }

    private let lexicon: GermanVocabulary
    private let likely: [String]
    private let letters: [Character]
    private var scores: [String: Int] = [:]
    private static let alphabet = Array("abcdefghijklmnopqrstuvwxyzäöüß")
    private static let neighbors: [Character: [Character]] = {
        let rows = ["qwertzuiopü", "asdfghjklöä", "yxcvbnmß"]
        var result: [Character: [Character]] = [:]
        for (row, keys) in rows.enumerated() {
            for (index, key) in keys.enumerated() {
                let column = index + (row == 2 ? 1 : 0)
                for other in rows.indices where abs(other - row) <= 1 {
                    for (slot, candidate) in rows[other].enumerated() where candidate != key {
                        if abs(slot + (other == 2 ? 1 : 0) - column) <= 1 {
                            result[key, default: []].append(candidate)
                        }
                    }
                }
            }
        }
        return result
    }()

    init(_ key: String, after likely: [String], lexicon: GermanVocabulary) {
        self.lexicon = lexicon
        self.likely = likely.prefix(12).map { $0.lowercased() }
        letters = Array(key)
    }

    mutating func matches() -> [Match] {
        guard (3...24).contains(letters.count), letters.allSatisfy({ Self.neighbors[$0] != nil }),
              lexicon.rank(String(letters)) == nil else { return [] }
        for index in letters.indices { checkEdits(at: index) }
        checkUmlauts()
        if letters.count >= 6 && scores.isEmpty { checkMissingVowels() }
        let sorted = scores.sorted {
            $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
        }
        let second = sorted.dropFirst().first?.value ?? 0
        return sorted.prefix(4).compactMap { key, score in
            guard let word = lexicon.spelling(key) else { return nil }
            let clear = letters.count >= 4 && score >= 84 && score - second >= 6
            return Match(word: word, score: score, confident: clear)
        }
    }

    private mutating func consider(_ candidate: [Character], _ weight: Int) {
        let key = String(candidate)
        guard let rank = lexicon.rank(key), key.count >= 3 else { return }
        let common = rank < 200 ? 18 : rank < 1200 ? 13 : rank < 5500 ? 8 : 2
        let bonus = likely.firstIndex(of: key).map { max(4, 16 - $0 * 2) } ?? 0
        scores[key] = max(scores[key] ?? 0, weight + common + bonus)
    }

    private mutating func checkEdits(at index: Int) {
        var copy = letters
        if index > 0 && letters[index - 1] != letters[index] {
            copy.swapAt(index - 1, index)
            consider(copy, 85)
        }
        copy = letters
        for neighbor in Self.neighbors[letters[index]] ?? [] {
            copy[index] = neighbor
            consider(copy, 77)
        }
        copy = letters
        copy.remove(at: index)
        consider(copy, index > 0 && letters[index] == letters[index - 1] ? 79 : 61)
        // Do not turn a word prefix into an automatic completion at its trailing edge.
        copy = letters
        copy.insert("a", at: index)
        for missing in Self.alphabet {
            copy[index] = missing
            consider(copy, index > 0 ? 72 : 54)
        }
    }

    private mutating func checkUmlauts() {
        let word = String(letters)
        for (plain, accented) in [("ae", "ä"), ("oe", "ö"), ("ue", "ü"), ("ss", "ß")] where word.contains(plain) {
            let variant = word.replacingOccurrences(of: plain, with: accented)
            consider(Array(variant), plain == "ss" ? 65 : 85)
            if plain != "ss" && variant.contains("ss") {
                consider(Array(variant.replacingOccurrences(of: "ss", with: "ß")), 82)
            }
        }
        for (index, letter) in letters.enumerated() {
            guard let umlaut = ["a": "ä", "u": "ü", "o": "ö"][String(letter)] else { continue }
            var copy = letters
            copy[index] = Character(umlaut)
            consider(copy, 68)
        }
    }

    /// Missing vowels are common when typing quickly. Offer the full spelling
    /// only when all typed letters still appear in order.
    private mutating func checkMissingVowels() {
        for word in lexicon.vowelCandidates(String(letters)) {
            var index = 0
            let candidate = Array(word.lowercased())
            guard candidate.count == letters.count + 2 else { continue }
            for letter in candidate where index < letters.count && letters[index] == letter {
                index += 1
            }
            if index == letters.count { consider(candidate, 62) }
        }
    }
}
