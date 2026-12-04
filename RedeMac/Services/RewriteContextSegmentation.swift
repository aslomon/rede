import Foundation

struct RewriteContextSegment: Sendable {
  var text: String
  var order: Int
  var score: Int
  var sourceCharacters: Int
}

enum RewriteContextSegmentation {
  private struct Chunk {
    var text = ""
    var headers: [String] = []
    var characters = 0

    mutating func append(_ line: String) {
      if !text.isEmpty {
        text += "\n"
        characters += 1
      }
      text += line
      characters += line.count
      let lower = line.lowercased()
      if headerLabels.contains(where: { lower.hasPrefix($0) }) { headers.append(line) }
    }
  }

  private static let headerLabels = ["from:", "von:", "subject:", "betreff:", "date:", "datum:"]
  private static let datePattern = try? NSRegularExpression(pattern: #"20\d{2}-\d{2}-\d{2}"#)

  static func segments(_ text: String, query: String) -> [RewriteContextSegment] {
    let words = Set(
      query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        .filter { $0.count > 2 }.map(String.init))
    let chunks = split(text)
    var precedingHeader = ""
    return chunks.enumerated().map { index, chunk in
      let lower = chunk.text.lowercased()
      let overlap = words.reduce(into: 0) { count, word in
        if lower.contains(word) { count += 1 }
      }
      let hasHeaders = !chunk.headers.isEmpty
      if hasHeaders { precedingHeader = chunk.headers.joined(separator: "\n") + "\n" }
      let rendered = hasHeaders ? chunk.text : precedingHeader + chunk.text
      let latest = newestDate(in: rendered)
      let edge = index == 0 || index == chunks.count - 1 ? 20 : 0
      let headerBonus = hasHeaders || isHeader(lower) ? 10 : 0
      return RewriteContextSegment(
        text: rendered, order: index, score: overlap * 30 + headerBonus + latest + edge,
        sourceCharacters: chunk.characters)
    }
  }

  private static func split(_ text: String) -> [Chunk] {
    var chunks: [Chunk] = []
    var current = Chunk()
    for line in text.components(separatedBy: .newlines) {
      let boundary = line.hasPrefix("From:") || line.hasPrefix("Von:")
      if (line.isEmpty || boundary) && !current.text.isEmpty {
        chunks.append(current)
        current = Chunk()
      }
      if !line.isEmpty { current.append(line) }
      // Bound individual segments without dropping message-header linkage.
      if current.characters > 1800 {
        chunks.append(current)
        current = Chunk()
      }
    }
    if !current.text.isEmpty { chunks.append(current) }
    return chunks
  }

  private static func isHeader(_ lowercasedText: String) -> Bool {
    headerLabels.contains { lowercasedText.contains($0) }
  }

  private static func newestDate(in text: String) -> Int {
    guard let regex = datePattern else { return 0 }
    var latest: Int?
    regex.enumerateMatches(in: text, range: NSRange(text.startIndex..., in: text)) { match, _, _ in
      guard let match, let range = Range(match.range, in: text) else { return }
      let date = dateNumber(text[range])
      latest = max(latest ?? date, date)
    }
    // Preserve ordering of recognizable dates without drowning out all query relevance.
    return (latest ?? 20_000_000) - 20_000_000
  }

  private static func dateNumber(_ text: Substring) -> Int {
    var result = 0
    for byte in text.utf8 where byte != 0x2D {
      guard (0x30...0x39).contains(byte) else { return 0 }
      result = result * 10 + Int(byte - 0x30)
    }
    return result
  }
}
