import XCTest

@testable import Rede

/// The connector is re-checked at every step: switched off (or cancelled) while the permission is
/// read, while a handler is in flight, or while the store is consulted, it sends nothing further
/// and no snapshot survives.
final class MailConnectorEnablementTests: XCTestCase {

  private func fallback(_ outcome: MailCaptureOutcome) -> MailCaptureFallback? {
    if case .fallback(let value) = outcome { return value }
    return nil
  }

  /// m2 is neither visible nor selected, so m3…m6 cite it and the store is asked after the last
  /// Mail call.
  private func mailboxMissingM2() -> FakeMailTransport {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers[0].visible.removeAll { $0 == 2 }
    return fake
  }

  func testSwitchedOffWhilePermissionIsReadSendsNoEvent() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let flag = MailEnabledFlag()
    var permission = FakePermission()
    permission.onState = { flag.set(false) }
    let connector = MailFixture.connector(
      fake, permission: permission, isEnabled: { flag.value })

    let outcome = await connector.capture(front: MailFixture.viewerFacts)

    XCTAssertEqual(fallback(outcome)?.reason, .disabled)
    XCTAssertEqual(fallback(outcome)?.automation, .notEnabled)
    XCTAssertNil(outcome.snapshot)
    XCTAssertTrue(fake.calls.isEmpty, "no handler after the switch-off")
    let state = await connector.checkAutomation()
    XCTAssertEqual(state, .notEnabled)
  }

  func testSwitchedOffWhileHeadersAreInFlightSendsNoFurtherHandler() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let flag = MailEnabledFlag()
    let transport = ObservedMailTransport(wrapping: fake) { handler in
      if handler == .headersBatch { flag.set(false) }  // the call itself can not be recalled
    }
    let connector = MailConnector(
      transport: transport, permission: FakePermission(), isEnabled: { flag.value })

    let outcome = await connector.capture(front: MailFixture.viewerFacts)

    XCTAssertEqual(fallback(outcome)?.reason, .disabled)
    XCTAssertEqual(fallback(outcome)?.automation, .notEnabled)
    XCTAssertNil(outcome.snapshot)
    XCTAssertEqual(fake.handlersCalled, [.viewerIndex, .viewerState, .headersBatch])
    XCTAssertTrue(fake.bodyIDsRead.isEmpty)
  }

  func testSwitchedOffWhileTheStoreIsConsultedDiscardsTheFinishedCapture() async {
    let fake = mailboxMissingM2()
    let flag = MailEnabledFlag()
    let lookups = LookupCounter()
    let connector = MailFixture.connector(
      fake, isEnabled: { flag.value },
      stored: { ids in
        lookups.add(ids.count)
        flag.set(false)
        return []
      })

    let outcome = await connector.capture(front: MailFixture.viewerFacts)

    XCTAssertEqual(lookups.total, 1, "the store was reached: every Mail call had finished")
    XCTAssertEqual(fallback(outcome)?.reason, .disabled)
    XCTAssertNil(outcome.snapshot, "a thread read before the switch-off must not be persisted")
  }

  func testCancelledWhileTheStoreIsConsultedFallsBackInsteadOfReturningASnapshot() async {
    let fake = mailboxMissingM2()
    let started = MailTestLatch()
    let release = MailTestLatch()
    let connector = MailFixture.connector(
      fake,
      stored: { _ in
        started.open()
        await release.wait()  // ignores cancellation, like a store call stuck on disk
        return []
      })

    let task = Task { await connector.capture(front: MailFixture.viewerFacts) }
    await started.wait()
    let cancelledAt = ContinuousClock.now
    task.cancel()
    let outcome = await task.value
    let took = cancelledAt.duration(to: .now)
    release.open()

    XCTAssertLessThan(took, .seconds(1), "cancellation does not wait for the store")
    XCTAssertEqual(fallback(outcome)?.reason, .cancelled)
    XCTAssertNil(outcome.snapshot)
  }

  func testRunningCaptureStillSucceedsWhileTheConnectorStaysOn() async throws {
    let fake = mailboxMissingM2()
    let flag = MailEnabledFlag()
    let connector = MailFixture.connector(fake, isEnabled: { flag.value })

    let snapshot = try await unwrapAsync {
      await connector.capture(front: MailFixture.viewerFacts).snapshot
    }

    XCTAssertEqual(snapshot.coverage.completeness, .missingReferences)
    XCTAssertTrue(flag.value)
  }
}
