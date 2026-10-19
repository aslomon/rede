import XCTest

@testable import Rede

/// Caps, absolute time budget and what survives them.
final class MailConnectorLimitsTests: XCTestCase {

  /// A single chain of `count` messages: each replies to the previous one; the newest is selected.
  private func chain(count: Int, bodyLength: Int) -> FakeMailTransport {
    let fake = FakeMailTransport()
    for index in 1...count {
      fake.add(
        FakeMessage(
          appleID: index, messageID: MailFixture.id("c\(index)"),
          references: index > 1 ? [MailFixture.id("c\(index - 1)")] : [],
          inReplyTo: index > 1 ? MailFixture.id("c\(index - 1)") : nil,
          body: String(repeating: "x", count: bodyLength), dateSent: MailFixture.date(index)))
    }
    fake.viewers = [FakeViewer(id: 7, selected: [count], visible: Array(1...count))]
    return fake
  }

  func testFiveHundredMessageChainStopsAt200KeepingTheNewestAndTheSeed() async throws {
    let fake = chain(count: 500, bodyLength: 2_000)
    let clock = VirtualClock()
    fake.clock = clock
    fake.tick = .milliseconds(20)
    let connector = MailFixture.connector(fake, clock: clock.connectorClock)

    let snapshot = try await unwrapAsync {
      await connector.capture(front: MailFixture.viewerFacts).snapshot
    }

    XCTAssertEqual(snapshot.messages.count, 200)
    XCTAssertEqual(snapshot.coverage.completeness, .capped)
    XCTAssertTrue(snapshot.coverage.capReasons.contains(.messageCount))
    XCTAssertEqual(snapshot.coverage.linkedUnread, 300)
    XCTAssertEqual(snapshot.messages.last?.messageID, "c500@synthetic.invalid", "latest seed kept")
    XCTAssertEqual(snapshot.messages.first?.messageID, "c301@synthetic.invalid", "newest 200 kept")
    XCTAssertEqual(
      snapshot.messages.map(\.dateSent),
      snapshot.messages.map(\.dateSent).sorted { ($0 ?? .distantPast) < ($1 ?? .distantPast) },
      "chronological order preserved")
    XCTAssertLessThan(snapshot.coverage.elapsedMs, 3_000)
  }

  func testTotalCharacterCapStopsReadingAndMarksTheThreadCapped() async throws {
    var limits = MailConnectorLimits()
    limits.maxTotalChars = 10_000
    limits.maxCharsPerMessage = 4_000
    let fake = chain(count: 12, bodyLength: 3_000)
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, limits: limits).capture(front: MailFixture.viewerFacts)
        .snapshot
    }

    XCTAssertLessThanOrEqual(snapshot.coverage.charsKept, 10_000)
    XCTAssertEqual(snapshot.coverage.charsKept, snapshot.messages.reduce(0) { $0 + $1.text.count })
    XCTAssertTrue(snapshot.coverage.capReasons.contains(.totalChars))
    XCTAssertEqual(snapshot.coverage.completeness, .capped)
    XCTAssertEqual(snapshot.messages.last?.messageID, "c12@synthetic.invalid")
    XCTAssertFalse(snapshot.persistenceEligible && snapshot.messages.isEmpty)
  }

  func testPerMessageCapTruncatesAndFlagsTheRecord() async throws {
    var limits = MailConnectorLimits()
    limits.maxCharsPerMessage = 100
    let fake = chain(count: 2, bodyLength: 300)
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, limits: limits).capture(front: MailFixture.viewerFacts)
        .snapshot
    }

    XCTAssertTrue(snapshot.messages.allSatisfy { $0.text.count == 100 && $0.textTruncated })
    XCTAssertTrue(snapshot.coverage.capReasons.contains(.perMessageChars))
  }

  func testCompoundBudgetShortensCallsInsteadOfStackingTwoSecondWaits() async throws {
    let fake = chain(count: 40, bodyLength: 10)
    let clock = VirtualClock()
    fake.clock = clock
    fake.tick = .milliseconds(1_100)
    let connector = MailFixture.connector(fake, clock: clock.connectorClock)

    _ = await connector.capture(front: MailFixture.viewerFacts, deadline: .seconds(3))

    let calls = fake.calls
    XCTAssertLessThanOrEqual(calls.count, 4, "no new call once the 3 s budget is spent")
    for call in calls {
      XCTAssertLessThanOrEqual(
        call.deadline, .seconds(3) - call.at, "deadline never exceeds what is left")
      XCTAssertLessThanOrEqual(call.deadline, .seconds(2))
    }
    XCTAssertEqual(calls.last.map { $0.deadline < .seconds(2) }, true, "last call was shortened")
  }

  func testBudgetRunningOutAfterTheSeedYieldsACappedSnapshotWithTheSeed() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let clock = VirtualClock()
    fake.clock = clock
    fake.tick = .milliseconds(700)
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, clock: clock.connectorClock)
        .capture(front: MailFixture.viewerFacts, deadline: .seconds(3)).snapshot
    }

    XCTAssertEqual(snapshot.messages.map(\.provenance), [.viewerSelected])
    XCTAssertEqual(snapshot.coverage.completeness, .capped)
    XCTAssertTrue(snapshot.coverage.capReasons.contains(.deadline))
    XCTAssertEqual(snapshot.coverage.linkedUnread, 5)
    XCTAssertEqual(fake.bodyIDsRead, [6], "only the opened message")
  }

  func testBudgetGoneBeforeTheSeedBodyFallsBackWithoutReadingAnyBody() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let clock = VirtualClock()
    fake.clock = clock
    fake.tick = .milliseconds(1_600)
    let outcome = await MailFixture.connector(fake, clock: clock.connectorClock)
      .capture(front: MailFixture.viewerFacts, deadline: .seconds(3))

    guard case .fallback(let fallback) = outcome else { return XCTFail("expected fallback") }
    XCTAssertEqual(fallback.reason, .deadline)
    XCTAssertTrue(fake.bodyIDsRead.isEmpty)
    XCTAssertEqual(outcome.coverage.completeness, .unavailable)
  }

  func testVisibleCeilingIsReportedAsACapReason() async throws {
    var limits = MailConnectorLimits()
    limits.visibleCeiling = 8  // the fixture shows 12
    let fake = MailFixture.sixLinkedPlusDecoys()
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, limits: limits).capture(front: MailFixture.viewerFacts)
        .snapshot
    }

    XCTAssertTrue(snapshot.coverage.capReasons.contains(.visibleCeiling))
    XCTAssertEqual(snapshot.coverage.completeness, .capped)
  }

  // MARK: - Stored ancestors share the live caps

  /// One selected message citing `count` ancestors that only the store has. The store answers each
  /// request with records of `ancestorLength` characters (one shared buffer, so the fixture is
  /// cheap) that each cite one deeper ancestor, so every round finds more.
  private func oversizedStore(
    count: Int, ancestorLength: Int, requested: LookupCounter
  ) -> (FakeMailTransport, MailStoredMessageReader) {
    let fake = FakeMailTransport()
    let ancestors = (1...count).map { MailFixture.id("a\($0)") }
    fake.add(
      FakeMessage(
        appleID: 1, messageID: MailFixture.id("seed"), references: ancestors,
        inReplyTo: ancestors.last, body: String(repeating: "s", count: 100),
        dateSent: MailFixture.date(1_000)))
    fake.viewers = [FakeViewer(id: 7, selected: [1], visible: [1])]
    let text = String(repeating: "x", count: ancestorLength)
    let reader: MailStoredMessageReader = { ids in
      requested.add(ids.count)
      return ids.enumerated().map { offset, id in
        MailMessageRecord(
          messageID: id, references: ["deeper-\(id)"], inReplyTo: nil, subject: "Budget 2026",
          sender: "anna@example.com", recipients: [], dateSent: MailFixture.date(offset),
          dateReceived: nil, mailboxName: nil, text: text, textTruncated: false,
          contentHash: "stored", capturedAt: MailFixture.date(0), provenance: .viewerSelected)
      }
    }
    return (fake, reader)
  }

  func testOversizedStoreAnswerStaysInsideTheSharedCharacterCap() async throws {
    let limits = MailConnectorLimits()
    let requested = LookupCounter()
    let (fake, reader) = oversizedStore(
      count: 150, ancestorLength: limits.maxCharsPerMessage, requested: requested)
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, stored: reader).capture(front: MailFixture.viewerFacts)
        .snapshot
    }

    let storedChars = snapshot.storedAncestors.reduce(0) { $0 + $1.text.count }
    // 150 × 200 000 characters were on offer; with the 100-character seed only 2 000 000 fit.
    XCTAssertEqual(snapshot.coverage.charsKept + storedChars, limits.maxTotalChars)
    XCTAssertEqual(snapshot.storedAncestors.count, 10, "nine whole records and one cut to fit")
    XCTAssertEqual(snapshot.storedAncestors.filter(\.textTruncated).count, 1)
    XCTAssertTrue(
      snapshot.storedAncestors.allSatisfy { $0.text.count <= limits.maxCharsPerMessage })
    XCTAssertEqual(snapshot.coverage.completeness, .capped)
    XCTAssertTrue(snapshot.coverage.capReasons.contains(.totalChars))
    XCTAssertGreaterThan(snapshot.coverage.missingIDs.count, 100, "the omitted ones stay missing")
    let cut = try XCTUnwrap(snapshot.storedAncestors.first { $0.textTruncated })
    XCTAssertEqual(
      cut.contentHash,
      MailMessageRecord.contentHash(subject: cut.subject, sender: cut.sender, text: cut.text))
    XCTAssertEqual(snapshot.messages.map(\.provenance), [.viewerSelected], "the seed is kept")
    XCTAssertTrue(snapshot.persistenceEligible)
    XCTAssertEqual(requested.total, 150, "the exhausted allowance stops further rounds")
  }

  func testStoredAncestorsNeverExceedWhatTheMessageCapLeavesOverTheLiveMessages() async throws {
    var limits = MailConnectorLimits()
    limits.maxMessages = 5
    let requested = LookupCounter()
    let (fake, reader) = oversizedStore(count: 150, ancestorLength: 50, requested: requested)
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, limits: limits, stored: reader)
        .capture(front: MailFixture.viewerFacts).snapshot
    }

    XCTAssertEqual(snapshot.messages.count, 1)
    XCTAssertEqual(snapshot.storedAncestors.count, 4, "5 messages minus the live seed")
    XCTAssertEqual(requested.total, 4, "the store is only asked for what can be kept")
    XCTAssertEqual(snapshot.coverage.completeness, .capped)
    XCTAssertTrue(snapshot.coverage.capReasons.contains(.messageCount))
    XCTAssertEqual(snapshot.messages.last?.provenance, .viewerSelected)
  }
}
