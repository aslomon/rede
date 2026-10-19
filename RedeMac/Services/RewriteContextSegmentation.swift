import Foundation

struct RewriteContextSegment: Sendable {
  var text: String
  var order: Int
  var score: Int
  var sourceCharacters: Int
}

enum RewriteContextSegmentation {
  static func segments(_ text: String, query: String) -> [RewriteContextSegment] {
    let words = Set(
      query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        .filter { $0.count > 2 }.map(String.init))
    let chunks = split(text)
    var precedingHeader = ""
    return chunks.enumerated().map { index, chunk in
      let lower = chunk.lowercased()
      let overlap = words.filter { lower.contains($0) }.count
      let headers = chunk.components(separatedBy: .newlines).filter { line in
        ["from:", "von:", "date:", "datum:", "subject:", "betreff:"]
          .contains { line.lowercased().hasPrefix($0) }
      }
      if !headers.isEmpty { precedingHeader = headers.joined(separator: "\n") }
      let carriedHeader = headers.isEmpty && !precedingHeader.isEmpty ? precedingHeader + "\n" : ""
      let latest = newestDate(in: carriedHeader + chunk)
      let edge = index == 0 || index == chunks.count - 1 ? 20 : 0
      return RewriteContextSegment(
        text: carriedHeader + chunk, order: index,
        score: overlap * 30 + (isHeader(chunk) ? 10 : 0) + latest + edge, sourceCharacters: chunk.count)
    }
  }

  static func split(_ text: String) -> [String] {
    var chunks: [String] = []
    var current = ""
    for line in text.components(separatedBy: .newlines) {
      let boundary = line.hasPrefix("From:") || line.hasPrefix("Von:")
      if (line.isEmpty || boundary) && !current.isEmpty {
        chunks.append(current)
        current = ""
      }
      if !line.isEmpty { current += (current.isEmpty ? "" : "\n") + line }
      // Bound individual segments without dropping message-header linkage.
      if current.count > 1800 {
        chunks.append(current)
        current = ""
      }
    }
    if !current.isEmpty { chunks.append(current) }
    return chunks
  }

  static func isHeader(_ text: String) -> Bool {
    let lower = text.lowercased()
    return ["from:", "von:", "subject:", "betreff:", "date:", "datum:"]
      .contains { lower.contains($0) }
  }

  private static func newestDate(in text: String) -> Int {
    guard let regex = try? NSRegularExpression(pattern: #"20\d{2}-\d{2}-\d{2}"#) else { return 0 }
    let values = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
      Range($0.range, in: text).map { Int(text[$0].replacingOccurrences(of: "-", with: "")) ?? 0 }
    }
    // Preserve ordering of recognizable dates without drowning out all query relevance.
    return (values.max() ?? 20_000_000) - 20_000_000
  }
}
