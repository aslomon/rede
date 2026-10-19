import XCTest

@testable import Rede

/// Gating, permission, front-window binding, deadline, cancellation and the late-operation rule.
final class MailConnectorSafetyTests: XCTestCase {

  private func fallback(_ outcome: MailCaptureOutcome) -> MailCaptureFallback? {
    if case .fallback(let value) = outcome { return value }
    return nil
  }

  // MARK: - Disabled and permission

  func testDisabledConnectorSendsNothingAndAsksNothing() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let permission = FakePermission()
    let connector = MailFixture.connector(fake, permission: permission, enabled: false)

    let outcome = await connector.capture(front: MailFixture.viewerFacts)

    XCTAssertEqual(fallback(outcome)?.reason, .disabled)
    XCTAssertEqual(fallback(outcome)?.automation, .notEnabled)
    XCTAssertTrue(fake.calls.isEmpty)
    XCTAssertTrue(permission.recorder.askUserValues.isEmpty)
    let checked = await connector.checkAutomation()
    XCTAssertEqual(checked, .notEnabled)
  }

  func testCaptureNeverPromptsAndOnlyTheExplicitRequestMayAsk() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let permission = FakePermission()
    let connector = MailFixture.connector(fake, permission: permission)

    _ = await connector.capture(front: MailFixture.viewerFacts)
    _ = await connector.checkAutomation()
    XCTAssertEqual(permission.recorder.askUserValues, [false, false])

    _ = await connector.requestAutomationPermission()
    XCTAssertEqual(permission.recorder.askUserValues, [false, false, true])
  }

  func testUndecidedOrMissingMailSendsNoAppleEvent() async {
    for (state, reason) in [
      (MailAutomationState.unknown, MailCaptureFallbackReason.notAuthorized),
      (.mailNotRunning, .mailNotRunning),
    ] {
      let fake = MailFixture.sixLinkedPlusDecoys()
      var permission = FakePermission()
      permission.answer = state
      let outcome = await MailFixture.connector(fake, permission: permission)
        .capture(front: MailFixture.viewerFacts)

      XCTAssertEqual(fallback(outcome)?.reason, reason)
      XCTAssertEqual(fallback(outcome)?.automation, state)
      XCTAssertTrue(fake.calls.isEmpty, "\(state): an event could raise the prompt or launch Mail")
    }
  }

  func testDeniedBacksOffForSixtySecondsUntilCheckedAgain() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    var permission = FakePermission()
    permission.answer = .denied
    let clock = VirtualClock()
    let connector = MailFixture.connector(fake, permission: permission, clock: clock.connectorClock)

    let first = await connector.capture(front: MailFixture.viewerFacts)
    XCTAssertEqual(fallback(first)?.automation, .denied)
    XCTAssertEqual(first.coverage.statusText, MailAutomationState.denied.statusText)
    XCTAssertEqual(permission.recorder.askUserValues.count, 1)

    clock.advance(.seconds(59))
    _ = await connector.capture(front: MailFixture.viewerFacts)
    XCTAssertEqual(permission.recorder.askUserValues.count, 1, "no retry inside the back-off")

    clock.advance(.seconds(2))
    _ = await connector.capture(front: MailFixture.viewerFacts)
    XCTAssertEqual(permission.recorder.askUserValues.count, 2)

    _ = await connector.capture(front: MailFixture.viewerFacts)
    _ = await connector.checkAutomation()  // "Prüfen" lifts the back-off at once
    XCTAssertEqual(permission.recorder.askUserValues.count, 3)
    XCTAssertTrue(fake.calls.isEmpty)
  }

  func testRevokedGrantDuringCaptureBecomesDeniedWithBackOff() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.failures[.viewerIndex] = .automationDenied
    let permission = FakePermission()
    let connector = MailFixture.connector(fake, permission: permission)

    let outcome = await connector.capture(front: MailFixture.viewerFacts)
    XCTAssertEqual(fallback(outcome)?.reason, .notAuthorized)
    XCTAssertEqual(fallback(outcome)?.automation, .denied)

    fake.failures = [:]
    let again = await connector.capture(front: MailFixture.viewerFacts)
    XCTAssertEqual(fallback(again)?.automation, .denied)
    XCTAssertEqual(fake.calls.count, 1, "no second event inside the back-off")
  }

  // MARK: - Front window binding

  func testAmbiguousFrontWindowReadsNoMessageData() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers.append(
      FakeViewer(id: 8, windowName: "Posteingang", windowIndex: 1, selected: [11]))
    let outcome = await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts)

    XCTAssertEqual(fallback(outcome)?.reason, .frontWindowAmbiguous)
    XCTAssertEqual(fake.handlersCalled, [.viewerIndex])
  }

  func testFrontWindowThatIsNotTheViewerOrHasAnotherTitleIsNotBound() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.viewers[0].windowIndex = 2  // another window (e.g. a compose) is in front
    var outcome = await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts)
    XCTAssertEqual(fallback(outcome)?.reason, .frontWindowNotBound)

    fake.viewers[0].windowIndex = 1
    outcome = await MailFixture.connector(fake).capture(
      front: MailWindowFacts(kind: .viewer, windowTitle: "Entwürfe"))
    XCTAssertEqual(fallback(outcome)?.reason, .frontWindowNotBound)

    outcome = await MailFixture.connector(fake).capture(
      front: MailWindowFacts(kind: .viewer, windowTitle: nil))
    XCTAssertEqual(fallback(outcome)?.reason, .frontWindowNotBound)
    XCTAssertEqual(Set(fake.handlersCalled), [.viewerIndex])
  }

  func testOtherFrontWindowKindsNeverReachMail() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let outcome = await MailFixture.connector(fake)
      .capture(front: MailWindowFacts(kind: .other, windowTitle: "Einstellungen"))
    XCTAssertEqual(fallback(outcome)?.reason, .frontWindowNotBound)
    XCTAssertTrue(fake.calls.isEmpty)
  }

  func testMalformedReplyIsAFallbackNotAGuess() async {
    let broken = FakeMailTransport()
    broken.viewers = [FakeViewer(id: 5, windowName: "Posteingang", windowIndex: 1)]
    broken.failures[.viewerState] = .malformedReply
    let outcome = await MailFixture.connector(broken).capture(front: MailFixture.viewerFacts)

    XCTAssertEqual(fallback(outcome)?.reason, .malformedReply)
    XCTAssertNil(MailEventRows.viewerState(.text("not a list")))
    XCTAssertNil(MailEventRows.viewerState(.list([.integer(1)])))
    XCTAssertNil(MailEventRows.drafts(.text("nope")))
  }

  // MARK: - Deadline, cancellation, late operations

  func testStuckCallEndsAtTheDeadlineAndBlocksNewCallsUntilItReturns() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let started = MailTestLatch()
    let release = MailTestLatch()
    fake.hang = (.viewerState, started, release)
    let connector = MailFixture.connector(fake)

    let began = ContinuousClock.now
    let outcome = await connector.capture(
      front: MailFixture.viewerFacts, deadline: .milliseconds(300))
    let waited = began.duration(to: .now)

    XCTAssertEqual(fallback(outcome)?.reason, .deadline)
    XCTAssertLessThan(waited, .seconds(1))
    let callsWhileStuck = fake.calls.count

    let blocked = await connector.capture(front: MailFixture.viewerFacts)
    XCTAssertEqual(fallback(blocked)?.reason, .unresponsive)
    XCTAssertEqual(fallback(blocked)?.automation, .unresponsive)
    XCTAssertEqual(fake.calls.count, callsWhileStuck, "nothing new is sent while one call is stuck")

    release.open()
    fake.hang = nil
    try await waitUntil { await connector.checkAutomation() == .granted }
    let recovered = await connector.capture(front: MailFixture.viewerFacts)
    XCTAssertNotNil(recovered.snapshot)
  }

  func testCancellationReturnsWithin100msAndTheLateResultIsDropped() async throws {
    let fake = MailFixture.sixLinkedPlusDecoys()
    let started = MailTestLatch()
    let release = MailTestLatch()
    fake.hang = (.bodiesBatch, started, release)
    let lookups = LookupCounter()
    let connector = MailFixture.connector(
      fake,
      stored: { ids in
        lookups.add(ids.count)
        return []
      })

    let task = Task { await connector.capture(front: MailFixture.viewerFacts) }
    await started.wait()
    let cancelledAt = ContinuousClock.now
    task.cancel()
    let outcome = await task.value
    let took = cancelledAt.duration(to: .now)

    XCTAssertLessThan(took, .milliseconds(100))
    XCTAssertEqual(fallback(outcome)?.reason, .cancelled)
    let callsAtCancel = fake.calls.count

    release.open()  // the stuck call now "returns" with real data
    fake.hang = nil
    try await waitUntil { await connector.checkAutomation() == .granted }
    XCTAssertEqual(fake.calls.count, callsAtCancel, "a late reply triggers no further reads")
    XCTAssertEqual(lookups.total, 0, "and nothing is stored or looked up on its behalf")
    XCTAssertNil(outcome.snapshot)
  }

  func testTransportFailureIsAFallbackWithoutLeakingContent() async {
    let fake = MailFixture.sixLinkedPlusDecoys()
    fake.failures[.viewerIndex] = .scriptFailed(code: -50)
    let outcome = await MailFixture.connector(fake).capture(front: MailFixture.viewerFacts)

    XCTAssertEqual(fallback(outcome)?.reason, .transportFailure)
    XCTAssertEqual(outcome.coverage.statusText, "nur Auswahl/Feld")
    XCTAssertFalse(String(describing: outcome).contains("Budget"))
  }

  private func waitUntil(
    timeout: Duration = .seconds(2), _ condition: @escaping () async -> Bool
  ) async throws {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while ContinuousClock.now < deadline {
      if await condition() { return }
      try await Task.sleep(for: .milliseconds(10))
    }
    XCTFail("condition not reached in time")
  }
}

final class LookupCounter: @unchecked Sendable {
  private let lock = NSLock()
  private var count = 0
  var total: Int {
    lock.lock()
    defer { lock.unlock() }
    return count
  }
  func add(_ amount: Int) {
    lock.lock()
    count += amount
    lock.unlock()
  }
}
