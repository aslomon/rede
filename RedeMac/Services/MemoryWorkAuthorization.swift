import Foundation

/// A one-way authorization shared with work that may outlive an actor hop or a setting change.
final class MemoryWorkAuthorization: @unchecked Sendable {
  private let lock = NSLock()
  private var valid = true
  private var pending: [UUID: @Sendable () -> Void] = [:]

  var isValid: Bool { lock.withLock { valid } }

  func revoke() {
    let cancellations = lock.withLock {
      valid = false
      let cancellations = Array(pending.values)
      pending.removeAll()
      return cancellations
    }
    for cancel in cancellations { cancel() }
  }

  /// Cancels pending operations on revocation and also discards uncooperative results.
  func perform<Value: Sendable>(
    _ operation: @escaping @Sendable () async -> Value
  ) async -> Value? {
    guard !Task.isCancelled, isValid else { return nil }
    let id = UUID()
    let task = Task<Value?, Never> {
      guard !Task.isCancelled, self.isValid else { return nil }
      return await operation()
    }
    let accepted = lock.withLock {
      guard valid else { return false }
      pending[id] = { task.cancel() }
      return true
    }
    guard accepted else {
      task.cancel()
      return nil
    }
    defer { lock.withLock { _ = pending.removeValue(forKey: id) } }
    let result = await withTaskCancellationHandler {
      await task.value
    } onCancel: {
      task.cancel()
    }
    return Task.isCancelled || !isValid ? nil : result
  }
}
