import XCTest
@testable import Rede

@MainActor
final class EmailMemoryWarmupTests: XCTestCase {
  func testWarmupDoesNotBlockRecordingAndStartsOnlyOneExistingModelTask() async {
    let fixture = DelayedWarmupFixture()
    let warmup = EmailMemoryWarmup { model in await fixture.run(model) }
    let before = ContinuousClock.now
    warmup.start(modelID: "fixture", isInstalled: true)
    warmup.start(modelID: "fixture", isInstalled: true)
    XCTAssertLessThan(before.duration(to: .now), .milliseconds(50))
    for _ in 0..<100 {
      if await fixture.calls > 0 { break }
      await Task.yield()
    }
    let count = await fixture.calls
    XCTAssertEqual(count, 1)
    await fixture.release()
  }

  func testMissingModelNeverTriggersDownloadOrRuntimeStartup() async {
    let fixture = DelayedWarmupFixture()
    let warmup = EmailMemoryWarmup { model in await fixture.run(model) }
    warmup.start(modelID: "missing", isInstalled: false)
    for _ in 0..<10 { await Task.yield() }
    let count = await fixture.calls
    XCTAssertEqual(count, 0)
  }
}

private actor DelayedWarmupFixture {
  private(set) var calls = 0
  var continuation: CheckedContinuation<Void, Never>?
  var released = false
  func run(_ model: String) async {
    calls += 1
    if released { return }
    await withCheckedContinuation { continuation = $0 }
  }
  func release() { released = true; continuation?.resume(); continuation = nil }
}
