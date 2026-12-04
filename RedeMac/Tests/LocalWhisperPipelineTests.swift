import Foundation
import XCTest

@testable import Rede

final class LocalWhisperPipelineTests: XCTestCase {
  func testCancellationLeavesSharedLoadAvailable() async throws {
    let cache = LocalWhisperPipelineCache<Int>()
    let load = SuspendedWhisperLoad()
    let prewarm = Task { try await cache.pipeline(named: "small", load: { await load.run() }) }
    await load.waitUntilStarted()

    let decode = Task { try await cache.pipeline(named: "small", load: { -1 }) }
    prewarm.cancel()
    do {
      _ = try await prewarm.value
      XCTFail("Cancelled waiter must finish while the load remains suspended")
    } catch is CancellationError {}

    await load.complete(with: 42)
    let decoded = try await decode.value
    let cached = try await cache.pipeline(named: "small", load: { -1 })
    XCTAssertEqual(decoded, 42)
    XCTAssertEqual(cached, 42)
  }

  func testInvalidationDiscardsStaleLoadAndAllowsRetry() async throws {
    let cache = LocalWhisperPipelineCache<Int>()
    let load = SuspendedWhisperLoad()
    let stale = Task { try await cache.pipeline(named: "small", load: { await load.run() }) }
    await load.waitUntilStarted()
    try await cache.invalidate("small") {}
    do {
      _ = try await stale.value
      XCTFail("The model was deleted during load")
    } catch is CancellationError {}

    let replacement = try await cache.pipeline(named: "small", load: { 2 })
    await load.complete(with: 1)
    let cached = try await cache.pipeline(named: "small", load: { -1 })
    XCTAssertEqual(replacement, 2)
    XCTAssertEqual(cached, 2)
  }

  func testDeletionInvalidatesAnInstallBeforeItCanPublish() async throws {
    let cache = LocalWhisperPipelineCache<Int>()
    let stale = try await cache.beginInstall("small")
    try await cache.invalidate("small") {}
    let current = try await cache.beginInstall("small")
    do {
      try await cache.commitInstall("small", id: stale) {
        XCTFail("Deleted installation must never replace files")
      }
      XCTFail("Expected stale installation to be cancelled")
    } catch is CancellationError {}
    try await cache.commitInstall("small", id: current) {}
  }

  func testWaitingDecodeCancellationAndActiveErrorAllowAnotherDecode() async throws {
    let queue = LocalWhisperDecodeQueue()
    let load = SuspendedWhisperLoad()
    let active = Task {
      try await queue.decode {
        _ = await load.run()
        throw CocoaError(.fileReadCorruptFile)
      }
    }
    await load.waitUntilStarted()

    let cancelled = Task {
      try await queue.decode {
        XCTFail("Cancelled decode must never use the shared decoder")
        return ""
      }
    }
    let next = Task { try await queue.decode { "second" } }
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(2))
    while await queue.pendingCount < 2, clock.now < deadline {
      await Task.yield()
    }
    let waiting = await queue.pendingCount
    XCTAssertEqual(waiting, 2)
    cancelled.cancel()
    do {
      _ = try await cancelled.value
      XCTFail("Expected waiting decode cancellation")
    } catch is CancellationError {}

    let remaining = await queue.pendingCount
    XCTAssertEqual(remaining, 1)
    await load.complete(with: 1)
    do {
      _ = try await active.value
      XCTFail("Expected the active decode's own error")
    } catch let error as CocoaError {
      XCTAssertEqual(error.code, .fileReadCorruptFile)
    }
    let nextResult = try await next.value
    XCTAssertEqual(nextResult, "second")
  }

  func testFailedPipelineLoadCanBeRetried() async throws {
    let cache = LocalWhisperPipelineCache<Int>()
    do {
      _ = try await cache.pipeline(named: "small", load: { throw CocoaError(.fileReadCorruptFile) })
      XCTFail("Expected failed load")
    } catch let error as CocoaError {
      XCTAssertEqual(error.code, .fileReadCorruptFile)
    }
    let replacement = try await cache.pipeline(named: "small", load: { 2 })
    XCTAssertEqual(replacement, 2)
  }
}

private actor SuspendedWhisperLoad {
  private var result: CheckedContinuation<Int, Never>?
  private var started: CheckedContinuation<Void, Never>?

  func run() async -> Int {
    await withCheckedContinuation { continuation in
      result = continuation
      started?.resume()
      started = nil
    }
  }

  func waitUntilStarted() async {
    guard result == nil else { return }
    await withCheckedContinuation { started = $0 }
  }

  func complete(with value: Int) {
    result?.resume(returning: value)
    result = nil
  }
}
