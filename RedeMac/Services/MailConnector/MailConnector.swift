import Foundation
import OSLog

private let mailConnectorLogger = Logger(subsystem: "app.rede.mac", category: "MailConnector")

/// Deep, read-only context from the Apple Mail thread the user has open. Additive to the generic
/// Accessibility path: every refusal returns a `fallback` and the caller keeps its field context.
///
/// Guarantees: no Apple event unless the connector is enabled and Automation is already granted
/// (capture never prompts); no launch of Mail; fixed read-only handlers only; one call in flight;
/// an absolute time budget across all calls; and no file or store is ever written from here.
actor MailConnector {
  private let transport: any MailAppleEventTransport
  private let permission: any MailAutomationPermissionChecking
  private let isEnabled: @Sendable () -> Bool
  private let storedMessages: MailStoredMessageReader
  private let limits: MailConnectorLimits
  private let clock: MailConnectorClock
  private let now: @Sendable () -> Date
  private let permit = MailInFlightPermit()
  private var deniedUntil: Duration?
  private var lastState: MailAutomationState = .unknown

  init(
    transport: any MailAppleEventTransport,
    permission: any MailAutomationPermissionChecking = SystemMailAutomationPermission(),
    isEnabled: @escaping @Sendable () -> Bool,
    storedMessages: @escaping MailStoredMessageReader = { _ in [] },
    limits: MailConnectorLimits = MailConnectorLimits(),
    clock: MailConnectorClock = .system,
    now: @escaping @Sendable () -> Date = { Date() }
  ) {
    self.transport = transport
    self.permission = permission
    self.isEnabled = isEnabled
    self.storedMessages = storedMessages
    self.limits = limits
    self.clock = clock
    self.now = now
  }

  // MARK: - Permission (explicit only)

  /// Non-prompting status for the "Prüfen" button. Also lifts a denial back-off.
  func checkAutomation() async -> MailAutomationState {
    deniedUntil = nil
    return await refreshState(askUser: false)
  }

  /// The only call that may raise the system prompt. Call it when the user switches the
  /// connector on, never from capture.
  func requestAutomationPermission() async -> MailAutomationState {
    deniedUntil = nil
    return await refreshState(askUser: true)
  }

  private func refreshState(askUser: Bool) async -> MailAutomationState {
    if !askUser && !isEnabled() { return record(.notEnabled) }
    if permit.isHeld { return record(.unresponsive) }
    return record(await permission.state(askUser: askUser))
  }

  @discardableResult
  private func record(_ state: MailAutomationState) -> MailAutomationState {
    lastState = state
    return state
  }

  // MARK: - Capture

  func capture(front: MailWindowFacts, deadline: Duration = .seconds(3)) async
    -> MailCaptureOutcome
  {
    let budget = MailCallBudget(clock: clock, total: deadline, limits: limits)
    let outcome = settled(await runCapture(front: front, budget: budget), budget: budget)
    switch outcome {
    case .fallback(let fallback):
      // A refusal served from the back-off itself must not extend it.
      let backingOff = deniedUntil.map { clock.now() < $0 } ?? false
      if fallback.automation == .denied && !backingOff {
        deniedUntil = clock.now() + limits.deniedBackoff
      }
      lastState = fallback.automation
      let reason = fallback.reason.rawValue
      mailConnectorLogger.notice(
        "fallback \(reason, privacy: .public) after \(fallback.elapsedMs, privacy: .public) ms")
    case .captured(let snapshot):
      let completeness = snapshot.coverage.completeness.rawValue
      let fetched = snapshot.coverage.fetched
      mailConnectorLogger.notice(
        "captured \(fetched, privacy: .public) messages, \(completeness, privacy: .public)")
    }
    return outcome
  }

  /// Last gate before a snapshot leaves the connector: a capture that finished after the toggle
  /// was switched off, or after the caller cancelled, is discarded, never handed on to a store.
  private func settled(_ outcome: MailCaptureOutcome, budget: MailCallBudget) -> MailCaptureOutcome
  {
    guard case .captured = outcome else { return outcome }
    let refusal: (MailCaptureFallbackReason, MailAutomationState)
    if !isEnabled() {
      refusal = (.disabled, .notEnabled)
    } else if Task.isCancelled {
      refusal = (.cancelled, lastState)
    } else {
      return outcome
    }
    return .fallback(
      MailCaptureFallback(reason: refusal.0, automation: refusal.1, elapsedMs: budget.elapsedMs))
  }

  private func runCapture(front: MailWindowFacts, budget: MailCallBudget) async
    -> MailCaptureOutcome
  {
    func fallback(_ reason: MailCaptureFallbackReason, _ state: MailAutomationState)
      -> MailCaptureOutcome
    {
      .fallback(
        MailCaptureFallback(reason: reason, automation: state, elapsedMs: budget.elapsedMs))
    }
    guard isEnabled() else { return fallback(.disabled, .notEnabled) }
    if let until = deniedUntil, clock.now() < until { return fallback(.notAuthorized, .denied) }
    if Task.isCancelled { return fallback(.cancelled, lastState) }
    if permit.isHeld { return fallback(.unresponsive, .unresponsive) }

    switch await grantedState(budget: budget) {
    case .failure(let failure): return fallback(failure.reason, failure.state)
    case .success: break
    }

    let caller = MailCaller(
      transport: transport, permit: permit, budget: budget, isEnabled: isEnabled)
    let viewerCapture = MailViewerCapture(
      caller: caller, limits: limits, storedMessages: storedMessages, now: now)
    switch front.kind {
    case .viewer:
      return await captureViewer(front: front, caller: caller, capture: viewerCapture)
    case .compose:
      return await MailComposeCapture(caller: caller, limits: limits, viewerCapture: viewerCapture)
        .run(facts: front)
    case .other:
      return fallback(.frontWindowNotBound, .granted)
    }
  }

  private struct Refusal: Error {
    let reason: MailCaptureFallbackReason
    let state: MailAutomationState
  }

  /// Non-prompting permission read, bounded by the capture budget.
  private func grantedState(budget: MailCallBudget) async -> Result<Void, Refusal> {
    guard let wait = budget.nextCallDeadline() else {
      return .failure(Refusal(reason: .deadline, state: lastState))
    }
    let checker = permission
    switch await MailBoundedWait.race(
      deadline: wait, operation: { await checker.state(askUser: false) })
    {
    case .cancelled: return .failure(Refusal(reason: .cancelled, state: lastState))
    case .timedOut, .failed: return .failure(Refusal(reason: .deadline, state: lastState))
    case .value(let state):
      lastState = state
      switch state {
      case .granted:
        // The permission read is awaited; the toggle may have been switched off meanwhile.
        return isEnabled() ? .success(()) : .failure(Refusal(reason: .disabled, state: .notEnabled))
      case .mailNotRunning: return .failure(Refusal(reason: .mailNotRunning, state: state))
      default: return .failure(Refusal(reason: .notAuthorized, state: state))
      }
    }
  }

  /// Binds the front Mail window to exactly one message viewer: the viewer whose window is the
  /// frontmost (index 1) and carries the title Accessibility reports. Anything else is a
  /// fallback; no message data is requested before the binding holds.
  private func captureViewer(
    front: MailWindowFacts, caller: MailCaller, capture: MailViewerCapture
  ) async -> MailCaptureOutcome {
    func fallback(_ reason: MailCaptureFallbackReason, _ state: MailAutomationState = .granted)
      -> MailCaptureOutcome
    {
      .fallback(
        MailCaptureFallback(reason: reason, automation: state, elapsedMs: caller.budget.elapsedMs))
    }
    let title = MailIdentity.collapseWhitespace(front.windowTitle ?? "").lowercased()
    guard !title.isEmpty else { return fallback(.frontWindowNotBound) }
    switch await caller.call(.viewerIndex) {
    case .failure(let failure): return fallback(failure.fallbackReason, failure.automation)
    case .success(let reply):
      guard let viewers = MailEventRows.viewers(reply) else { return fallback(.malformedReply) }
      let bound = viewers.filter {
        $0.windowIndex == 1
          && MailIdentity.collapseWhitespace($0.windowName).lowercased() == title
      }
      guard bound.count == 1 else {
        return fallback(bound.isEmpty ? .frontWindowNotBound : .frontWindowAmbiguous)
      }
      return await capture.run(viewerID: bound[0].viewerID, binding: .viewerSelected)
    }
  }
}
