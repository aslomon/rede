import XCTest

@testable import Rede

/// Viewer-bound thread capture against a fake transport: identity by reference graph, metadata
/// before bodies, and honest coverage.
final class MailConnectorThreadTests: XCTestCase {

  private func normalized(_ names: String...) -> [String] {
    names.compactMap { MailIdentity.normalizedMessageID(MailFixture.id($0)) }
  }

  func testSixLinkedMessagesAreCapturedAndSameSubjectDecoysAreNeverRead() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let outcome = await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts)

    let snapshot = try XCTUnwrap(outcome.snapshot)
    XCTAssertEqual(
      snapshot.messages.map(\.messageID), normalized("m1", "m2", "m3", "m4", "m5", "m6"))
    XCTAssertEqual(fake.bodyIDsRead, MailFixture.linkedAppleIDs, "bodies only for linked messages")
    XCTAssertTrue(fake.bodyIDsRead.isDisjoint(with: MailFixture.decoyAppleIDs))
    XCTAssertEqual(snapshot.coverage.binding, .viewerSelected)
    XCTAssertEqual(snapshot.coverage.completeness, .closedSet)
    XCTAssertEqual(snapshot.coverage.fetched, 6)
    XCTAssertTrue(snapshot.coverage.missingIDs.isEmpty)
    XCTAssertTrue(snapshot.persistenceEligible)
    XCTAssertEqual(snapshot.seedMessageIDs, normalized("m6"))
    XCTAssertEqual(snapshot.componentIDs, normalized("m1", "m2", "m3", "m4", "m5", "m6"))
    XCTAssertEqual(snapshot.messages.last?.provenance, .viewerSelected)
    XCTAssertEqual(snapshot.messages.first?.provenance, .viewerVisible)
    XCTAssertEqual(snapshot.subjectNormalized, "budget 2026")
  }

  func testOnlyFixedReadHandlersAreUsedAndNeverOutgoingContent() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    _ = await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts)

    let used = Set(fake.handlersCalled)
    XCTAssertTrue(used.isSubset(of: [.viewerIndex, .viewerState, .headersBatch, .bodiesBatch]))
    XCTAssertFalse(used.contains(.outgoingMeta), "viewer capture never looks at drafts")
    XCTAssertEqual(fake.handlersCalled.first, .viewerIndex, "binding precedes every message read")
  }

  func testSelectingADecoyYieldsItsOwnChainNotTheLinkedThread() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers[0].selected = [14]
    let outcome = await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts)

    let snapshot = try XCTUnwrap(outcome.snapshot)
    XCTAssertEqual(snapshot.messages.map(\.messageID), normalized("d1", "d2", "d3", "d4"))
    XCTAssertTrue(fake.bodyIDsRead.isDisjoint(with: MailFixture.linkedAppleIDs))
  }

  func testMissingReferenceIsReportedAndStoreFillClosesTheSet() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers[0].visible.removeAll { $0 == 2 }

    let open = try await unwrapAsync {
      await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts).snapshot
    }
    XCTAssertEqual(open.coverage.completeness, .missingReferences)
    XCTAssertEqual(open.coverage.missingIDs, normalized("m2"))
    XCTAssertEqual(open.coverage.statusText, "Referenzierte Nachrichten erfasst, 1 fehlt")

    let ancestor = storedRecord("m2", references: ["m1"])
    let filled = try await unwrapAsync {
      await MailFixture.connector(
        fake, stored: { ids in ids.contains(ancestor.messageID) ? [ancestor] : [] }
      )
      .capture(front: MailFixture.viewerFacts).snapshot
    }
    XCTAssertEqual(filled.coverage.completeness, .closedSet)
    XCTAssertEqual(filled.coverage.statusText, "Alle referenzierten Nachrichten erfasst (6)")
    XCTAssertEqual(filled.coverage.storedFilled, 1)
    XCTAssertEqual(filled.storedAncestors.map(\.messageID), [ancestor.messageID])
    XCTAssertFalse(
      filled.messages.contains { $0.messageID == ancestor.messageID }, "never re-persisted")
  }

  func testReferenceCoverageNeverClaimsAFullOrLatestThread() {
    let closed = MailThreadCoverage(
      binding: .viewerSelected, completeness: .closedSet, automation: .granted, fetched: 4,
      storedFilled: 2)
    var gaps = closed
    gaps.completeness = .missingReferences
    gaps.missingIDs = ["a@x", "b@x", "c@x"]
    XCTAssertEqual(closed.statusText, "Alle referenzierten Nachrichten erfasst (6)")
    XCTAssertEqual(gaps.statusText, "Referenzierte Nachrichten erfasst, 3 fehlen")

    var other = closed
    let everyText =
      [closed.statusText, gaps.statusText]
      + [MailThreadCoverage.Completeness.openedOnly, .capped, .unavailable].map {
        other.completeness = $0
        return other.statusText
      }
    let overclaims = ["vollständig", "komplett", "gesamt", "neueste", "aktuell", "letzte"]
    for text in everyText {
      for word in overclaims {
        XCTAssertFalse(text.lowercased().contains(word), "\(text) claims more than was seen")
      }
    }
  }

  func testStoredAncestorThatCitesAnUnknownMessageKeepsTheGapOpen() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers[0].visible.removeAll { $0 == 2 }
    let ancestor = storedRecord("m2", references: ["m1", "ghost"])
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, stored: { _ in [ancestor] }).capture(
        front: MailFixture.viewerFacts
      ).snapshot
    }

    XCTAssertEqual(snapshot.coverage.completeness, .missingReferences)
    XCTAssertEqual(snapshot.coverage.missingIDs, ["ghost@synthetic.invalid"])
  }

  func testSeedWithoutMessageIDGetsSyntheticIdentityAndIsNeverClosed() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.messages[6]?.messageID = nil
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts).snapshot
    }

    let seed = try XCTUnwrap(snapshot.messages.first { $0.provenance == .viewerSelected })
    XCTAssertTrue(seed.hasSyntheticIdentity)
    XCTAssertTrue(seed.messageID.hasPrefix("synthetic:"))
    XCTAssertEqual(snapshot.messages.count, 6, "its own References still reach the ancestors")
    XCTAssertEqual(
      snapshot.coverage.completeness, .openedOnly, "no reply can cite it: never closed")
    XCTAssertEqual(snapshot.coverage.statusText, "Verlauf nur teilweise prüfbar (6 Nachrichten)")
    XCTAssertTrue(snapshot.componentIDs.contains(seed.messageID))
    XCTAssertTrue(snapshot.persistenceEligible)
  }

  func testLoneSeedWithoutMessageIDIsJustTheOpenedMessage() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.messages[6]?.messageID = nil
    fake.messages[6]?.references = []
    fake.messages[6]?.inReplyTo = nil
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts).snapshot
    }

    XCTAssertEqual(snapshot.messages.count, 1)
    XCTAssertEqual(snapshot.coverage.completeness, .openedOnly)
    XCTAssertEqual(snapshot.coverage.statusText, "nur geöffnete Nachricht")
  }

  func testUnlinkableVisibleMessagesWithoutIDsAreIgnored() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.messages[3]?.messageID = nil
    fake.messages[5]?.references = []
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts).snapshot
    }

    XCTAssertFalse(fake.bodyIDsRead.contains(3))
    XCTAssertFalse(snapshot.messages.contains { $0.hasSyntheticIdentity })
  }

  func testMessageRecordsCarryReferencesHashAndNoRecipients() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts).snapshot
    }
    let last = try XCTUnwrap(snapshot.messages.last)

    XCTAssertEqual(last.references, normalized("m1", "m2", "m3", "m4", "m5"))
    XCTAssertEqual(last.inReplyTo, normalized("m5")[0])
    XCTAssertEqual(
      last.contentHash,
      MailMessageRecord.contentHash(
        subject: last.subject, sender: last.sender, text: "Linked body 6"))
    XCTAssertTrue(last.recipients.isEmpty)
    XCTAssertEqual(last.mailboxName, "Posteingang")
    XCTAssertEqual(last.capturedAt, Date(timeIntervalSince1970: 1_900_000_000))
  }

  func testSelectionOfFourMessagesOrNoneReadsNoBodies() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers[0].selected = [1, 2, 3, 4]
    let bulk = await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts)
    guard case .fallback(let tooMany) = bulk else { return XCTFail("expected fallback") }
    XCTAssertEqual(tooMany.reason, .selectionTooLarge)

    fake.viewers[0].selected = []
    guard
      case .fallback(let none) = await MailFixture.connector(fake).capture(
        front: MailFixture.viewerFacts)
    else { return XCTFail("expected fallback") }
    XCTAssertEqual(none.reason, .noSelection)
    XCTAssertTrue(fake.bodyIDsRead.isEmpty)
    XCTAssertTrue(fake.headerIDsRead.isEmpty)
  }

  func testLargeVisibleListOnlyReadsHeadersOfSameSubjectCandidates() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    var limits = MailConnectorLimits()
    limits.subjectPrefilterThreshold = 5  // 12 visible messages exceed it
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake, limits: limits).capture(front: MailFixture.viewerFacts)
        .snapshot
    }

    XCTAssertFalse(fake.headerIDsRead.contains(21), "other subjects are never examined")
    XCTAssertFalse(fake.headerIDsRead.contains(22))
    XCTAssertTrue(
      fake.headerIDsRead.isSuperset(of: [11, 12, 13, 14]), "subject is a pre-filter only")
    XCTAssertEqual(snapshot.messages.count, 6)
  }

  private func storedRecord(_ name: String, references: [String]) -> MailMessageRecord {
    MailMessageRecord(
      messageID: MailIdentity.normalizedMessageID(MailFixture.id(name))!,
      references: references.compactMap { MailIdentity.normalizedMessageID(MailFixture.id($0)) },
      inReplyTo: nil, subject: "Budget 2026", sender: "anna@example.com", recipients: [],
      dateSent: MailFixture.date(2), dateReceived: nil, mailboxName: nil, text: "stored",
      textTruncated: false, contentHash: "h", capturedAt: MailFixture.date(9),
      provenance: .viewerSelected)
  }
}
