import XCTest

@testable import Rede

private actor SuspendedContextWork {
  var continuation: CheckedContinuation<String, Never>?
  var early: String?
  func run() async -> String {
    if let early { return early }
    return await withCheckedContinuation { continuation = $0 }
  }
  func finish() {
    if let continuation {
      self.continuation = nil
      continuation.resume(returning: "late")
    } else {
      early = "late"
    }
  }
}

final class BoundedContextOperationTests: XCTestCase {
  func testDeadlineReturnsWithoutWaitingForCancellationIgnoringWorker() async {
    let worker = SuspendedContextWork()
    let operation = BoundedContextOperation { await worker.run() }
    let started = ContinuousClock.now
    let result = await operation.value(timeout: .milliseconds(20))
    XCTAssertNil(result)
    XCTAssertLessThan(started.duration(to: .now), .milliseconds(250))
    await worker.finish()
  }

  func testCancellationIsTerminalAndLateCompletionCannotReviveResult() async {
    let worker = SuspendedContextWork()
    let operation = BoundedContextOperation { await worker.run() }
    let caller = Task { await operation.value(timeout: .seconds(10)) }
    caller.cancel()
    let result = await caller.value
    XCTAssertNil(result)
    await worker.finish()
    let late = await operation.value(timeout: .milliseconds(10))
    XCTAssertNil(late)
  }

  func testExplicitCancellationDiscardsAlreadyCompletedRunScopedContext() async {
    let operation = BoundedContextOperation { "ready" }
    _ = await operation.value(timeout: .seconds(1))
    operation.cancel()
    let afterCancel = await operation.value(timeout: .seconds(1))
    XCTAssertNil(afterCancel)
  }

  func testSuccessfulOperationKeepsOneRunScopedResult() async {
    let operation = BoundedContextOperation { "ready" }
    let result = await operation.value(timeout: .seconds(1))
    XCTAssertEqual(result, "ready")
  }
}
