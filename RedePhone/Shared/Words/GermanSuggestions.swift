import Foundation

/// A fast first pass also supplies the touch model while the system spell checker is pending.
struct GermanSuggestions {
    let choices: [WordOption]
    let correction: String?
    let known: Bool

    init(context: WordContext, terms: [String], language: String, nextWords: Bool) {
        let fragment = context.fragment
        let key = fragment.lowercased()
        let personal = terms.filter { $0.count <= 80 && !$0.contains(where: \.isNewline) }
        let german = language.hasPrefix("de")
        let vocabulary = german ? GermanVocabulary.shared : nil
        let protected = personal.contains { $0.lowercased() == key }
        known = protected || vocabulary?.rank(key) != nil
        var results = RankedWords(fragment: fragment, swiss: language == "de-CH")
        if let vocabulary, let repair = context.phraseRepair(using: vocabulary) {
            results.add(repair.word, original: repair.original)
        }
        let following = vocabulary?.continuations(after: context.preceding) ?? []
        if context.acceptsCompletion && fragment.isEmpty && nextWords {
            for word in following where results.hasRoom { results.add(word) }
        }
        if context.acceptsCompletion && !key.isEmpty {
            let custom = personal.filter { $0.lowercased().hasPrefix(key) && key.count >= 2 }
            results.add(custom.first)
            for word in following where word.lowercased().hasPrefix(key) && results.hasRoom {
                results.add(word)
            }
            if let vocabulary {
                results.add(vocabulary.spelling(key))
                results.match(key, in: vocabulary, following: following)
            }
            for word in custom.dropFirst() where results.hasRoom { results.add(word) }
        }
        choices = results.items
        correction = protected || !context.isPlain ? nil : results.correction
    }
}

private struct RankedWords {
    let fragment: String
    let swiss: Bool
    var items: [WordOption] = []
    var correction: String?
    var hasRoom: Bool { items.count < 3 }

    mutating func add(_ spelling: String?, original: String? = nil) {
        guard hasRoom, let spelling, !spelling.isEmpty else { return }
        let value = original == nil ? WordContext.cased(spelling, like: fragment) : spelling
        let word = swiss ? value.replacingOccurrences(of: "ß", with: "ss") : value
        guard word != fragment, !items.contains(where: { $0.word.lowercased() == word.lowercased() }) else { return }
        items.append(WordOption(original: original ?? fragment, word: word))
    }

    mutating func match(_ key: String, in vocabulary: GermanVocabulary, following: [String]) {
        guard key.count >= 2 else { return }
        var model = GermanSpelling(key, after: following, lexicon: vocabulary)
        let matches = model.matches()
        let endings = vocabulary.starts(with: key)
        if let best = matches.first, best.confident {
            let word = WordContext.cased(best.word, like: fragment)
            if !swiss || !word.contains("ß") { correction = word }
        }
        if let best = matches.first, best.score >= 84, endings.isEmpty || best.confident {
            add(best.word)
        }
        for word in endings where hasRoom { add(word) }
        for match in matches where hasRoom { add(match.word) }
    }
}
