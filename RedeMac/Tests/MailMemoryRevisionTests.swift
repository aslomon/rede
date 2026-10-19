import Foundation
import XCTest
@testable import Rede

final class MailMemoryRevisionTests: XCTestCase {
    func testRemovedReferenceSplitsIntoReadablePermanentComponents() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a"), fixture.message("b", references: ["a"])]))
        let result = await store.upsert(fixture.snapshot([fixture.message("b")]))
        XCTAssertEqual(result.disposition, .stored)
        let messages = await store.messages(ids: ["a", "b"])
        XCTAssertEqual(Set(messages.map(\.messageID)), ["a", "b"])
        let summaries = await store.threads()
        XCTAssertEqual(summaries.map(\.threadKey).sorted(), ["a", "b"])
        try await store.flush()
        let reopened = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let restored = await reopened.messages(ids: ["a", "b"])
        XCTAssertEqual(Set(restored.map(\.messageID)), ["a", "b"])
        let state = await reopened.state
        XCTAssertEqual(state.quarantinedFiles, 0)
    }

    func testSplitWriteFailurePreservesPriorConnectedRecord() async throws {
        let fixture = MailStoreFixture()
        let setup = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await setup.upsert(fixture.snapshot([fixture.message("a"), fixture.message("b", references: ["a"])]))
        try await setup.flush()
        let original = try fixture.bytes(), fault = MailRevisionFault()
        let obstructed = fixture.root.appendingPathComponent("threads/" + MailMemoryFiles.fileName(key: "b"))
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true }, onOperation: { operation in
            if case .write = operation, fault.once() {
                try? FileManager.default.createDirectory(at: obstructed, withIntermediateDirectories: false)
            }
        })
        let failed = await store.upsert(fixture.snapshot([fixture.message("b")]))
        XCTAssertEqual(failed.disposition, .failed)
        let restored = await store.thread(key: "a")
        XCTAssertEqual(Set(restored?.messages.map(\.messageID) ?? []), ["a", "b"])
        let path = "threads/" + MailMemoryFiles.fileName(key: "a")
        XCTAssertEqual(try fixture.bytes()[path], original[path])
        try FileManager.default.trashItem(at: obstructed, resultingItemURL: nil)
        let reopened = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let records = await reopened.messages(ids: ["a", "b"])
        XCTAssertEqual(Set(records.map(\.messageID)), ["a", "b"])
    }

    func testPendingThreadReceiptSurvivesClearAllAndRestart() async throws {
        let fixture = MailStoreFixture()
        let setup = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await setup.upsert(fixture.snapshot([fixture.message("a"), fixture.message("b")]))
        let store = MailMemoryStore(rootURL: fixture.root)
        let thread = try await store.trash(threadKey: "a", forManagement: true)
        let all = try await store.trashAll(confirmed: true, forManagement: true)
        let pending = try await store.trashReceipts(forManagement: true)
        XCTAssertEqual(Set(pending.map(\.id)), [thread.id, all.id])
        let reopened = MailMemoryStore(rootURL: fixture.root)
        try await reopened.restore(all, forManagement: true)
        let after = MailMemoryStore(rootURL: fixture.root)
        try await after.restore(thread, forManagement: true)
        let summaries = await after.threads(forManagement: true)
        XCTAssertEqual(Set(summaries.map(\.threadKey)), ["a", "b"])
    }

    func testCancellationAfterFirstMoveCompletesRecoverableDisabledManagement() async throws {
        let fixture = MailStoreFixture()
        let setup = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await setup.upsert(fixture.snapshot([fixture.message("a")]))
        let fault = MailRevisionFault()
        let store = MailMemoryStore(rootURL: fixture.root, onOperation: { operation in
            if case .move = operation, fault.once() { withUnsafeCurrentTask { $0?.cancel() } }
        })
        let operation = Task { try await store.trash(threadKey: "a", forManagement: true) }
        let receipt = try await operation.value
        let pending = try await store.trashReceipts(forManagement: true)
        XCTAssertTrue(pending.contains(receipt))
        try await store.restore(receipt, forManagement: true)
        let records = await store.threads(forManagement: true)
        XCTAssertEqual(records.map(\.threadKey), ["a"])
    }

    func testReceiptWriteFailureRollsBackThreadAndBackup() async throws {
        let fixture = MailStoreFixture()
        let setup = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await setup.upsert(fixture.snapshot([fixture.message("a")]))
        var changed = fixture.message("a")
        changed.text = "Synthetic revision"
        _ = await setup.upsert(fixture.snapshot([changed]))
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true }, onOperation: { operation in
            if case .trash = operation {
                try? FileManager.default.createDirectory(at: fixture.root.appendingPathComponent("trash-receipts.json"),
                                                         withIntermediateDirectories: false)
            }
        })
        do { _ = try await store.trash(threadKey: "a"); XCTFail("Expected injected receipt IO failure") } catch {}
        let record = await store.thread(key: "a")
        XCTAssertEqual(record?.messages.first?.text, changed.text)
        XCTAssertTrue(try fixture.relativeFiles().contains { $0.hasPrefix("backup/") })
    }

    func testClearAllReceiptWriteFailureRestoresOriginalRoot() async throws {
        let fixture = MailStoreFixture()
        let setup = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await setup.upsert(fixture.snapshot([fixture.message("a")]))
        try await setup.flush()
        let before = try fixture.bytes(), fault = MailRevisionFault()
        let store = MailMemoryStore(rootURL: fixture.root, onOperation: { operation in
            if case .write = operation, fault.once() {
                try? FileManager.default.createDirectory(at: fixture.root.appendingPathComponent("trash-receipts.json"),
                                                         withIntermediateDirectories: false)
            }
        })
        do {
            _ = try await store.trashAll(confirmed: true, forManagement: true)
            XCTFail("Expected injected receipt write failure")
        } catch {}
        XCTAssertEqual(try fixture.bytes(), before)
        let retained = await store.threads(forManagement: true)
        XCTAssertEqual(retained.map(\.threadKey), ["a"])
    }

    func testCancelledSearchAndUpsertKeepStateAndDataUnchanged() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        try await store.flush()
        let state = await store.state, bytes = try fixture.bytes()
        let operation = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = await store.search(.init(scope: .email, text: "schedule Friday"))
            return await store.upsert(fixture.snapshot([fixture.message("b")]))
        }
        let result = await operation.value
        XCTAssertEqual(result.failure, .cancelled)
        let after = await store.state
        XCTAssertEqual(after, state)
        XCTAssertEqual(try fixture.bytes(), bytes)
    }
}

private final class MailRevisionFault: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false
    func once() -> Bool {
        lock.withLock {
            guard !fired else { return false }
            fired = true
            return true
        }
    }
}
