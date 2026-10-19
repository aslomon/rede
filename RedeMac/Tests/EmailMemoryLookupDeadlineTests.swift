import XCTest

@testable import Rede

private actor DelayedMemoryFixture {
  var held: CheckedContinuation<[EmailMemoryMatch], Never>?
  var released = false
  func run() async -> [EmailMemoryMatch] {
    if released { return [] }
    return await withCheckedContinuation { held = $0 }
  }
  func release() {
    released = true
    held?.resume(returning: [])
    held = nil
  }
}

final class EmailMemoryLookupDeadlineTests: XCTestCase {
  func testMemoryDeadlineStartsBeforeRoutingAndDoesNotJoinHungWorker() async {
    let fixture = DelayedMemoryFixture()
    let lookup = EmailMemoryLookup.start(
      dictatedText: "synthetic", context: nil, loader: { _ in await fixture.run() })
    let started = ContinuousClock.now
    let result = await EmailMemoryLookup.matches(lookup)
    XCTAssertTrue(result.isEmpty)
    XCTAssertLessThan(started.duration(to: .now), .milliseconds(950))
    await fixture.release()
  }

  func testMemoryDeadlineIsNotResetByLaterAwaitAfterRouting() async throws {
    let fixture = DelayedMemoryFixture()
    let lookup = EmailMemoryLookup.start(
      dictatedText: "synthetic", context: nil, loader: { _ in await fixture.run() })
    try await Task.sleep(for: .milliseconds(700))
    let started = ContinuousClock.now
    _ = await EmailMemoryLookup.matches(lookup)
    XCTAssertLessThan(started.duration(to: .now), .milliseconds(150))
    await fixture.release()
  }

  func testOnlyOneEmbeddingQueryCanRemainInFlightAfterTimeout() {
    let permit = EmailMemoryLookupPermit()
    XCTAssertTrue(permit.acquire())
    XCTAssertFalse(permit.acquire())
    permit.release()
    XCTAssertTrue(permit.acquire())
    permit.release()
  }
}
