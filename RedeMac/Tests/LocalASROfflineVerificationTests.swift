import XCTest
@testable import Rede

final class LocalASROfflineVerificationTests: XCTestCase {
  func testInstalledUnverifiedEngineIsPreparedOfflineAndBecomesReady() async throws {
    let engine = OfflineEngineDouble(state: .notVerified)
    try await LocalASROfflineVerification.verify(engine: engine, configuration: .init())
    let prepares = await engine.prepareCount
    XCTAssertEqual(prepares, 1)
  }

  func testMissingAssetsAreNeverPreparedByOfflinePath() async {
    let engine = OfflineEngineDouble(state: .needsDownload)
    do {
      try await LocalASROfflineVerification.verify(engine: engine, configuration: .init())
      XCTFail("Missing assets must require explicit download")
    } catch { XCTAssertEqual(error as? LocalASRFailure, .assetsMissing) }
    let prepares = await engine.prepareCount
    XCTAssertEqual(prepares, 0)
  }

  func testReadyEngineNeedsNoPreparationAndCancellationIsTerminal() async throws {
    let engine = OfflineEngineDouble(state: .ready)
    try await LocalASROfflineVerification.verify(engine: engine, configuration: .init())
    let prepares = await engine.prepareCount
    XCTAssertEqual(prepares, 0)
    let task = Task { try await LocalASROfflineVerification.verify(engine: engine, configuration: .init()) }
    task.cancel()
    do { try await task.value; XCTFail("Cancelled") } catch { XCTAssertTrue(error is CancellationError) }
  }

  func testInflightCancellationDoesNotJoinUncooperativeEngine() async {
    let engine = OfflineEngineDouble(state: .notVerified, hang: true)
    let task = Task { try await LocalASROfflineVerification.verify(engine: engine, configuration: .init()) }
    for _ in 0..<100 {
      if await engine.prepareCount > 0 { break }
      try? await Task.sleep(for: .milliseconds(1))
    }
    let started = await engine.prepareCount
    XCTAssertGreaterThan(started, 0)
    let start = ContinuousClock.now
    task.cancel()
    do { try await task.value; XCTFail("Cancelled") } catch { XCTAssertTrue(error is CancellationError) }
    XCTAssertLessThan(start.duration(to: .now), .milliseconds(100))
  }

  func testUncooperativePrepareCannotHoldFileTranscriptionWaiter() async {
    let engine = OfflineEngineDouble(state: .notVerified, hang: true)
    let start = ContinuousClock.now
    do {
      try await LocalASROfflineVerification.verify(engine: engine, configuration: .init(), timeout: .milliseconds(20))
      XCTFail("Timeout")
    } catch { XCTAssertEqual(error as? LocalASRFailure, .timeout) }
    XCTAssertLessThan(start.duration(to: .now), .milliseconds(150))
  }
}

private actor OfflineEngineDouble: LocalASREngine {
  private var state: LocalASRReadiness.State
  private let hang: Bool
  private(set) var prepareCount = 0
  init(state: LocalASRReadiness.State, hang: Bool = false) { self.state = state; self.hang = hang }
  func readiness(_ configuration: LocalASRConfiguration) -> LocalASRReadiness { .init(state: state) }
  func prepare(_ configuration: LocalASRConfiguration) async {
    prepareCount += 1
    if hang {
      await withCheckedContinuation { continuation in
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { continuation.resume() }
      }
    }
    state = .ready
  }
  func transcribeFile(url: URL, language: String, terms: [String]) throws -> String { "synthetic" }
  func makeLiveStream(_ configuration: LocalASRConfiguration) throws -> any LocalASRLiveStream {
    throw LocalASRFailure.unsupported
  }
}
