import Foundation

/// Read-only frequency ranks, shared by every keyboard instance in this process.
/// Only aggregated public counts go into the bundle. No typing history is kept.
struct GermanVocabulary: Sendable {
    static let shared = GermanVocabulary()
    private let words: [String]
    private let ranks: [String: Int]
    private let prefixes: [String: [Int]]
    private let phrases: [String: String]

    init(bundle: Bundle = .main) {
        let entries = Self.lines("GermanVocabulary", bundle: bundle).map(String.init)
        var lookup: [String: Int] = [:]
        var starts: [String: [Int]] = [:]
        for (index, word) in entries.enumerated() {
            let key = word.lowercased()
            lookup[key] = index
            starts[String(key.prefix(2)), default: []].append(index)
        }
        words = entries
        ranks = lookup
        prefixes = starts
        var context: [String: String] = [:]
        for row in Self.lines("GermanPhrases", bundle: bundle) {
            let parts = row.split(separator: "\t", maxSplits: 1)
            if parts.count == 2 { context[String(parts[0])] = String(parts[1]) }
        }
        phrases = context
    }

    private static func lines(_ name: String, bundle: Bundle) -> [Substring] {
        guard let url = bundle.url(forResource: name, withExtension: "txt"),
              let content = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return content.split(separator: "\n")
    }

    func rank(_ key: String) -> Int? { ranks[key] }
    func spelling(_ key: String) -> String? { ranks[key].map { words[$0] } }

    func vowelCandidates(_ key: String) -> [String] {
        let length = key.count + 2
        let consonants = key.filter { !"aeiouäöü".contains($0) }
        return (prefixes[String(key.prefix(2))] ?? []).compactMap { index in
            let word = words[index]
            guard word.count == length, word.last == key.last,
                  word.lowercased().filter({ !"aeiouäöü".contains($0) }) == consonants else { return nil }
            return word
        }
    }

    func starts(with prefix: String) -> [String] {
        guard prefix.count >= 2 else { return [] }
        var result: [String] = []
        for index in prefixes[String(prefix.prefix(2))] ?? [] {
            let word = words[index]
            if word.lowercased().hasPrefix(prefix) && word.count > prefix.count {
                result.append(word)
                if result.count == 6 { break }
            }
        }
        return result
    }

    func continuations(after previous: [String]) -> [String] {
        guard let last = previous.last else { return [] }
        let context = previous.suffix(2).joined(separator: " ")
        var result = Self.everyday[context] ?? []
        if result.isEmpty, previous.count > 1 { result += Self.everyday[last] ?? [] }
        for key in context == last ? [last] : [context, last] {
            if let next = phrases[key] { result += next.split(separator: " ").map(String.init) }
        }
        return result
    }

    // Favor everyday German correspondence over the corpus's translation exercises.
    private static let everyday: [String: [String]] = [
        "guten": ["Morgen", "Tag", "Abend"], "gute": ["Nacht", "Besserung", "Idee"],
        "weißt du": ["noch", "was", "schon"], "ich hoffe": ["dass", "es", "du"],
        "denke": ["dass", "ich", "an"], "merkst": ["dass", "du", "es"],
        "glaube": ["ich", "dass", "nicht"], "ich finde": ["das", "es", "dass"],
        "ich merke": ["dass", "es", "schon"], "ich weiß": ["nicht", "dass", "es"],
        "vielen": ["Dank", "Grüßen"], "vielen dank": ["für", "dir", "nochmals"],
        "danke": ["für", "dir", "schön"], "danke für": ["die", "deine", "den"],
        "liebe": ["Grüße", "Kolleginnen"], "lieben": ["Dank", "Gruß"],
        "mit freundlichen": ["Grüßen"], "bis": ["gleich", "später", "morgen"],
        "bis zum": ["nächsten", "Wochenende"], "schönen": ["Abend", "Tag", "Feierabend"],
        "ich melde": ["mich"], "melde mich": ["später", "morgen", "gleich"],
        "ich komme": ["gleich", "später", "morgen"], "bin gleich": ["da", "zurück"],
        "ich bin": ["gleich", "noch", "gerade"], "ich möchte": ["gerne", "das", "dir"],
        "ich habe": ["gerade", "noch", "eine"], "ich wollte": ["nur", "dir", "fragen"],
        "ich würde": ["gerne", "das", "mich"], "ich freue": ["mich"], "freue mich": ["auf", "über"],
        "kannst du": ["mir", "bitte", "das"], "könntest du": ["bitte", "mir", "das"],
        "wir sehen": ["uns"], "wir treffen": ["uns"], "ich nicht": ["mehr", "will", "kann"],
        "alles": ["klar", "gut", "Gute"], "kein": ["Problem", "Thema", "Stress"],
        "hast du": ["Zeit", "schon", "noch"], "wie geht": ["es", "das"],
        "auf jeden": ["Fall"], "in ordnung": ["für", "ist"], "es tut": ["mir"],
        "tut mir": ["leid"], "ich wünsche": ["dir", "euch", "Ihnen"],
        "deine": ["Nachricht", "Hilfe", "Rückmeldung"], "im": ["Moment", "Anhang", "Büro"]
    ]
}
