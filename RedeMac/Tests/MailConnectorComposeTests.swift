import XCTest

@testable import Rede

/// Compose binding is a heuristic: it may bind ("composeMatched") but never prove, never persist,
/// and any doubt means no thread at all.
final class MailConnectorComposeTests: XCTestCase {

  private let recipient = "anna@example.com"

  /// The linked-thread mailbox plus a visible compose window answering message 6, which is
  /// selected in a second (background) viewer. The draft quotes the parent, as a real reply does.
  private func composeFixture(
    quote: String? = "Am 1. Mai schrieb Anna:\n> Linked body 6"
  ) -> (FakeMailTransport, MailWindowFacts) {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers[0].windowIndex = 2
    fake.drafts = [FakeDraft(subject: "Re: Budget 2026", recipients: [recipient])]
    let facts = MailWindowFacts(
      kind: .compose, windowTitle: "Re: Budget 2026",
      composeRecipients: ["Anna <\(recipient)>"], composeQuote: quote)
    return (fake, facts)
  }

  func testMatchedDraftBindsParentThreadButIsNeverPersistable() async throws {
    let (fake, facts) = composeFixture()
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake).capture(front: facts).snapshot
    }

    XCTAssertEqual(snapshot.coverage.binding, .composeMatched)
    XCTAssertTrue(snapshot.coverage.quoteVerified, "a parent is only bound through its quote")
    XCTAssertFalse(snapshot.persistenceEligible, "compose-bound threads are live context only")
    XCTAssertEqual(snapshot.messages.count, 6)
    XCTAssertEqual(fake.bodyIDsRead, MailFixture.linkedAppleIDs)
    XCTAssertTrue(fake.bodyIDsRead.isDisjoint(with: MailFixture.decoyAppleIDs))
    XCTAssertFalse(fake.handlersCalled.isEmpty)
  }

  func testDraftWithoutAQuoteIsNeverBoundOnSubjectAndParticipantsAlone() async {
    let quotes: [String?] = [nil, "", "  \n", ">  >\n> \u{200B}"]
    for quote in quotes {
      let (fake, facts) = composeFixture(quote: quote)
      let outcome = await MailFixture.connector(fake).capture(front: facts)

      guard case .fallback(let fallback) = outcome else { return XCTFail("expected fallback") }
      XCTAssertEqual(fallback.reason, .composeUnbound, "quote \(String(describing: quote))")
      XCTAssertNil(outcome.snapshot)
      XCTAssertTrue(fake.calls.isEmpty, "nothing is asked, least of all a parent body")
    }
  }

  func testQuoteThatRepeatsTheParentOpeningVerifiesTheMatchWithoutAnExtraBodyRead() async throws {
    let (fake, _) = composeFixture()
    fake.messages[6]?.body = "Hallo Anna, die Zahlen für das Budget 2026 liegen jetzt vor."
    let facts = MailWindowFacts(
      kind: .compose, windowTitle: "Re: Budget 2026", composeRecipients: [recipient],
      composeQuote:
        "Am 1. Mai schrieb Anna:\n> Hallo Anna, die Zahlen für das\n> Budget 2026 liegen jetzt vor."
    )
    let snapshot = try await unwrapAsync {
      await MailFixture.connector(fake).capture(front: facts).snapshot
    }

    XCTAssertTrue(snapshot.coverage.quoteVerified)
    XCTAssertEqual(snapshot.coverage.binding, .composeMatched)
    XCTAssertFalse(snapshot.persistenceEligible)
    let parentReads = fake.calls.filter {
      $0.handler == .bodiesBatch && $0.args.suffix(1) == ["6"]
    }
    XCTAssertEqual(parentReads.count, 1, "the parent body read for the quote is reused")
  }

  func testQuoteThatContradictsTheParentRulesItOut() async {
    let (fake, _) = composeFixture()
    let facts = MailWindowFacts(
      kind: .compose, windowTitle: "Re: Budget 2026", composeRecipients: [recipient],
      composeQuote: "> Etwas völlig anderes, das nie geschrieben wurde und lang genug ist.")
    let outcome = await MailFixture.connector(fake).capture(front: facts)

    guard case .fallback(let fallback) = outcome else { return XCTFail("expected fallback") }
    XCTAssertEqual(fallback.reason, .composeUnbound)
    XCTAssertEqual(fake.bodyIDsRead, [6], "only the one candidate parent was opened")
  }

  func testUnrelatedViewerSelectionIsNeverInjected() async {
    let (fake, facts) = composeFixture()
    fake.viewers[0].selected = [21]  // "Lunch" from someone else
    let outcome = await MailFixture.connector(fake).capture(front: facts)

    guard case .fallback(let fallback) = outcome else { return XCTFail("expected fallback") }
    XCTAssertEqual(fallback.reason, .composeUnbound)
    XCTAssertTrue(fake.bodyIDsRead.isEmpty)
    XCTAssertTrue(fake.headerIDsRead.isEmpty)
  }

  func testTwoMatchingDraftsAreUnboundAndNoViewerIsTouched() async {
    let (fake, facts) = composeFixture()
    fake.drafts.append(FakeDraft(id: 901, subject: "Re: Budget 2026", recipients: [recipient]))
    let outcome = await MailFixture.connector(fake).capture(front: facts)

    guard case .fallback(let fallback) = outcome else { return XCTFail("expected fallback") }
    XCTAssertEqual(fallback.reason, .composeUnbound)
    XCTAssertEqual(fake.handlersCalled, [.outgoingMeta])
  }

  func testInvisibleOrDifferentDraftsDoNotMatch() async {
    let (fake, original) = composeFixture()
    var facts = original
    fake.drafts = [FakeDraft(subject: "Re: Budget 2026", visible: false, recipients: [recipient])]
    var outcome = await MailFixture.connector(fake).capture(front: facts)
    XCTAssertNil(outcome.snapshot)

    fake.drafts = [FakeDraft(subject: "Re: Budget 2026", recipients: ["other@example.com"])]
    outcome = await MailFixture.connector(fake).capture(front: facts)
    XCTAssertNil(outcome.snapshot)

    facts.windowTitle = "Neue Nachricht"
    fake.drafts = [FakeDraft(subject: "Re: Budget 2026", recipients: [recipient])]
    outcome = await MailFixture.connector(fake).capture(front: facts)
    XCTAssertNil(outcome.snapshot)
    XCTAssertTrue(fake.bodyIDsRead.isEmpty)
  }

  func testTwoDifferentParentsInTwoViewersAreAmbiguous() async {
    let (fake, facts) = composeFixture()
    fake.messages[31] = FakeMessage(
      appleID: 31, messageID: MailFixture.id("other"), subject: "Re: Budget 2026",
      body: "Another mail, same subject, same sender", dateSent: MailFixture.date(9))
    fake.viewers.append(FakeViewer(id: 8, windowName: "Archiv", windowIndex: 3, selected: [31]))
    let outcome = await MailFixture.connector(fake).capture(front: facts)

    XCTAssertNil(outcome.snapshot)
    XCTAssertTrue(fake.bodyIDsRead.isEmpty)
  }

  func testSelectionChangingUnderneathTheBindingEndsInFallback() async {
    let (fake, facts) = composeFixture()
    let counter = CallCounter()
    let racy = RacyViewerTransport(wrapping: fake) {
      // call 5 is the viewer capture's own state read (after meta, index, state, parent body);
      // the user clicks another mail just before
      if counter.next() == 5 { fake.viewers[0].selected = [5] }
    }
    let connector = MailConnector(
      transport: racy, permission: FakePermission(), isEnabled: { true })
    let outcome = await connector.capture(front: facts)

    guard case .fallback(let fallback) = outcome else { return XCTFail("expected fallback") }
    XCTAssertEqual(fallback.reason, .composeUnbound)
  }

  // MARK: - Pure binder

  func testBinderNormalizesAddressesAndSubjectsButNeverMatchesOnSubjectAlone() {
    let draft = MailDraftMeta(
      appleID: "1", subject: "AW: Budget 2026", visible: true, recipients: ["ANNA@Example.com"])
    func selection(_ subject: String, _ sender: String) -> MailViewerSelection {
      MailViewerSelection(
        viewerID: "1",
        message: MailMessageMetadata(
          appleID: "2", messageID: "x@y", subject: subject, sender: sender, replyTo: nil,
          dateSent: nil, mailboxName: nil))
    }
    XCTAssertEqual(
      MailComposeBinder.parentCandidates(
        draft: draft, selections: [selection("Budget 2026", "Anna <anna@example.com>")]
      ).count, 1)
    XCTAssertTrue(
      MailComposeBinder.parentCandidates(
        draft: draft, selections: [selection("Budget 2026", "Mallory <mallory@example.com>")]
      ).isEmpty, "subject alone is not enough")
    XCTAssertTrue(
      MailComposeBinder.quoteContainsParent(
        quote: ">> Hallo   Welt,\n>> wie geht's", parentBody: "hallo welt, wie geht's",
        prefixLength: 60))
    XCTAssertFalse(
      MailComposeBinder.quoteContainsParent(quote: "abc", parentBody: "", prefixLength: 60))
  }
}

final class CallCounter: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0
  func next() -> Int {
    lock.lock()
    defer { lock.unlock() }
    value += 1
    return value
  }
}

/// Runs a hook before every call, to model the user changing Mail state between two events.
struct RacyViewerTransport: MailAppleEventTransport {
  let inner: FakeMailTransport
  let hook: @Sendable () -> Void

  init(wrapping inner: FakeMailTransport, hook: @escaping @Sendable () -> Void) {
    self.inner = inner
    self.hook = hook
  }

  func run(_ handler: MailHandler, args: [String], deadline: Duration) async throws
    -> MailEventReply
  {
    hook()
    return try await inner.run(handler, args: args, deadline: deadline)
  }
}
