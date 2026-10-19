import Foundation

/// Earlier messages the store already holds, by normalized Message-ID. The default finds none;
/// the store owner injects the real lookup so a thread can be completed while Mail is away.
typealias MailStoredMessageReader = @Sendable ([String]) async -> [MailMessageRecord]

/// Builds a thread snapshot from one viewer. The viewer has already been bound to the front
/// window (or, for compose, to the draft's parent); nothing here decides binding.
struct MailViewerCapture: Sendable {
  let caller: MailCaller
  let limits: MailConnectorLimits
  let storedMessages: MailStoredMessageReader
  let now: @Sendable () -> Date

  /// `expectedSeedIDs` pins the selection to a known parent (compose); a changed selection then
  /// means the binding no longer holds. `knownBodies` are bodies already read this capture.
  func run(
    viewerID: String,
    binding: MailThreadCoverage.Binding,
    expectedSeedIDs: Set<String>? = nil,
    knownBodies: [String: String] = [:],
    quoteVerified: Bool = false
  ) async -> MailCaptureOutcome {
    var session = MailViewerSession(caller: caller, limits: limits, viewerID: viewerID)
    for (handle, text) in knownBodies { session.store(text, for: handle) }

    switch await caller.call(.viewerState, [viewerID, String(limits.visibleCeiling)]) {
    case .failure(let failure): return fallback(failure.fallbackReason, failure.automation)
    case .success(let reply):
      guard let state = MailEventRows.viewerState(reply) else { return fallback(.malformedReply) }
      if let refusal = prepare(&session, state: state, expected: expectedSeedIDs) {
        return fallback(refusal)
      }
    }

    await session.readHeaders(for: session.seeds)
    await session.readBodies(for: session.seeds, messageBudget: session.seeds.count)
    if session.fatal == nil { await session.readHeaders(for: session.candidates) }
    if let failure = session.fatal { return fallback(failure.fallbackReason, failure.automation) }

    let linked = linkedCandidates(session)
    let bodyBudget = max(limits.maxMessages - session.seeds.count, 0)
    if linked.metadata.count > bodyBudget { session.cap(.messageCount) }
    await session.readBodies(for: linked.metadata, messageBudget: bodyBudget)
    if let failure = session.fatal { return fallback(failure.fallbackReason, failure.automation) }
    guard session.seeds.contains(where: { session.bodies[$0.appleID] != nil }) else {
      return fallback(session.capReasons.contains(.deadline) ? .deadline : .bodyUnavailable)
    }
    return await assemble(session, linked: linked, binding: binding, quoteVerified: quoteVerified)
  }

  // MARK: - Seeds and candidates

  /// Fills seeds and candidates from the viewer state; returns the reason to give up, if any.
  private func prepare(
    _ session: inout MailViewerSession, state: MailViewerState, expected: Set<String>?
  ) -> MailCaptureFallbackReason? {
    guard state.selectedCount > 0 else { return .noSelection }
    guard state.selectedCount <= limits.maxSeeds else { return .selectionTooLarge }
    guard state.selected.count == state.selectedCount else { return .malformedReply }
    if let expected, Set(state.selected.compactMap(\.messageID)) != expected {
      return .composeUnbound
    }
    session.seeds = state.selected.sorted(by: Self.newestFirst)
    let seedHandles = Set(session.seeds.map(\.appleID))
    let seedSubjects = Set(session.seeds.map(\.normalizedSubject))
    if state.visibleCount > limits.visibleCeiling { session.cap(.visibleCeiling) }
    let prefilter = state.visibleCount > limits.subjectPrefilterThreshold
    var seen = seedHandles
    // Messages without a Message-ID can not be referenced, so they can never be linked.
    let readable = state.visible.filter { $0.messageID != nil && seen.insert($0.appleID).inserted }
    let kept =
      prefilter ? readable.filter { seedSubjects.contains($0.normalizedSubject) } : readable
    session.candidates = kept.sorted {
      let lhs = seedSubjects.contains($0.normalizedSubject)
      let rhs = seedSubjects.contains($1.normalizedSubject)
      return lhs != rhs ? lhs : Self.newestFirst($0, $1)
    }
    return nil
  }

  fileprivate struct Linked {
    var metadata: [MailMessageMetadata]
    var componentIDs: Set<String>
  }

  fileprivate func linkedCandidates(_ session: MailViewerSession) -> Linked {
    func node(_ meta: MailMessageMetadata) -> MailLinkNode {
      MailLinkNode(
        key: meta.appleID, messageID: meta.messageID,
        references: session.headers[meta.appleID]?.linkTargets ?? [])
    }
    let result = MailThreadLinker.link(
      seeds: session.seeds.map(node),
      candidates: session.candidates.filter { session.headers[$0.appleID] != nil }.map(node))
    let linkedKeys = Set(result.linkedKeys)
    let metadata = session.candidates.filter { linkedKeys.contains($0.appleID) }
      .sorted(by: Self.newestFirst)
    return Linked(metadata: metadata, componentIDs: result.componentIDs)
  }

  static func newestFirst(_ lhs: MailMessageMetadata, _ rhs: MailMessageMetadata) -> Bool {
    switch (lhs.dateSent, rhs.dateSent) {
    case (let left?, let right?) where left != right: return left > right
    case (nil, .some): return false
    case (.some, nil): return true
    default: return (lhs.messageID ?? "") > (rhs.messageID ?? "")
    }
  }

  private func fallback(
    _ reason: MailCaptureFallbackReason, _ automation: MailAutomationState = .granted
  ) -> MailCaptureOutcome {
    .fallback(
      MailCaptureFallback(
        reason: reason, automation: automation, elapsedMs: caller.budget.elapsedMs))
  }
}

extension MailViewerCapture {
  fileprivate func assemble(
    _ session: MailViewerSession, linked: Linked, binding: MailThreadCoverage.Binding,
    quoteVerified: Bool
  ) async -> MailCaptureOutcome {
    let captured = now()
    let seedHandles = Set(session.seeds.map(\.appleID))
    var records: [MailMessageRecord] = []
    for meta in session.seeds + linked.metadata {
      guard let text = session.bodies[meta.appleID] else { continue }
      records.append(
        record(
          meta, text: text, session: session, captured: captured,
          isSeed: seedHandles.contains(meta.appleID)))
    }
    records.sort(by: Self.oldestFirst)

    let liveIDs = Set(records.map(\.messageID))
    let knownIDs = liveIDs.union((session.seeds + linked.metadata).compactMap(\.messageID))
    let cited = (session.seeds + linked.metadata).flatMap {
      session.headers[$0.appleID]?.linkTargets ?? []
    }
    let filler = MailStoredAncestorFill(
      reader: storedMessages, caller: caller, limits: limits,
      messagesLeft: limits.maxMessages - records.count,
      charsLeft: limits.maxTotalChars - session.charsKept)
    let filled = await filler.run(
      missing: Set(cited).subtracting(knownIDs), known: knownIDs)
    let stored = filled.records
    let missing = filled.missing
    var capReasons = session.capReasons
    for reason in filled.capReasons where !capReasons.contains(reason) { capReasons.append(reason) }

    let linkedUnread = linked.metadata.filter { session.bodies[$0.appleID] == nil }.count
    let analyzable = session.seeds.allSatisfy {
      $0.messageID != nil && session.headers[$0.appleID] != nil
    }
    var coverage = MailThreadCoverage(
      binding: binding, completeness: .closedSet, automation: .granted,
      fetched: records.count, storedFilled: stored.count,
      missingIDs: Array(missing.sorted().prefix(limits.maxMissingIDs)),
      linkedUnread: linkedUnread, charsKept: session.charsKept,
      elapsedMs: caller.budget.elapsedMs, capReasons: capReasons,
      quoteVerified: quoteVerified)
    if !capReasons.isEmpty || linkedUnread > 0 {
      coverage.completeness = .capped
    } else if !analyzable {
      coverage.completeness = .openedOnly
    } else if !missing.isEmpty {
      coverage.completeness = .missingReferences
    }
    let component = linked.componentIDs.union(liveIDs).union(stored.map(\.messageID))
    return .captured(
      MailThreadSnapshot(
        subjectNormalized: session.seeds.first?.normalizedSubject ?? "",
        messages: records, storedAncestors: stored.sorted(by: Self.oldestFirst),
        seedMessageIDs: records.filter { $0.provenance == .viewerSelected }.map(\.messageID),
        componentIDs: component.sorted(), coverage: coverage, capturedAt: captured))
  }

  fileprivate func record(
    _ meta: MailMessageMetadata, text: String, session: MailViewerSession, captured: Date,
    isSeed: Bool
  ) -> MailMessageRecord {
    let parsed = session.headers[meta.appleID]
    let id =
      meta.messageID
      ?? MailIdentity.syntheticMessageID(sender: meta.sender, dateSent: meta.dateSent, text: text)
    let extraReplies = Array((parsed?.inReplyTo ?? []).dropFirst())
    let references =
      (parsed?.references ?? [])
      + extraReplies.filter {
        !(parsed?.references ?? []).contains($0)
      }
    return MailMessageRecord(
      messageID: id, references: references, inReplyTo: parsed?.inReplyTo.first,
      subject: meta.subject, sender: meta.sender, recipients: [], dateSent: meta.dateSent,
      dateReceived: nil, mailboxName: meta.mailboxName, text: text,
      textTruncated: session.truncated.contains(meta.appleID),
      contentHash: MailMessageRecord.contentHash(
        subject: meta.subject, sender: meta.sender, text: text),
      capturedAt: captured, provenance: isSeed ? .viewerSelected : .viewerVisible)
  }

  fileprivate static func oldestFirst(_ lhs: MailMessageRecord, _ rhs: MailMessageRecord) -> Bool {
    let left = lhs.dateSent ?? .distantPast
    let right = rhs.dateSent ?? .distantPast
    return left != right ? left < right : lhs.messageID < rhs.messageID
  }
}
