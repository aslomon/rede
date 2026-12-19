import Foundation

/// A session's existing personal terms, prepared for Apple's local recognizers.
struct LocalSpeechVocabulary {
    let contextualStrings: [String]
    private let spellings: [String: [Spelling]]

    init(words: [String], language: String) {
        var seen = Set<String>()
        let terms = words.compactMap { word -> [String]? in
            let parts = word.split(whereSeparator: \.isWhitespace).map(String.init)
            guard !parts.isEmpty, seen.insert(parts.joined(separator: " ")).inserted else { return nil }
            return parts
        }
        let isGerman = Locale(identifier: language).language.languageCode?.identifier == "de"
        contextualStrings = Self.hints(for: terms, splitCompounds: isGerman)
        spellings = isGerman ? Self.spellings(for: terms) : [:]
    }

    private static func hints(for terms: [[String]], splitCompounds: Bool) -> [String] {
        let limit = 100
        var hints: [String] = []
        var seen = Set<String>()
        func add(_ phrase: String) {
            if hints.count < limit, seen.insert(phrase.lowercased()).inserted { hints.append(phrase) }
        }

        for term in terms where term.count <= 2 { add(term.joined(separator: " ")) }
        guard hints.count < limit else { return hints }
        let additional = terms.map { term in
            let original = term.count > 2 ? pairs(in: term) : []
            guard splitCompounds else { return original }
            let split = term.flatMap(camelWords)
            guard split != term else { return original }
            return original + pairs(in: split)
        }
        // Give every long term a chance before adding more windows from any one term.
        for index in 0..<(additional.map(\.count).max() ?? 0) {
            for phrases in additional where phrases.indices.contains(index) {
                add(phrases[index])
                if hints.count == limit { return hints }
            }
        }
        return hints
    }

    private static func pairs(in words: [String]) -> [String] {
        zip(words, words.dropFirst()).map { $0 + " " + $1 }
    }

    private static func camelWords(_ word: String) -> [String] {
        guard word.allSatisfy(\.isLetter) else { return [word] }
        let letters = Array(word)
        var parts: [String] = []
        var start = 0
        for index in letters.indices.dropFirst() where letters[index].isUppercase {
            let previous = letters[index - 1]
            let endsAcronym = index + 1 < letters.count && letters[index + 1].isLowercase
            if previous.isLowercase || (previous.isUppercase && endsAcronym) {
                parts.append(String(letters[start..<index]))
                start = index
            }
        }
        parts.append(String(letters[start...]))
        return parts
    }
}

extension LocalSpeechVocabulary {
    private struct Spelling {
        let words: [String]
        let replacement: String?

        var firstWord: String { words[0].lowercased() }

        func matches(_ tokens: ArraySlice<Substring>) -> Bool {
            tokens.count == words.count && zip(tokens, words).allSatisfy { token, word in
                guard token.lowercased() == word.lowercased() else { return false }
                if replacement == nil || token.dropFirst() == word.dropFirst() { return true }
                let lower = token.lowercased()
                return token == lower || token == lower.prefix(1).uppercased() + lower.dropFirst()
            }
        }
    }

    private static func spellings(for terms: [[String]]) -> [String: [Spelling]] {
        let names = terms.filter { $0.allSatisfy { $0.allSatisfy(\.isLetter) } }
        let byLetters = Dictionary(grouping: names, by: { $0.joined().lowercased() })
        let rules = byLetters.values.flatMap { names -> [Spelling] in
            guard names.count == 1, let name = names.first, name.count <= 2 else {
                return names.map { Spelling(words: $0, replacement: nil) }
            }
            let split = name.flatMap(camelWords)
            guard split != name else { return [Spelling(words: name, replacement: nil)] }
            let replacement = name.joined(separator: " ")
            // A registered product like MeinBüro must not join the ordinary
            // spoken phrase "mein Büro". Keep restoring the single-token form.
            var layouts = [name]
            if let first = split.first, !determiners.contains(first.lowercased()) { layouts.append(split) }
            if name.count > 1 { layouts.append([name.joined()]) }
            return layouts.map { Spelling(words: $0, replacement: replacement) }
        }
        guard rules.contains(where: { $0.replacement != nil }) else { return [:] }
        return Dictionary(grouping: rules, by: \.firstWord).mapValues { rules in
            rules.sorted { $0.words.count > $1.words.count }
        }
    }

    private static let determiners: Set<String> = [
        "der", "die", "das", "den", "dem", "des", "ein", "eine", "einer", "eines", "einem", "einen",
        "mein", "dein", "sein", "ihr", "unser", "euer", "meine", "deine", "seine", "ihre", "unsere", "eure"
    ]

    /// Apply only exact registered casing and word-boundary variants. Keep the recognizer's
    /// text intact while it is still used for timestamp-based assembly.
    func restoreSpellings(in text: String) -> String {
        guard !spellings.isEmpty else { return text }
        let tokens = text.split(whereSeparator: \.isWhitespace).map(Self.wordCore)
        var output = ""
        var cursor = text.startIndex
        var index = 0
        while index < tokens.count {
            let first = tokens[index]
            guard let match = match(at: index, in: tokens, text: text) else {
                index += 1
                continue
            }
            index += match.words.count
            if let replacement = match.replacement {
                output += text[cursor..<first.startIndex]
                output += replacement
                cursor = tokens[index - 1].endIndex
            }
        }
        return output + text[cursor...]
    }

    private func match(at index: Int, in tokens: [Substring], text: String) -> Spelling? {
        spellings[tokens[index].lowercased()]?.first { rule in
            let limit = index + rule.words.count
            guard limit <= tokens.count else { return false }
            let candidate = tokens[index..<limit]
            guard rule.matches(candidate) else { return false }
            return zip(candidate, candidate.dropFirst()).allSatisfy { left, right in
                text[left.endIndex..<right.startIndex].allSatisfy { character in
                    character == " " || character == "\u{00a0}" || character == "\u{202f}"
                }
            }
        }
    }

    private static func wordCore(_ token: Substring) -> Substring {
        // Peel sentence punctuation only at the edges of a whitespace-delimited token.
        // Punctuation inside URLs, addresses, identifiers and compounds prevents a match.
        let opening: Set<Character> = ["(", "[", "{", "„", "‚", "«", "»", "“", "‘", "\""]
        let closing: Set<Character> = [
            ")", "]", "}", "“", "”", "‘", "’", "»", "«", "\"", ",", ".", "!", "?", ":", ";", "…"
        ]
        var core = token.drop(while: opening.contains)
        while let last = core.last, closing.contains(last) { core.removeLast() }
        return core
    }
}
