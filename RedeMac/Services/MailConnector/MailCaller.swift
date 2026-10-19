import Foundation

enum MailCallFailure: Error, Equatable, Sendable {
  case budgetExhausted
  case timedOut
  case cancelled
  /// The user switched the connector off while the capture ran; nothing further may be sent.
  case disabled
  case busy
  case denied
  case consentRequired
  case mailNotRunning
  case transport(MailTransportError)

  /// Failures after which no further call in this capture can succeed or is allowed.
  var endsCapture: Bool {
    switch self {
    case .cancelled, .disabled, .busy, .denied, .consentRequired, .mailNotRunning: return true
    case .budgetExhausted, .timedOut, .transport: return false
    }
  }

  var fallbackReason: MailCaptureFallbackReason {
    switch self {
    case .cancelled: return .cancelled
    case .disabled: return .disabled
    case .busy: return .unresponsive
    case .denied, .consentRequired: return .notAuthorized
    case .mailNotRunning: return .mailNotRunning
    case .budgetExhausted, .timedOut: return .deadline
    case .transport(.malformedReply): return .malformedReply
    case .transport: return .transportFailure
    }
  }

  var automation: MailAutomationState {
    switch self {
    case .denied: return .denied
    case .consentRequired: return .unknown
    case .mailNotRunning: return .mailNotRunning
    case .disabled: return .notEnabled
    case .busy: return .unresponsive
    default: return .granted
    }
  }
}

/// One capture's door to the transport: budget-aware, single-flight, and independent of how well
/// the transport honours its own deadline. Every new call re-reads the enablement flag, so a
/// switch-off (or a cancel) stops the capture at the next handler; an Apple event that is already
/// in flight can not be recalled.
struct MailCaller: Sendable {
  let transport: any MailAppleEventTransport
  let permit: MailInFlightPermit
  let budget: MailCallBudget
  var isEnabled: @Sendable () -> Bool = { true }

  func call(_ handler: MailHandler, _ args: [String] = []) async -> Result<
    MailEventReply, MailCallFailure
  > {
    if Task.isCancelled { return .failure(.cancelled) }
    guard isEnabled() else { return .failure(.disabled) }
    guard let deadline = budget.nextCallDeadline() else { return .failure(.budgetExhausted) }
    guard permit.acquire() else { return .failure(.busy) }
    let transport = self.transport
    let permit = self.permit
    let outcome = await MailBoundedWait.race(deadline: deadline) {
      // The permit is returned only when the transport call truly ends, even if nobody waits.
      defer { permit.release() }
      return try await transport.run(handler, args: args, deadline: deadline)
    }
    switch outcome {
    case .value(let reply): return .success(reply)
    case .timedOut: return .failure(.timedOut)
    case .cancelled: return .failure(.cancelled)
    case .failed(let error):
      if error is CancellationError { return .failure(.cancelled) }
      switch error as? MailTransportError {
      case .automationDenied: return .failure(.denied)
      case .consentRequired: return .failure(.consentRequired)
      case .mailNotRunning: return .failure(.mailNotRunning)
      case .busy: return .failure(.busy)
      case .timedOut: return .failure(.timedOut)
      case .some(let known): return .failure(.transport(known))
      case .none: return .failure(.transport(.scriptFailed(code: -1)))
      }
    }
  }
}
