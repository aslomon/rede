import Foundation

/// Cancellation is terminal for the pipeline. User cancellation invalidates the run before the
/// workflow handles a result. An interrupted provider can also cancel an otherwise current run.
enum WorkflowCancellation {
  static func isTerminal(_ error: Error) -> Bool {
    Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled
  }

  static func failureMessage(for error: Error) -> String {
    if isTerminal(error) {
      return "Die Verarbeitung wurde unterbrochen. Du kannst erneut aufnehmen."
    }
    return error.localizedDescription
  }
}

/// Identity of the current run. Every async result is checked against it before it may touch
/// state, so a result that finishes after Esc/reset is dropped instead of pasted or archived.
@MainActor
final class WorkflowRunTracker {
  private(set) var current: UUID?

  /// Starts a new run; any earlier run becomes stale.
  func begin() -> UUID {
    let id = UUID()
    current = id
    return id
  }

  /// Marks every in-flight run stale (user cancel, reset, new start).
  func invalidate() { current = nil }

  func isCurrent(_ id: UUID) -> Bool { current == id }
}
