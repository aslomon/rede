import Foundation

enum MailContextAssembly {
  static func segments(_ messages: [MailMessageRecord], source: ContextProvenance) -> [AccessibleContextSegment] {
    messages.sorted {
      ($0.dateSent ?? $0.dateReceived ?? .distantPast) > ($1.dateSent ?? $1.dateReceived ?? .distantPast)
    }.map { message in
        let timestamp = message.dateSent ?? message.dateReceived
        let date = timestamp.map { ISO8601DateFormatter().string(from: $0) } ?? "unknown"
        let text = "From: \(message.sender)\nDate: \(date)\nSubject: \(message.subject)\n\(message.text)"
        return .init(text: text, provenance: source)
      }
  }

  static func applying(_ snapshot: MailThreadSnapshot, to initial: AutomaticRewriteContext) -> AutomaticRewriteContext {
    var context = initial
    context.mailThread = snapshot
    context.mailCoverage = snapshot.coverage
    context.segments += segments(snapshot.messages, source: .liveMail)
    context.segments += segments(snapshot.storedAncestors, source: .storedMail)
    context.coverage.source = .appleMail
    let count = context.segments.reduce(0) { $0 + $1.text.count }
    context.coverage.charsRead = count
    context.coverage.charsKept = min(128_000, count)
    context.coverage.omittedChars = max(0, count - 128_000)
    // Keep Stage A `text` unchanged: classifier inputs never gain thread text.
    return context
  }
}

extension AutomaticRewriteContext {
  func addingStoredMail(dictatedText: String) async -> AutomaticRewriteContext {
    guard let storedMailLookup, !Task.isCancelled else { return self }
    let operation = BoundedContextOperation(timeout: .milliseconds(600)) {
      await storedMailLookup(dictatedText, self.mailThread)
    }
    defer { operation.cancel() }
    let segments = await operation.value(timeout: .milliseconds(600)) ?? []
    guard !Task.isCancelled else { return self }
    var result = self
    result.segments += segments
    return result
  }
}
