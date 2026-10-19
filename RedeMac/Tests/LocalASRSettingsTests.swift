import Foundation
import XCTest
@testable import Rede

final class LocalASRSettingsTests: XCTestCase {
    func testLegacySettingsKeepWhisperIdentityAndLocalLiveOff() throws {
        let data = Data("""
            {"selectedLocalTranscriptionModelName":"existing-whisper-id",
             "secureLocalModeEnabled":false,"liveTranscriptionEnabled":true}
            """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertNil(settings.selectedLocalASR)
        XCTAssertFalse(settings.localLiveEnabled)
        XCTAssertEqual(settings.selectedLocalTranscriptionModelName, "existing-whisper-id")
        XCTAssertFalse(settings.secureLocalModeEnabled)
        XCTAssertTrue(settings.liveTranscriptionEnabled)
    }

    func testLocalSelectionRoundTripPreservesRemoteAndLegacySettings() throws {
        var settings = AppSettings()
        settings.selectedLocalASR = .moonshineGermanSmall
        settings.localLiveEnabled = true
        settings.selectedLocalTranscriptionModelName = "existing-whisper-id"
        settings.liveTranscriptionEnabled = true
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.selectedLocalASR, .moonshineGermanSmall)
        XCTAssertTrue(decoded.localLiveEnabled)
        XCTAssertTrue(decoded.secureLocalModeEnabled)
        XCTAssertTrue(decoded.liveTranscriptionEnabled)
        XCTAssertEqual(decoded.selectedLocalTranscriptionModelName, "existing-whisper-id")
    }

    func testProductionMemoryTermMergeAndCleanupKeepConservativeCorrections() {
        let terms = AppState.mergedTerms(userTerms: ["Jason Rinnert"], memoryTerms: ["Rinnert", "Müller"])
        let text = WorkflowTranscriptionProcessor.clean("Jason Rinert und Anna Müller.", mode: .localTranscription,
            backend: .local, dictionary: DictationDictionary(), fuzzyTerms: terms)
        XCTAssertEqual(text, "Jason Rinnert und Anna Müller.")
        let unchanged = WorkflowTranscriptionProcessor.clean(
            "anna.möhlerklammeraffebeispiel.de", mode: .localTranscription,
            backend: .local, dictionary: DictationDictionary(), fuzzyTerms: terms)
        XCTAssertEqual(unchanged, "anna.möhlerklammeraffebeispiel.de")
    }
}
