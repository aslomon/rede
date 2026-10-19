import Foundation

/// Single in-flight permit. A call that outlives its waiter keeps the permit until it really
/// returns, so a stuck Mail call blocks new calls instead of piling threads up behind it.
final class MailInFlightPermit: @unchecked Sendable {
  private let lock = NSLock()
  private var held = false

  var isHeld: Bool {
    lock.lock()
    defer { lock.unlock() }
    return held
  }

  func acquire() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    if held { return false }
    held = true
    return true
  }

  func release() {
    lock.lock()
    held = false
    lock.unlock()
  }
}

enum MailBoundedOutcome<Value: Sendable>: Sendable {
  case value(Value)
  case failed(any Error)
  case timedOut
  case cancelled
}

/// First-writer-wins slot; whoever settles first decides, later writers are dropped.
private final class MailOneShot<Value: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var value: Value?
  private var continuation: CheckedContinuation<Value, Never>?

  func settle(_ newValue: Value) {
    lock.lock()
    guard value == nil else {
      lock.unlock()
      return
    }
    value = newValue
    let waiting = continuation
    continuation = nil
    lock.unlock()
    waiting?.resume(returning: newValue)
  }

  func wait() async -> Value {
    await withCheckedContinuation { waiter in
      lock.lock()
      if let value {
        lock.unlock()
        waiter.resume(returning: value)
      } else {
        continuation = waiter
        lock.unlock()
      }
    }
  }
}

enum MailBoundedWait {
  /// Waits for `operation`, the deadline or cancellation, whichever comes first. The operation is
  /// cancelled cooperatively afterwards, but a result that arrives late is dropped: nothing in
  /// here can deliver it to the caller.
  static func race<Value: Sendable>(
    deadline: Duration,
    operation: @escaping @Sendable () async throws -> Value
  ) async -> MailBoundedOutcome<Value> {
    let slot = MailOneShot<MailBoundedOutcome<Value>>()
    let work = Task {
      do {
        slot.settle(.value(try await operation()))
      } catch {
        slot.settle(.failed(error))
      }
    }
    let timer = Task {
      do {
        try await Task.sleep(for: deadline)
      } catch {
        return
      }
      slot.settle(.timedOut)
    }
    let outcome = await withTaskCancellationHandler {
      await slot.wait()
    } onCancel: {
      slot.settle(.cancelled)
    }
    work.cancel()
    timer.cancel()
    return outcome
  }
}
