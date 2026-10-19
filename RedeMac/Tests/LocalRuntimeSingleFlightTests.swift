import XCTest

@testable import Rede

final class LocalRuntimeSingleFlightTests: XCTestCase {
  func testConcurrentColdRequestsShareOneStart() async throws {
    let flight = LocalRuntimeSingleFlight<Int>()
    let gate = StartupGate()
    let first = Task { try await flight.value(for: "embedding") { await gate.start() } }
    await gate.waitForStart()
    let second = Task { try await flight.value(for: "embedding") { await gate.start() } }
    await waitForWaiters(2, flight: flight)
    await gate.release()
    let values = try await [first.value, second.value]
    XCTAssertEqual(values, [42, 42])
    let starts = await gate.starts
    XCTAssertEqual(starts, 1)
  }

  func testCancellingOneWaiterDoesNotCancelAnother() async throws {
    let flight = LocalRuntimeSingleFlight<Int>()
    let gate = StartupGate()
    let first = Task { try await flight.value(for: "embedding") { await gate.start() } }
    await gate.waitForStart()
    let second = Task { try await flight.value(for: "embedding") { await gate.start() } }
    await waitForWaiters(2, flight: flight)
    first.cancel()
    do { _ = try await first.value; XCTFail("Cancelled caller accepted startup") } catch {}
    await gate.release()
    let value = try await second.value
    XCTAssertEqual(value, 42)
  }

  func testStopInvalidatesLateCompletionAndAllowsFreshStart() async throws {
    let flight = LocalRuntimeSingleFlight<Int>()
    let gate = StartupGate()
    let old = Task { try await flight.value(for: "embedding") { await gate.start() } }
    await gate.waitForStart()
    await flight.cancel()
    await gate.release()
    do { _ = try await old.value; XCTFail("Stopped generation published") } catch {}
    let fresh = try await flight.value(for: "embedding") { 99 }
    XCTAssertEqual(fresh, 99)
  }

  func testCancellingLastWaiterReturnsBeforeUncooperativeStartCompletes() async throws {
    let flight = LocalRuntimeSingleFlight<Int>()
    let gate = StartupGate()
    let old = Task { try await flight.value(for: "embedding") { await gate.start() } }
    await gate.waitForStart()
    old.cancel()
    do { _ = try await old.value; XCTFail("Cancelled startup returned") } catch {}
    let fresh = try await flight.value(for: "embedding") { 99 }
    XCTAssertEqual(fresh, 99)
    await gate.release()
  }

  private func waitForWaiters(_ count: Int, flight: LocalRuntimeSingleFlight<Int>) async {
    for _ in 0..<10_000 {
      if await flight.waiterCount == count { return }
      await Task.yield()
    }
    XCTFail("Concurrent waiter did not join")
  }
}

private actor StartupGate {
  var starts = 0
  private var releaseContinuation: CheckedContinuation<Int, Never>?
  private var startContinuation: CheckedContinuation<Void, Never>?

  func start() async -> Int {
    starts += 1
    startContinuation?.resume()
    startContinuation = nil
    return await withCheckedContinuation { releaseContinuation = $0 }
  }

  func waitForStart() async {
    if starts > 0 { return }
    await withCheckedContinuation { startContinuation = $0 }
  }

  func release() {
    releaseContinuation?.resume(returning: 42)
    releaseContinuation = nil
  }
}
