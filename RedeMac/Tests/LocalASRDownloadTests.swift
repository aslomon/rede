import Foundation
import XCTest
@testable import Rede

final class LocalASRDownloadTests: XCTestCase {
    func testCorruptDownloadCannotPromoteOrMarkVerified() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = LocalASRDownloadService(store: .init(root: root)) { _, _ in
            let url = root.appendingPathComponent(UUID().uuidString)
            try Data("bad".utf8).write(to: url)
            return url
        }
        do { try await service.download(model()) { _ in }; XCTFail("Expected integrity failure") } catch {
            XCTAssertEqual(error as? LocalASRFailure, .integrity)
        }
        XCTAssertFalse(try LocalASRStore(root: root).isInstalled(model()))
    }

    func testCancellationBeforeDownloadNeverCallsTransport() async throws {
        let calls = Calls()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = LocalASRStore(root: root)
        let service = LocalASRDownloadService(store: store) { _, _ in
            await calls.hit()
            throw LocalASRFailure.engineFailed
        }
        let task = Task { try await Task.sleep(for: .seconds(1)); try await service.download(model()) { _ in } }
        task.cancel()
        do { try await task.value; XCTFail("Expected cancellation") } catch is CancellationError {
        } catch { XCTFail("\(error)") }
        let count = await calls.count
        XCTAssertEqual(count, 0)
    }

    func testCancellationAfterTransportDoesNotLeaveTemporaryWeights() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let temporary = root.appendingPathComponent("transport-weights")
        let service = LocalASRDownloadService(store: .init(root: root)) { _, _ in
            try Data("abc".utf8).write(to: temporary)
            withUnsafeCurrentTask { $0?.cancel() }
            return temporary
        }
        let task = Task { try await service.download(model()) { _ in } }
        do { try await task.value; XCTFail("Expected cancellation") } catch is CancellationError {
        } catch { XCTFail("\(error)") }
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporary.path))
        XCTAssertFalse(try LocalASRStore(root: root).isInstalled(model()))
    }

    private func model() -> LocalASRModelDescriptor {
        .init(selection: .init(engineID: "fixture", modelID: "test", version: "1"), displayName: "Fixture",
              kind: .downloaded, minimumMacOS: 14, languages: ["de"], license: "MIT", attribution: "Fixture",
              sourceURL: URL(string: "https://example.invalid")!, files: [
                .init(name: "weights", bytes: 3,
                      sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
                      url: URL(string: "https://example.invalid")!)])
    }
}

private actor Calls {
    var count = 0
    func hit() { count += 1 }
}
