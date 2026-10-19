import Foundation

/// Completes a thread from the store, following ancestors a few rounds deep. Stored ancestors
/// share the caps of the live capture: they may only use what the live messages left of the
/// message and character allowance, and anything omitted or shortened marks the capture capped.
/// The reader's answer is trimmed immediately, so an oversized store can not inflate a snapshot.
struct MailStoredAncestorFill: Sendable {
  static let maxRounds = 8

  struct Filled: Sendable {
    var records: [MailMessageRecord] = []
    var missing: Set<String> = []
    var capReasons: [MailThreadCoverage.CapReason] = []

    mutating func cap(_ reason: MailThreadCoverage.CapReason) {
      if !capReasons.contains(reason) { capReasons.append(reason) }
    }
  }

  let reader: MailStoredMessageReader
  let caller: MailCaller
  let limits: MailConnectorLimits
  /// What the live messages left of `maxMessages` and `maxTotalChars`.
  var messagesLeft: Int
  var charsLeft: Int

  /// `missing` are the referenced IDs neither read live nor known yet; `known` is everything
  /// already in hand. Stops on cancellation or when the connector is switched off: the connector's
  /// final gate then discards the capture.
  func run(missing: Set<String>, known: Set<String>) async -> Filled {
    var filled = Filled(missing: missing)
    var found: [String: MailMessageRecord] = [:]
    var knownNow = known
    var asked = Set<String>()
    var messagesLeft = max(self.messagesLeft, 0)
    var charsLeft = max(self.charsLeft, 0)

    for _ in 0..<Self.maxRounds {
      let pending = filled.missing.subtracting(asked)
      guard !pending.isEmpty, !Task.isCancelled, caller.isEnabled() else { break }
      guard messagesLeft > 0 else {
        filled.cap(.messageCount)
        break
      }
      guard charsLeft > 0 else {
        filled.cap(.totalChars)
        break
      }
      guard let deadline = caller.budget.nextCallDeadline() else { break }
      let ids = Array(pending.sorted().prefix(min(limits.maxMissingIDs, messagesLeft)))
      asked.formUnion(ids)
      let wanted = Set(ids)
      let reader = self.reader
      guard
        case .value(let records) = await MailBoundedWait.race(
          deadline: deadline, operation: { await reader(ids) })
      else { break }
      let fresh = records.filter { wanted.contains($0.messageID) && found[$0.messageID] == nil }
        .sorted(by: Self.newestFirst)
      for record in fresh {
        guard messagesLeft > 0 else {
          filled.cap(.messageCount)
          break
        }
        guard let kept = fit(record, charsLeft: charsLeft, into: &filled) else { continue }
        found[kept.messageID] = kept
        knownNow.insert(kept.messageID)
        messagesLeft -= 1
        charsLeft -= kept.text.count
        filled.missing.formUnion(kept.references + [kept.inReplyTo].compactMap { $0 })
      }
      filled.missing.subtract(knownNow)
    }
    filled.records = Array(found.values)
    return filled
  }

  /// The record cut to the per-message cap and to what is left of the total, or nil when too
  /// little room is left for it to be worth keeping. A cut text gets its own content hash so the
  /// record still states what it carries; stored ancestors are context and never re-persisted.
  private func fit(
    _ record: MailMessageRecord, charsLeft: Int, into filled: inout Filled
  ) -> MailMessageRecord? {
    var kept = record
    var length = record.text.count
    var shortened = false
    if length > limits.maxCharsPerMessage {
      length = limits.maxCharsPerMessage
      shortened = true
      filled.cap(.perMessageChars)
    }
    if length > charsLeft {
      filled.cap(.totalChars)
      guard charsLeft >= limits.minMessageChars else { return nil }
      length = charsLeft
      shortened = true
    }
    guard shortened else { return record }
    kept.text = String(record.text.prefix(length))
    kept.textTruncated = true
    kept.contentHash = MailMessageRecord.contentHash(
      subject: kept.subject, sender: kept.sender, text: kept.text)
    return kept
  }

  private static func newestFirst(_ lhs: MailMessageRecord, _ rhs: MailMessageRecord) -> Bool {
    let left = lhs.dateSent ?? .distantPast
    let right = rhs.dateSent ?? .distantPast
    return left != right ? left > right : lhs.messageID > rhs.messageID
  }
}
