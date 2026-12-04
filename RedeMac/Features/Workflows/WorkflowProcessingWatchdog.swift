import Foundation

/// Recovers the workflow even when an underlying engine ignores task cancellation.
@MainActor
final class WorkflowProcessingWatchdog {
  static let timeoutMessage = "Die Verarbeitung hat zu lange gedauert. Du kannst erneut aufnehmen."

  private let timeout: Duration
  private var timer: Task<Void, Never>?

  // The online transcription transfer alone permits up to ten minutes for long recordings.
  init(timeout: Duration = .seconds(20 * 60)) {
    self.timeout = timeout
  }

  func start(onExpiry: @escaping @MainActor () -> Void) {
    guard timer == nil else { return }
    timer = Task { [weak self, timeout] in
      do { try await Task.sleep(for: timeout) } catch { return }
      guard !Task.isCancelled, let self else { return }
      timer = nil
      onExpiry()
    }
  }

  func cancel() {
    timer?.cancel()
    timer = nil
  }
}
