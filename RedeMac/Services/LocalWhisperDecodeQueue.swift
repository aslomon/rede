import Foundation

/// WhisperKit shares decoder caches and progress within an instance.
actor LocalWhisperDecodeQueue {
  private struct Waiter {
    let id: UUID
    let continuation: CheckedContinuation<Void, Error>
  }

  private var running = false
  private var waiters: [Waiter] = []

  var pendingCount: Int { waiters.count }

  func decode(
    _ operation: @Sendable () async throws -> String
  ) async throws -> String {
    try await enter()
    defer { leave() }
    try Task.checkCancellation()
    return try await operation()
  }

  private func enter() async throws {
    try Task.checkCancellation()
    if !running {
      running = true
      return
    }
    let id = UUID()
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        waiters.append(Waiter(id: id, continuation: continuation))
      }
    } onCancel: {
      Task { await self.cancel(id) }
    }
  }

  private func cancel(_ id: UUID) {
    guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
    waiters.remove(at: index).continuation.resume(throwing: CancellationError())
  }

  private func leave() {
    guard !waiters.isEmpty else {
      running = false
      return
    }
    waiters.removeFirst().continuation.resume()
  }
}
