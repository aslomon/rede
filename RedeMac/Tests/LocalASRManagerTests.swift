import Foundation
import XCTest
@testable import Rede

@MainActor
final class LocalASRManagerTests: XCTestCase {
    func testLateDownloadProgressCannotResurrectCompletedPreparation() async throws {
        let service = PreparationDouble()
        let manager = LocalASRManager(service: service)
        manager.prepare(.moonshineGermanSmall)
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertNil(manager.progress["moonshine"])
        await service.sendLateProgress()
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertNil(manager.progress["moonshine"])
    }
}

private actor PreparationDouble: LocalASRServicing {
    private var callback: LocalASRDownloadService.Progress?
    func readiness(_ selection: LocalASRSelection?, language: String) -> LocalASRReadiness { .init(state: .ready) }
    func prepare(_ selection: LocalASRSelection, language: String,
                 onProgress: @escaping LocalASRDownloadService.Progress) async throws { callback = onProgress }
    func remove(_ selection: LocalASRSelection) throws {}
    func sendLateProgress() { callback?(.init(fraction: 0.5, receivedBytes: 50, totalBytes: 100)) }
}
