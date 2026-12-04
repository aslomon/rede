import Foundation
import XCTest
@testable import Rede

final class LocalASRStoreTests: XCTestCase {
    func testCatalogCarriesIdentityLicenseAndPinnedArtifacts() {
        for model in LocalASRCatalog.models {
            XCTAssertFalse(model.license.isEmpty)
            XCTAssertFalse(model.attribution.isEmpty)
            XCTAssertEqual(LocalASRCatalog.model(for: model.selection)?.id, model.id)
        }
        let files = LocalASRCatalog.moonshineGermanSmall.files
        XCTAssertEqual(files.count, 8)
        XCTAssertEqual(files.reduce(0) { $0 + $1.bytes }, 121_800_823)
        XCTAssertTrue(files.allSatisfy { $0.sha256.count == 64 && $0.url.scheme == "https" })
        XCTAssertNil(LocalASRCatalog.model(for: .init(engineID: "unknown", modelID: "x", version: "1")))
    }

    func testOpeningAReadyModelChecksEachFileExactlyOnceAndRejectsTamperAndStaleBuild() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let digests = DigestCounter()
        let store = LocalASRStore(root: root, sha256: { try digests.hash($0) })
        let file = LocalASRModelDescriptor.File(name: "weights", bytes: 3,
            sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            url: URL(string: "https://example.invalid/model")!)
        let model = fixture(files: [file])
        let directory = try store.modelDirectory(for: model)
        let weights = directory.appendingPathComponent(file.name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: weights)
        try store.markVerified(model, build: "current", finalTextTrusted: true)

        let before = digests.count
        XCTAssertEqual(try store.verifiedModelDirectory(for: model, build: "current"), directory)
        XCTAssertEqual(digests.count - before, 1)
        XCTAssertThrowsError(try store.verifiedModelDirectory(for: model, build: "stale")) {
            XCTAssertEqual($0 as? LocalASRFailure, .notVerified)
        }
        let receipt = directory.appendingPathComponent("verification.json")
        let copiedReceipt = directory.appendingPathComponent("receipt-copy")
        try FileManager.default.moveItem(at: receipt, to: copiedReceipt)
        try FileManager.default.createSymbolicLink(at: receipt, withDestinationURL: copiedReceipt)
        XCTAssertThrowsError(try store.verifiedModelDirectory(for: model, build: "current")) {
            XCTAssertEqual($0 as? LocalASRFailure, .notVerified)
        }
        try FileManager.default.removeItem(at: receipt)
        try FileManager.default.moveItem(at: copiedReceipt, to: receipt)
        try Data("bad".utf8).write(to: weights)
        XCTAssertThrowsError(try store.verifiedModelDirectory(for: model, build: "current")) {
            XCTAssertEqual($0 as? LocalASRFailure, .assetsMissing)
        }

        let target = directory.appendingPathComponent("target")
        try FileManager.default.removeItem(at: weights)
        try Data("abc".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: weights, withDestinationURL: target)
        XCTAssertThrowsError(try store.verifiedModelDirectory(for: model, build: "current"))
    }

    func testLocalLiveNeedsOnlyOptInLocalBackendReadinessAndMicrophone() {
        let ready = LocalASRReadiness(state: .ready)
        XCTAssertEqual(LocalLiveAvailability.resolve(featureEnabled: true, backendIsLocal: true,
            readiness: ready, microphoneAuthorized: true), .available)
        XCTAssertEqual(LocalLiveAvailability.resolve(featureEnabled: true, backendIsLocal: false,
            readiness: ready, microphoneAuthorized: true), .unavailable(.remoteBackend))
        XCTAssertEqual(LocalLiveAvailability.resolve(featureEnabled: true, backendIsLocal: true,
            readiness: .init(state: .needsDownload), microphoneAuthorized: true), .unavailable(.engineNotInstalled))
    }

    func testInstallVerifiesBytesAndPinsBeforePromotingAndNeverTouchesWhisper() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = LocalASRStore(root: root)
        let file = LocalASRModelDescriptor.File(name: "weights", bytes: 3,
            sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            url: URL(string: "https://example.invalid/model")!)
        let model = fixture(files: [file])
        let partial = try store.makePartialDirectory(for: model)
        try Data("abc".utf8).write(to: partial.appendingPathComponent("weights"))
        try store.promote(partial, for: model)
        XCTAssertTrue(try store.isInstalled(model))
        XCTAssertNil(try store.verification(for: model, build: "test"))
        try store.markVerified(model, build: "test", finalTextTrusted: true)
        XCTAssertTrue(try XCTUnwrap(store.verification(for: model, build: "test")).finalTextTrusted)
        XCTAssertNil(try store.verification(for: model, build: "different-build"))
        let final = try store.modelDirectory(for: model)
        try Data("bad".utf8).write(to: final.appendingPathComponent("weights"))
        XCTAssertFalse(try store.isInstalled(model))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("whisperkit").path))
    }

    func testMalformedPathsAndSymlinkEscapesAreRejected() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = LocalASRStore(root: root)
        XCTAssertThrowsError(try store.modelDirectory(for: fixture(files: [], engine: "../escape")))
        let file = LocalASRModelDescriptor.File(name: "../outside", bytes: 0, sha256: "",
                                               url: URL(string: "https://example.invalid")!)
        XCTAssertThrowsError(try store.makePartialDirectory(for: fixture(files: [file])))
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("test"), withDestinationURL: outside)
        XCTAssertThrowsError(try store.modelDirectory(for: fixture(files: [])))
    }

    private func fixture(files: [LocalASRModelDescriptor.File], engine: String = "test") -> LocalASRModelDescriptor {
        .init(selection: .init(engineID: engine, modelID: "model", version: "1"), displayName: "Fixture",
              kind: .downloaded, minimumMacOS: 14, languages: ["de"], license: "MIT", attribution: "Fixture",
              sourceURL: URL(string: "https://example.invalid")!, files: files)
    }
}

private final class DigestCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    var count: Int { lock.withLock { calls } }

    func hash(_ url: URL) throws -> String {
        lock.withLock { calls += 1 }
        return try LlamaCppDownloadService.sha256Hex(for: url)
    }
}
