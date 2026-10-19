import Foundation

/// One cold start shared by same-model callers; cancelling a waiter never cancels its peers.
actor LocalRuntimeSingleFlight<Value: Sendable> {
  private struct Pending {
    let key: String
    let generation: UUID
    var task: Task<Void, Never>?
    var waiters: [UUID: CheckedContinuation<Value, Error>]
  }

  private var pending: Pending?
  var waiterCount: Int { pending?.waiters.count ?? 0 }

  func value(for key: String, operation: @escaping @Sendable () async throws -> Value) async throws
    -> Value {
    try Task.checkCancellation()
    let waiter = UUID()
    return try await withTaskCancellationHandler {
      let value: Value = try await withCheckedThrowingContinuation { continuation in
        if Task.isCancelled { continuation.resume(throwing: CancellationError()); return }
        add(waiter: waiter, continuation: continuation, key: key, operation: operation)
      }
      try Task.checkCancellation()
      return value
    } onCancel: {
      Task { await self.cancel(waiter: waiter) }
    }
  }

  func cancel() {
    guard let old = pending else { return }
    pending = nil
    old.task?.cancel()
    for waiter in old.waiters.values { waiter.resume(throwing: CancellationError()) }
  }

  private func add(
    waiter: UUID, continuation: CheckedContinuation<Value, Error>, key: String,
    operation: @escaping @Sendable () async throws -> Value
  ) {
    if let pending, pending.key != key { cancel() }
    if pending == nil {
      let generation = UUID()
      pending = Pending(key: key, generation: generation, task: nil, waiters: [:])
      pending?.task = Task {
        do {
          self.complete(.success(try await operation()), generation: generation)
        } catch {
          self.complete(.failure(error), generation: generation)
        }
      }
    }
    pending?.waiters[waiter] = continuation
  }

  private func cancel(waiter: UUID) {
    guard let continuation = pending?.waiters.removeValue(forKey: waiter) else { return }
    continuation.resume(throwing: CancellationError())
    if pending?.waiters.isEmpty == true { cancel() }
  }

  private func complete(_ result: Result<Value, Error>, generation: UUID) {
    guard let current = pending, current.generation == generation else { return }
    pending = nil
    for waiter in current.waiters.values { waiter.resume(with: result) }
  }
}
