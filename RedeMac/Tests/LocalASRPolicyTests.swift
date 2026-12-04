import Foundation
import XCTest
@testable import Rede

@MainActor
final class LocalASRPolicyTests: XCTestCase {
    func testCleanAuthoritativeLocalFinalAvoidsSecondFilePass() async throws {
        let session = LocalFinalDouble()
        let live = WorkflowLiveSupport(finalTextTrusted: true) { session }
        live.begin(language: "de", keywords: ["Rinnert"])
        let final = try await live.finalTranscript()
        XCTAssertEqual(final, "Authoritative final")
        XCTAssertEqual(session.finishes, 1)
    }

    func testPreviewOnlyFinalStopsImmediatelyAndUsesFile() async throws {
        let session = LocalFinalDouble()
        let preview = WorkflowLiveSupport(finalTextTrusted: false) { session }
        preview.begin(language: "de", keywords: [])
        let previewFinal = try await preview.finalTranscript()
        XCTAssertNil(previewFinal)
        XCTAssertEqual(session.finishes, 0)
        XCTAssertEqual(session.cancels, 1)
        let repeated = try await preview.finalTranscript()
        XCTAssertNil(repeated)
    }

    func testPreviewOnlyDoesNotTurnUserCancellationIntoFileFallback() async throws {
        let session = LocalFinalDouble()
        let preview = WorkflowLiveSupport(finalTextTrusted: false) { session }
        preview.begin(language: "de", keywords: [])
        preview.cancel()
        do {
            _ = try await preview.finalTranscript()
            XCTFail("Expected terminal cancellation")
        } catch is CancellationError { }
        XCTAssertEqual(session.finishes, 0)
    }

    func testCapabilitiesDoNotPromiseUnverifiedNativeVocabularyConditioning() throws {
        for selection in [LocalASRSelection.moonshineGermanSmall, .appleSpeech] {
            let capability = try XCTUnwrap(LocalASRCatalog.capabilities(for: selection))
            XCTAssertTrue(capability.streamsPartialText)
            XCTAssertTrue(capability.revisablePartials)
            XCTAssertFalse(capability.needsNetwork)
            XCTAssertFalse(capability.acceptsVocabularyHints)
            XCTAssertTrue(capability.finalTextTrusted)
        }
        XCTAssertEqual(LocalASRCatalog.capabilities(for: .appleSpeech)?.minimumMacOS, 26)
    }

    func testRemoteSecureLocalResolverStaysClosedWithLocalLiveAvailable() {
        XCTAssertEqual(LiveAvailability.resolve(featureEnabled: true, secureLocal: true,
            backendIsRemote: true, hasAPIKey: true, microphoneAuthorized: true), .unavailable(.secureLocal))
        XCTAssertEqual(LocalLiveAvailability.resolve(featureEnabled: true, backendIsLocal: true,
            readiness: .init(state: .ready), microphoneAuthorized: true), .available)
    }
}

@MainActor
private final class LocalFinalDouble: LiveSessionControlling {
    var snapshot = LiveTranscriptSnapshot()
    var phase = LiveTranscriptionController.Phase.idle
    var finishes = 0, cancels = 0
    func begin(_ configuration: LiveConfiguration) { phase = .streaming }
    func finish() async -> LiveOutcome { finishes += 1; return .transcript("Authoritative final", .init()) }
    func cancel() { cancels += 1; phase = .cancelled }
}
