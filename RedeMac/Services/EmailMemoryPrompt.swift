import Foundation

enum EmailMemoryPrompt {
  static func render(_ context: EmailSemanticMemoryContext, limit: Int = 3000) -> String? {
    guard !context.isEmpty, limit > 100 else { return nil }
    let date = ISO8601DateFormatter()
    var lines = [
      "\n\n[Previous generated emails — secondary background, not current message facts]"
    ]
    for (index, match) in context.matches.prefix(context.level.retrievalLimit).enumerated() {
      let header = "Example \(index + 1) · Date: \(date.string(from: match.record.date))\n"
      let body = String(
        match.record.finalText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
      let example = header + RewriteContextAssembler.neutralized(body)
      if (lines.joined(separator: "\n") + "\n" + example).count > limit { break }
      lines.append(example)
    }
    return lines.count > 1 ? lines.joined(separator: "\n") : nil
  }
}
