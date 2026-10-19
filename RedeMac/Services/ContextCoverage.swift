import Foundation

/// Coverage describes accessible text only. Even exhausted AX traversal cannot prove a full email
/// thread: collapsed, unloaded or application-hidden messages may remain unavailable.
struct ContextCoverage: Sendable, Equatable {
  enum Source: String, Sendable { case unknown, focusedFieldOnly, windowAX, scopedDocument, selectionOnly, appleMail }
  enum Status: String, Sendable { case complete, truncated, partial, empty }
  var source: Source = .unknown
  var visitedNodes = 0
  var unavailableNodes = 0
  var excludedInterfaceNodes = 0
  var unscopedNodes = 0
  var hitNodeCap = false
  var hitDepthCap = false
  var hitDeadline = false
  var secureSkipped = 0
  var charsRead = 0
  var charsKept = 0
  var omittedChars = 0
  var segmentCount = 0
  var traversalFinished = false
  var ambiguousRegions = false
  var accessibilityDenied = false

  static let unknown = ContextCoverage()

  var status: Status {
    if charsKept == 0 { return .empty }
    if omittedChars > 0 { return .truncated }
    let partial = source != .windowAX || !traversalFinished || hitNodeCap || hitDepthCap || hitDeadline
      || secureSkipped > 0 || unavailableNodes > 0 || excludedInterfaceNodes > 0 || unscopedNodes > 0
    if partial {
      return .partial
    }
    return .complete
  }
}

struct AccessibleContextSegment: Sendable, Equatable {
  enum Kind: Sendable { case content, userInterface }
  let text: String
  var kind: Kind = .content
  var documentOrder: Int = 0
  var provenance: ContextProvenance = .liveAX
}

typealias AutomaticContextLoader = @Sendable () async -> AutomaticRewriteContext?

extension AutomaticRewriteContext {
  /// At most 250 ms added wait; capture normally completed while the user was speaking.
  func resolved() async -> AutomaticRewriteContext {
    let started = ContinuousClock.now
    var result = await prefetch?.value(timeout: .milliseconds(250)) ?? self
    result.storedMailLookup = storedMailLookup
    if let mailPrefetch {
      let remaining = max(Duration.zero, .milliseconds(250) - started.duration(to: .now))
      if let captured = await mailPrefetch.value(timeout: remaining), captured.mailCoverage != nil {
        result = captured
      }
    }
    result.prefetch = nil
    result.mailPrefetch = nil
    return result
  }

  func cancelPendingCapture() {
    prefetch?.cancel()
    mailPrefetch?.cancel()
  }
}
