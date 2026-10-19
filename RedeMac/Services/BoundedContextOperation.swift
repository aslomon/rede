import Foundation

/// Run-scoped work with an independently resumable waiter. Unlike a task-group race, timeout and
/// cancel never join a worker that ignores cancellation. Late results cannot revive a cancelled run.
final class BoundedContextOperation<Value: Sendable>: @unchecked Sendable {
  private struct Completion {
    var waiter: CheckedContinuation<Value?, Never>?
    var worker: Task<Void, Never>?
    var timer: Task<Void, Never>?
  }
  private let lock = NSLock()
  private var finished = false
  private var result: Value?
  private var waiter: CheckedContinuation<Value?, Never>?
  private var worker: Task<Void, Never>?
  private var timer: Task<Void, Never>?

  init(timeout: Duration? = nil, operation: @escaping @Sendable () async -> Value) {
    let task = Task.detached(priority: .userInitiated) { [weak self] in
      let value = await operation()
      self?.complete(value)
    }
    let cancelled = lock.withLock {
      if finished { return true }
      worker = task
      return false
    }
    if cancelled { task.cancel() }
    if let timeout { armTimer(timeout) }
  }

  func value(timeout: Duration) async -> Value? {
    if Task.isCancelled {
      cancel()
      return nil
    }
    return await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        let installed = lock.withLock {
          if finished { return false }
          guard waiter == nil else { return false }
          waiter = continuation
          return true
        }
        guard installed else {
          continuation.resume(returning: lock.withLock { result })
          return
        }
        armTimer(timeout)
      }
    } onCancel: {
      self.cancel()
    }
  }

  func cancel() { finish(nil, cancelled: true) }

  private func complete(_ value: Value) { finish(value) }

  private func armTimer(_ timeout: Duration) {
    let task = Task.detached { [weak self] in
      do { try await Task.sleep(for: timeout) } catch { return }
      self?.cancel()
    }
    let discard = lock.withLock {
      if finished || timer != nil { return true }
      timer = task
      return false
    }
    if discard { task.cancel() }
  }

  private func finish(_ value: Value?, cancelled: Bool = false) {
    let state = lock.withLock { () -> Completion in
      guard !finished || cancelled else { return Completion() }
      finished = true
      result = value
      defer {
        waiter = nil
        worker = nil
        timer = nil
      }
      return Completion(waiter: waiter, worker: worker, timer: timer)
    }
    state.worker?.cancel()
    state.timer?.cancel()
    state.waiter?.resume(returning: value)
  }
}
