import Foundation

/// A structural profile, derived afresh on each device. Only fixed phrases can leave
/// this function. Words, counts, quotations and identifiers never reach the prompt.
enum WritingRhythm {
    static func guidance(from samples: [String]) -> String {
        measure(samples).guidance
    }

    /// Light editing must never silently turn a positive into a negative or change a number.
    /// Prefer the original when a spoken correction or a reformatted value is ambiguous.
    static func preservesDetails(_ original: String, _ edited: String) -> Bool {
        guard !edited.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let numbers = { (value: String) in value.split { !$0.isNumber }.map(String.init) }
        guard numbers(original) == numbers(edited) else { return false }
        let negative = Set(["nicht", "nie", "niemals", "ohne", "nichts", "not", "never", "no", "without"])
        func negations(_ text: String) -> Int {
            text.lowercased().split { !$0.isLetter }.filter {
                negative.contains(String($0)) || $0.hasPrefix("kein")
            }.count
        }
        return negations(original) == negations(edited)
    }

    struct Profile {
        let count: Int
        let guidance: String
    }

    static func measure(_ samples: [String]) -> Profile {
        var seen = Set<String>()
        var metrics = Measurements()
        for sample in samples.prefix(120) {
            let text = String(sample.prefix(3_000)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, seen.insert(text.lowercased()).inserted else { continue }
            metrics.add(text)
            if metrics.documents == 40 { break }
        }
        let count = metrics.documents
        guard count >= 3 else { return Profile(count: count, guidance: "") }
        return Profile(count: count, guidance: metrics.summary)
    }

    private struct Measurements {
        var documents = 0
        var multiParagraph = 0
        var longTexts = 0
        var sentences: [Int] = []
        var subordinate = 0
        var firstPerson = 0
        var questions = 0

        mutating func add(_ text: String) {
            let words = tokens(text)
            guard words.count >= 5 else { return }
            documents += 1
            if words.count >= 18 {
                longTexts += 1
                if text.split(whereSeparator: \.isNewline).count > 1 { multiParagraph += 1 }
            }
            let parts = text.split { ".!?…".contains($0) || $0.isNewline }
            for part in parts.prefix(24) {
                let sentence = tokens(String(part))
                guard sentence.count >= 2 else { continue }
                sentences.append(sentence.count)
                if sentence.contains(where: Self.connectives.contains) { subordinate += 1 }
                if let first = sentence.first, ["ich", "wir", "i", "we"].contains(first) { firstPerson += 1 }
            }
            if text.contains("?") { questions += 1 }
        }

        private func tokens(_ text: String) -> [Substring] {
            text.lowercased().split { !$0.isLetter && !$0.isNumber }
        }

        private static let connectives: Set<Substring> = [
            "dass", "obwohl", "weil", "damit", "falls", "sobald", "während", "wenn",
            "because", "although", "unless", "while", "whenever", "until"
        ]

        var summary: String {
            let count = max(1, sentences.count)
            let middle = sentences.sorted().dropFirst(sentences.count / 2).first ?? 12
            var lines: [String] = []
            switch middle {
            case ...8: lines.append("Bevorzuge kurze, eigenständige Sätze.")
            case 9...16: lines.append("Wechsle mittellange Sätze mit kürzeren Aussagen ab.")
            default: lines.append("Lass zusammenhängende Gedanken in längeren, fließenden Sätzen stehen.")
            }
            if subordinate * 3 >= count {
                lines.append("Verbinde Begründungen und Bedingungen mit natürlichen Nebensätzen.")
            } else if subordinate * 8 < count {
                lines.append("Bevorzuge gerade Hauptsätze ohne lange Einschübe.")
            }
            if longTexts >= 2 {
                lines.append(multiParagraph * 2 >= longTexts
                    ? "Gliedere längere Texte in kurze Sinnabschnitte."
                    : "Halte zusammengehörige Sätze in einem Absatz.")
            }
            if firstPerson * 3 >= count { lines.append("Behalte persönliche Ich- oder Wir-Formulierungen bei.") }
            if questions * 2 >= documents { lines.append("Lass direkte Fragen direkt.") }
            return "Persönlicher Schreibstil, nur als Tendenz: " + lines.joined(separator: " ")
                + " Die aktuelle Anweisung, Sinn, Anrede und Zielformat haben Vorrang. Keine neuen Inhalte."
        }
    }
}
