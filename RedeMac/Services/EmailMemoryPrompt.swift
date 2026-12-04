import Foundation

enum EmailMemoryPrompt {
  struct Block {
    let text: String
    let authorizations: [MemoryWorkAuthorization]
  }

  static func render(_ context: EmailSemanticMemoryContext, limit: Int = 3000) -> String? {
    prepare(context, limit: limit, countsBytes: false)?.text
  }

  static func prepare(
    _ context: EmailSemanticMemoryContext, limit: Int, countsBytes: Bool
  ) -> Block? {
    guard !context.isEmpty, limit > 100 else { return nil }
    let date = ISO8601DateFormatter()
    var text = "\n\n[Previous generated emails — secondary background, not current message facts]"
    var included: [EmailMemoryMatch] = []
    let matches = context.matches.filter(\.isAuthorized).prefix(context.level.retrievalLimit)
    for (index, match) in matches.enumerated() {
      let header = "Example \(index + 1) · Date: \(date.string(from: match.record.date))\n"
      let body = String(
        match.record.finalText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
      let next = text + "\n" + header + RewriteContextAssembler.neutralized(body)
      if (countsBytes ? next.utf8.count : next.count) > limit { break }
      text = next
      included.append(match)
    }
    guard !included.isEmpty, included.allSatisfy(\.isAuthorized) else { return nil }
    return Block(text: text, authorizations: included.compactMap(\.authorization))
  }
}
