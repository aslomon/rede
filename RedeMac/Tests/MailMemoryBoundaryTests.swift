import Foundation
import XCTest
@testable import Rede

final class MailMemoryBoundaryTests: XCTestCase {
    func testCapPausesIngestionWithoutErasingExistingRecords() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true }, limits: .init(threads: 2))
        _ = await store.upsert(fixture.snapshot([fixture.message("a"), fixture.message("b")]))
        try await store.flush()
        let before = try fixture.bytes()
        let result = await store.upsert(fixture.snapshot([fixture.message("c")]))
        XCTAssertEqual(result.disposition, .capReached)
        let records = await store.messages(ids: ["a", "b", "c"])
        XCTAssertEqual(Set(records.map(\.messageID)), ["a", "b"])
        XCTAssertEqual(try fixture.bytes(), before)
    }

    func testOnlyEligibleLiveMessagesAreSavedAndDirectoriesStayPrivate() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let compose = await store.upsert(fixture.snapshot([fixture.message("draft")], binding: .composeMatched))
        XCTAssertEqual(compose.disposition, .notEligible)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.root.path))
        _ = await store.upsert(fixture.snapshot([fixture.message("a")], ancestors: [fixture.message("context-only")]))
        try await store.flush()
        let missing = await store.messages(ids: ["context-only"])
        XCTAssertTrue(missing.isEmpty)
        for relative in ["", "threads"] {
            let path = fixture.root.appendingPathComponent(relative).path
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o700)
        }
        for relative in try fixture.relativeFiles() {
            let path = fixture.root.appendingPathComponent(relative).path
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        }
    }

    func testCorruptFilesAreQuarantinedAndIndexRebuiltWithoutDeletingPayload() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        try await store.flush()
        let path = try XCTUnwrap(try fixture.relativeFiles().first { $0.hasPrefix("threads/") })
        let corrupt = Data("synthetic-corrupt-retained".utf8)
        try corrupt.write(to: fixture.root.appendingPathComponent(path))
        try Data("broken-index".utf8).write(to: fixture.root.appendingPathComponent("index.json"))
        let reopened = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let record = await reopened.thread(key: "a")
        XCTAssertNil(record)
        let state = await reopened.state
        XCTAssertEqual(state.quarantinedFiles, 2)
        let retained = try fixture.bytes().filter { $0.key.hasPrefix("corrupt/") }
        XCTAssertTrue(retained.values.contains(corrupt))
    }

    func testSymlinkedAncestorWithMissingTailNeverWritesOutsideStore() async throws {
        let fixture = MailStoreFixture()
        let base = fixture.root.deletingLastPathComponent().deletingLastPathComponent()
        let outside = base.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: base.appendingPathComponent("mail-memory"),
                                                  withDestinationURL: outside)
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let result = await store.upsert(fixture.snapshot([fixture.message("a")]))
        XCTAssertEqual(result.failure, .invalidPath)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
    }

    func testTrashRestoreSurvivesReinitAndClearAllRequiresExplicitConfirmation() async throws {
        let fixture = MailStoreFixture()
        XCTAssertTrue(fixture.root.path.contains("/SyntheticMailStore-"))
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        var revised = fixture.message("a")
        revised.text = "Synthetic revised body"
        _ = await store.upsert(fixture.snapshot([revised]))
        try await store.flush()
        let receipt = try await store.trash(threadKey: "a")
        let absent = await store.thread(key: "a")
        XCTAssertNil(absent)
        XCTAssertFalse(try fixture.relativeFiles().contains { $0.hasPrefix("backup/") })
        let reopened = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        try await reopened.restore(receipt)
        let restored = await reopened.thread(key: "a")
        XCTAssertEqual(restored?.messages.first?.text, revised.text)
        do {
            _ = try await reopened.trashAll(confirmed: false)
            XCTFail("Confirmation required")
        } catch { XCTAssertEqual(error as? MailMemoryFailure, .confirmationRequired) }
        let all = try await reopened.trashAll(confirmed: true)
        let empty = await reopened.messages(ids: ["a"])
        XCTAssertTrue(empty.isEmpty)
        try await reopened.restore(all)
        let recovered = await reopened.thread(key: "a")
        XCTAssertEqual(recovered?.messages.first?.text, revised.text)
    }

    func testReceiptCannotReadOrMoveAnUnrelatedDirectory() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        try await store.flush()
        let unrelated = fixture.root.deletingLastPathComponent().appendingPathComponent("unrelated/threads")
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)
        let canary = unrelated.appendingPathComponent("canary")
        try Data("synthetic-unrelated-canary".utf8).write(to: canary)
        let directory = unrelated.deletingLastPathComponent()
        let receipt = TrashReceipt(id: UUID(), kind: .thread, threadKey: "fake", trashedURL: directory,
                                   contentHash: try MailMemoryFiles.digest(directory), createdAt: Date())
        try JSONEncoder().encode([receipt]).write(to: fixture.root.appendingPathComponent("trash-receipts.json"))
        do {
            try await store.restore(receipt)
            XCTFail("Receipt must stay in this volume's Trash")
        } catch { XCTAssertEqual(error as? MailMemoryFailure, .invalidPath) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: canary.path))
    }

    func testByteCapRetainsOldBodyAndOversizedUnicodeIsRejectedBeforeIO() async throws {
        let fixture = MailStoreFixture()
        let original = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await original.upsert(fixture.snapshot([fixture.message("a")]))
        try await original.flush()
        let state = await original.state
        let before = try fixture.bytes()
        let limited = MailMemoryStore(rootURL: fixture.root, isEnabled: { true },
                                      limits: .init(bytes: state.totalBytes + 50))
        var changed = fixture.message("a")
        changed.text = String(repeating: "synthetic change ", count: 100)
        let paused = await limited.upsert(fixture.snapshot([changed]))
        XCTAssertEqual(paused.disposition, .capReached)
        XCTAssertEqual(try fixture.bytes(), before)
        let operations = MailOperationCounter()
        let fresh = MailMemoryStore(rootURL: MailStoreFixture().root, isEnabled: { true },
                                    onOperation: { operations.hit($0) })
        changed.text = "a" + String(repeating: "\u{301}", count: 200_001)
        let rejected = await fresh.upsert(fixture.snapshot([changed]))
        XCTAssertEqual(rejected.failure, .invalidRecord)
        XCTAssertEqual(operations.count, 0)
    }

    func testMissingIndexRecoversThreadsButDisconnectedPayloadIsQuarantined() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        try await store.flush()
        let stored = await store.thread(key: "a")
        let record = try XCTUnwrap(stored)
        var disconnected = record
        disconnected.messages.append(fixture.message("unlinked-same-subject"))
        let path = "threads/" + MailMemoryFiles.fileName(key: "a")
        try JSONEncoder().encode(disconnected).write(to: fixture.root.appendingPathComponent(path))
        try FileManager.default.trashItem(at: fixture.root.appendingPathComponent("index.json"), resultingItemURL: nil)
        let reopened = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let value = await reopened.thread(key: "a")
        XCTAssertNil(value)
        let state = await reopened.state
        XCTAssertEqual(state.quarantinedFiles, 1)
    }
}
