import Foundation

/// A Speech callback describes an audio window, which can move forward within a single request.
/// Only the overlapping part may be revised. Older words survive a tail-only final callback.
nonisolated struct SpeechTranscript {
    struct Stamp: Sendable {
        let start: TimeInterval
        let end: TimeInterval
        let utf16Offset: Int
    }

    private var retained = ""
    private var window = Window(text: "", stamps: [])
    private var lastChange: TimeInterval?
    private(set) var text = ""

    mutating func receive(
        _ value: String, stamps: [Stamp], at time: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        let next = Window(text: value, stamps: stamps)
        guard !next.words.isEmpty else { return }
        let pause = lastChange.map { time - $0 >= 1 } ?? false
        if let start = next.start, let end = window.end, start >= end - 0.035 {
            // Equal words spoken at distinct times are legitimate repetitions.
            retained = text
        } else if !retained.isEmpty && next.includesPrefix(of: text) {
            // A late cumulative result can cover previously retained words again.
            retained = ""
        } else if next.text != window.text {
            let prefix = window.preservedPrefix(before: next, paused: pause)
            retained = Self.join(retained, prefix)
        } else {
            if !stamps.isEmpty { window = next }
            return
        }
        window = next
        lastChange = time
        text = Self.join(retained, next.text)
    }

    private static func join(_ first: String, _ last: String) -> String {
        if first.isEmpty { return last }
        if last.isEmpty { return first }
        return first + " " + last
    }
}

private extension SpeechTranscript {
    nonisolated struct Window {
        let text: String
        let stamps: [Stamp]
        let words: [String]
        private let pieces: [Substring]
        var start: TimeInterval? { stamps.first?.start }
        var end: TimeInterval? { stamps.last?.end }

        init(text: String, stamps: [Stamp]) {
            self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            self.stamps = stamps
            pieces = self.text.split(whereSeparator: \.isWhitespace).filter { $0.contains(where: \.isLetterOrNumber) }
            words = pieces.map { $0.lowercased().filter(\.isLetterOrNumber) }
        }

        func includesPrefix(of previous: String) -> Bool {
            let prior = Window(text: previous, stamps: []).words
            let count = max(1, prior.count - 1)
            return words.count >= prior.count && words.prefix(count) == prior.prefix(count)
        }

        func preservedPrefix(before next: Window, paused: Bool) -> String {
            guard !words.isEmpty else { return "" }
            let overlap = matchingTail(next.words)
            let prefix = zip(words, next.words).prefix(while: ==).count
            let shrinking = next.words.count < words.count
            let boundary = text.last.map { ".!?…".contains($0) } ?? false
            if prefix == words.count { return "" }
            if overlap >= 2 && overlap > prefix { return beforeWord(words.count - overlap) }
            if prefix < 2, let rangePrefix = timedPrefix(before: next) { return rangePrefix }
            // Some partials have zero timestamps. A new sentence after a pause
            // may start with the same words as its predecessor.
            if paused && boundary && overlap == 0 && prefix < words.count - 1 { return text }
            if prefix >= 2 && (!shrinking || prefix > words.count / 2) { return "" }
            if overlap > 0 && overlap > prefix { return beforeWord(words.count - overlap) }
            if prefix == 0 && (paused || boundary || shrinking && words.count >= 4) { return text }
            if shrinking && (paused || boundary || next.words.count * 2 < words.count) { return text }
            return ""
        }

        private func timedPrefix(before next: Window) -> String? {
            guard let first = start, let nextStart = next.start, nextStart > first + 0.12 else { return nil }
            guard let cut = stamps.first(where: { $0.end > nextStart + 0.045 }) else { return text }
            guard cut.utf16Offset > 0,
                  let range = Range(NSRange(location: 0, length: cut.utf16Offset), in: text) else { return nil }
            return text[range].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        private func matchingTail(_ incoming: [String]) -> Int {
            for length in stride(from: min(words.count, incoming.count), through: 1, by: -1)
                where words.suffix(length).elementsEqual(incoming.prefix(length)) { return length }
            return 0
        }

        private func beforeWord(_ index: Int) -> String {
            guard index > 0, index < pieces.count else { return "" }
            return text[..<pieces[index].startIndex].trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

private extension Character {
    var isLetterOrNumber: Bool { isLetter || isNumber }
}
