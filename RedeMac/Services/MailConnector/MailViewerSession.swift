import Foundation

/// Reads one viewer-bound thread in metadata-first order and accumulates what was learned.
/// Order matters under a budget: seed headers and bodies come first, so the opened message
/// survives any cap; candidate headers follow; linked bodies are read newest first.
struct MailViewerSession {
  let caller: MailCaller
  let limits: MailConnectorLimits
  let viewerID: String

  var seeds: [MailMessageMetadata] = []
  var candidates: [MailMessageMetadata] = []
  var headers: [String: MailParsedHeaders] = [:]
  var bodies: [String: String] = [:]
  var truncated: Set<String> = []
  var charsKept = 0
  var capReasons: [MailThreadCoverage.CapReason] = []
  /// Set when a failure ends the capture; the pipeline turns it into a fallback.
  var fatal: MailCallFailure?

  init(caller: MailCaller, limits: MailConnectorLimits, viewerID: String) {
    self.caller = caller
    self.limits = limits
    self.viewerID = viewerID
  }

  mutating func cap(_ reason: MailThreadCoverage.CapReason) {
    if !capReasons.contains(reason) { capReasons.append(reason) }
  }

  /// Applies a failed call: fatal ones end the capture, the rest only mark it as capped.
  mutating func absorb(_ failure: MailCallFailure) {
    if failure.endsCapture {
      fatal = failure
      return
    }
    switch failure {
    case .budgetExhausted, .timedOut: cap(.deadline)
    default: cap(.partialRead)
    }
  }

  mutating func readHeaders(for metadata: [MailMessageMetadata]) async {
    let wanted = metadata.map(\.appleID).filter { headers[$0] == nil }
    for chunk in chunked(wanted, limits.headerBatch) where fatal == nil {
      let args = [viewerID, String(limits.visibleCeiling)] + chunk
      switch await caller.call(.headersBatch, args) {
      case .failure(let failure):
        absorb(failure)
        return
      case .success(let reply):
        guard let texts = MailEventRows.textsByID(reply) else {
          absorb(.transport(.malformedReply))
          return
        }
        // An empty header block is a failed read, not a message without references.
        let requested = Set(chunk)
        let readable = texts.filter {
          requested.contains($0.key)
            && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        for (id, raw) in readable { headers[id] = MailHeaderParser.parse(raw) }
        if readable.count < chunk.count { cap(.partialRead) }
      }
    }
  }

  /// Reads bodies for `order` (already priority-ordered) until a cap, the budget or a failure.
  mutating func readBodies(for order: [MailMessageMetadata], messageBudget: Int) async {
    let wanted = order.map(\.appleID).filter { bodies[$0] == nil }
    var remainingMessages = messageBudget
    for chunk in chunked(wanted, limits.bodyBatch) where fatal == nil {
      let room = limits.maxTotalChars - charsKept
      guard room >= limits.minMessageChars else {
        cap(.totalChars)
        return
      }
      guard remainingMessages > 0 else { return }
      let ids = Array(chunk.prefix(remainingMessages))
      let args =
        [viewerID, String(limits.visibleCeiling), String(limits.maxCharsPerMessage + 1)] + ids
      switch await caller.call(.bodiesBatch, args) {
      case .failure(let failure):
        absorb(failure)
        return
      case .success(let reply):
        guard let texts = MailEventRows.textsByID(reply) else {
          absorb(.transport(.malformedReply))
          return
        }
        for id in ids {
          guard let text = texts[id] else {
            cap(.partialRead)
            continue
          }
          store(text, for: id)
          remainingMessages -= 1
        }
      }
    }
  }

  mutating func store(_ text: String, for id: String) {
    var kept = text
    var wasTruncated = false
    if kept.count > limits.maxCharsPerMessage {
      kept = String(kept.prefix(limits.maxCharsPerMessage))
      wasTruncated = true
      cap(.perMessageChars)
    }
    let room = limits.maxTotalChars - charsKept
    if kept.count > room {
      cap(.totalChars)
      // A sliver of room is not worth a record; the first message is always kept.
      guard room >= limits.minMessageChars || charsKept == 0 else { return }
      kept = String(kept.prefix(max(room, 0)))
      wasTruncated = true
    }
    bodies[id] = kept
    if wasTruncated { truncated.insert(id) }
    charsKept += kept.count
  }

  private func chunked(_ items: [String], _ size: Int) -> [[String]] {
    guard size > 0 else { return [] }
    return stride(from: 0, to: items.count, by: size).map {
      Array(items[$0..<min($0 + size, items.count)])
    }
  }
}
