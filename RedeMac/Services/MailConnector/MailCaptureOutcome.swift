import Foundation

/// What the caller knows about the front Mail window from Accessibility. The connector does no
/// Accessibility reads itself; these facts are transient and never stored.
struct MailWindowFacts: Sendable, Equatable {
  enum Kind: String, Sendable, Equatable {
    case viewer, compose, other
  }

  var kind: Kind
  var windowTitle: String?
  /// Compose only: To and Cc addresses visible in the draft window.
  var composeRecipients: [String] = []
  /// Compose only: the quoted original in the draft body, when present.
  var composeQuote: String?
}

enum MailCaptureFallbackReason: String, Sendable, Equatable {
  case disabled
  case notAuthorized
  case mailNotRunning
  case unresponsive
  case frontWindowNotBound
  case frontWindowAmbiguous
  case noSelection
  case selectionTooLarge
  case composeUnbound
  case deadline
  case cancelled
  case transportFailure
  case malformedReply
  case bodyUnavailable
}

/// Capture ended without a thread; the caller falls back to Accessibility field context and
/// shows `coverage.statusText`.
struct MailCaptureFallback: Sendable, Equatable {
  let reason: MailCaptureFallbackReason
  let automation: MailAutomationState
  let elapsedMs: Int

  var coverage: MailThreadCoverage {
    .unavailable(automation: automation, elapsedMs: elapsedMs)
  }
}

enum MailCaptureOutcome: Sendable, Equatable {
  case captured(MailThreadSnapshot)
  case fallback(MailCaptureFallback)

  var snapshot: MailThreadSnapshot? {
    if case .captured(let snapshot) = self { return snapshot }
    return nil
  }

  var coverage: MailThreadCoverage {
    switch self {
    case .captured(let snapshot): return snapshot.coverage
    case .fallback(let fallback): return fallback.coverage
    }
  }
}
