import Foundation
import XCTest
@testable import Rede

final class LocalASRRouterTests: XCTestCase {
    func testNilSelectionUsesLegacyAndPreservesItsExactModelID() async throws {
        let count = RouterCounter()
        let router = LocalASRRouter(selected: { _, _, _, _ in XCTFail("Unexpected new engine"); return "" },
            legacy: { _, _, model, _ in await count.record(model); return "Legacy" }, verifiedLegacy: { _ in false })
        let result = try await router.transcribe(selection: nil, url: url,
            language: "de", terms: [], legacyModelName: "old-id")
        XCTAssertEqual(result, "Legacy")
        let ids = await count.models
        XCTAssertEqual(ids, ["old-id"])
    }

    func testNewCleanFinalSkipsLegacyFilePass() async throws {
        let router = LocalASRRouter(selected: { _, _, _, _ in "New final" },
            legacy: { _, _, _, _ in XCTFail("No double transcription"); return "" }, verifiedLegacy: { _ in true })
        let result = try await router.transcribe(selection: .appleSpeech, url: url,
            language: "de", terms: [], legacyModelName: "old-id")
        XCTAssertEqual(result, "New final")
    }

    func testEmptyNewResultFallsBackOnlyToExplicitInstalledLegacy() async throws {
        let router = LocalASRRouter(selected: { _, _, _, _ in "  " },
            legacy: { _, _, model, _ in XCTAssertEqual(model, "verified-id"); return "Legacy" },
            verifiedLegacy: { $0 == "verified-id" })
        let result = try await router.transcribe(selection: .moonshineGermanSmall, url: url,
            language: "de", terms: [], legacyModelName: "verified-id")
        XCTAssertEqual(result, "Legacy")
    }

    func testFailureWithoutInstalledLegacyPropagates() async {
        let router = LocalASRRouter(selected: { _, _, _, _ in throw LocalASRFailure.assetsMissing },
            legacy: { _, _, _, _ in XCTFail("Unverified legacy"); return "" }, verifiedLegacy: { _ in false })
        do {
            _ = try await router.transcribe(selection: .appleSpeech, url: url,
            language: "de", terms: [], legacyModelName: "missing")
            XCTFail("Expected failure")
        } catch { XCTAssertEqual(error as? LocalASRFailure, .assetsMissing) }
    }

    func testCancellationNeverFallsBack() async {
        let router = LocalASRRouter(selected: { _, _, _, _ in throw URLError(.cancelled) },
            legacy: { _, _, _, _ in XCTFail("Cancellation cannot fall back"); return "" },
            verifiedLegacy: { _ in true })
        do {
            _ = try await router.transcribe(selection: .appleSpeech, url: url,
            language: "de", terms: [], legacyModelName: "old-id")
            XCTFail("Expected cancellation")
        } catch { XCTAssertTrue(error is CancellationError) }
    }

    func testTypedCancellationNeverRunsLegacyOrRecordsFallback() async {
        let router = LocalASRRouter(selected: { _, _, _, _ in throw LocalASRFailure.cancelled },
            legacy: { _, _, _, _ in XCTFail("Cancelled run cannot fall back"); return "" },
            verifiedLegacy: { _ in true })
        do {
            _ = try await router.transcribe(selection: .appleSpeech, url: url, language: "de", terms: [],
                legacyModelName: "installed", onFallback: { _ in XCTFail("No fallback status on cancel") })
            XCTFail("Expected cancellation")
        } catch { XCTAssertTrue(error is CancellationError) }
    }

    private var url: URL { URL(fileURLWithPath: "/synthetic/test.wav") }
}

private actor RouterCounter {
    var models: [String] = []
    func record(_ model: String) { models.append(model) }
}
