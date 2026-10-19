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
    func testOfflineVerificationUsesNoDownloadAndCompletionKeepsLatestLanguage() async throws {
        let service = OfflinePreparationDouble()
        let manager = LocalASRManager(service: service)
        manager.verifyInstalled(.moonshineGermanSmall, language: "de")
        for _ in 0..<100 {
            if await service.verifyCount > 0 { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await manager.refresh(language: "en")
        await service.finishVerification()
        for _ in 0..<100 {
            if manager.progress["moonshine"] == nil { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await Task.yield()
        let downloads = await service.prepareCount
        let verified = await service.verifyCount
        XCTAssertEqual(downloads, 0)
        XCTAssertEqual(verified, 1)
        XCTAssertEqual(manager.state(for: .moonshineGermanSmall).state, .unavailable)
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

private actor OfflinePreparationDouble: LocalASRServicing {
    private var waiter: CheckedContinuation<Void, Never>?
    private(set) var prepareCount = 0
    private(set) var verifyCount = 0
    func readiness(_ selection: LocalASRSelection?, language: String) -> LocalASRReadiness {
        .init(state: language == "de" ? .ready : .unavailable)
    }
    func prepare(_ selection: LocalASRSelection, language: String,
                 onProgress: @escaping LocalASRDownloadService.Progress) { prepareCount += 1 }
    func verifyInstalled(_ selection: LocalASRSelection, language: String) async {
        verifyCount += 1
        await withCheckedContinuation { waiter = $0 }
    }
    func remove(_ selection: LocalASRSelection) {}
    func finishVerification() { waiter?.resume(); waiter = nil }
}
