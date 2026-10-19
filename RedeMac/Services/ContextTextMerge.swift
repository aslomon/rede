import Foundation

enum ContextTextMerge {
  static func merge(_ parts: [String], limit: Int) -> String {
    var result: [(text: String, normalized: String)] = []
    for part in parts {
      let text = part.components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(
          separator: "\n")
      let normalized = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        .lowercased()
      guard !normalized.isEmpty, !result.contains(where: { $0.normalized.contains(normalized) })
      else { continue }
      let first = result.firstIndex { normalized.contains($0.normalized) } ?? result.count
      result.removeAll { normalized.contains($0.normalized) }
      result.insert((text, normalized), at: min(first, result.count))
    }
    return String(result.map(\.text).joined(separator: "\n\n").prefix(max(0, limit)))
  }
}
