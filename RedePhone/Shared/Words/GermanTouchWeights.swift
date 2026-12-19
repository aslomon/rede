import Foundation

/// Log likelihoods of the next letter given either the whole typed prefix
/// or, for unseen words and compounds, the last two or three letters.
struct GermanTouchWeights: Sendable {
    static let shared = GermanTouchWeights()
    private let entries: [String: String]

    private init() {
        guard let url = Bundle.main.url(forResource: "GermanTouches", withExtension: "txt"),
              let data = try? String(contentsOf: url, encoding: .utf8) else {
            entries = [:]
            return
        }
        var values: [String: String] = [:]
        values.reserveCapacity(56000)
        data.enumerateLines { row, _ in
            guard let tab = row.firstIndex(of: "\t") else { return }
            values[String(row[..<tab])] = String(row[row.index(after: tab)...])
        }
        entries = values
    }

    func scores(for prefix: String) -> [Character: Int] {
        let start = prefix.lowercased()
        let exact = entries[start]
        let suffix = entries["~" + start.suffix(3)] ?? entries["~" + start.suffix(2)]
        guard let encoded = exact ?? suffix else { return [:] }
        // Even a single initial has a measured distribution. Discount only
        // when a suffix from other words stands in for the actual prefix.
        let discount = exact == nil ? 3 : 0
        var result: [Character: Int] = [:]
        var iterator = encoded.makeIterator()
        while let letter = iterator.next(), let value = iterator.next()?.wholeNumberValue {
            result[letter] = max(1, value - discount)
        }
        return result
    }
}
