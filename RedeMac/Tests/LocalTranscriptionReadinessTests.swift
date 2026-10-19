import XCTest

@testable import Rede

final class LocalTranscriptionReadinessTests: XCTestCase {
  func testReadySelectedEngineNeedsNoWhisper() {
    for selection in [LocalASRSelection.appleSpeech, .moonshineGermanSmall] {
      XCTAssertTrue(LocalTranscriptionReadiness.canTranscribe(selection: selection,
        readiness: .init(state: .ready), whisperInstalled: false))
    }
  }

  func testInstalledUnverifiedEngineCanTakeTheBoundedOfflineFileVerificationPath() {
    XCTAssertTrue(LocalTranscriptionReadiness.canTranscribe(selection: .appleSpeech,
      readiness: .init(state: .notVerified), whisperInstalled: false))
  }

  func testUnreadySelectedEngineCanUseOnlyAnAlreadyInstalledWhisperFallback() {
    for status in [LocalASRReadiness.State.needsDownload, .unavailable] {
      for selection in [LocalASRSelection.appleSpeech, .moonshineGermanSmall] {
        XCTAssertFalse(LocalTranscriptionReadiness.canTranscribe(selection: selection,
          readiness: .init(state: status), whisperInstalled: false))
        XCTAssertTrue(LocalTranscriptionReadiness.canTranscribe(selection: selection,
          readiness: .init(state: status), whisperInstalled: true))
      }
    }
  }

  func testNilAndUnknownSelectionsCannotBorrowAnotherEnginesReadyState() {
    let unknown = LocalASRSelection(engineID: "apple-speech", modelID: "unknown", version: "unknown")
    for selection in [LocalASRSelection?.none, unknown] {
      XCTAssertFalse(LocalTranscriptionReadiness.canTranscribe(selection: selection,
        readiness: .init(state: .ready), whisperInstalled: false))
    }
    XCTAssertTrue(LocalTranscriptionReadiness.canTranscribe(selection: nil,
      readiness: .init(state: .unavailable), whisperInstalled: true))
  }
}
