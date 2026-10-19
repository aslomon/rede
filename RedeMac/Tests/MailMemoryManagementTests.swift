import Foundation
import XCTest
@testable import Rede

final class MailMemoryManagementTests: XCTestCase {
    func testExplicitManagementWorksWhileCaptureAndRetrievalStayDisabled() async throws {
        let fixture = MailStoreFixture(), gate = MailManagementGate(), operations = MailOperationCounter()
        let setup = MailMemoryStore(rootURL: fixture.root, isEnabled: { gate.enabled })
        _ = await setup.upsert(fixture.snapshot([fixture.message("a")]))
        try await setup.flush()
        gate.disable()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { gate.enabled },
                                    onOperation: { operations.hit($0) })
        let before = try fixture.bytes(), count = operations.count
        try await assertDisabled(store, fixture: fixture)
        XCTAssertEqual(operations.count, count)
        XCTAssertEqual(try fixture.bytes(), before)
        let state = await store.open(forManagement: true)
        XCTAssertEqual(state.threadCount, 1)
        let summaries = await store.threads(forManagement: true)
        XCTAssertEqual(summaries.map(\.threadKey), ["a"])
        let receipt = try await store.trash(threadKey: "a", forManagement: true)
        let receipts = try await store.trashReceipts(forManagement: true)
        XCTAssertEqual(receipts, [receipt])
        try await store.restore(receipt, forManagement: true)
        let all = try await store.trashAll(confirmed: true, forManagement: true)
        try await store.restore(all, forManagement: true)
        let restored = await store.threads(forManagement: true)
        XCTAssertEqual(restored.map(\.threadKey), ["a"])
        let after = try fixture.bytes(), afterCount = operations.count
        try await assertDisabled(store, fixture: fixture)
        XCTAssertEqual(operations.count, afterCount)
        XCTAssertEqual(try fixture.bytes(), after)
        XCTAssertFalse(gate.enabled)
    }

    private func assertDisabled(_ store: MailMemoryStore, fixture: MailStoreFixture) async throws {
        let state = await store.open()
        let summaries = await store.threads()
        let receipts = try await store.trashReceipts()
        let result = await store.upsert(fixture.snapshot([fixture.message("never-captured")]))
        let messages = await store.messages(ids: ["a"])
        let matches = await store.search(.init(scope: .email, text: "schedule Friday"))
        XCTAssertEqual(state.status, .disabled)
        XCTAssertEqual(state.threadCount, 0)
        XCTAssertTrue(summaries.isEmpty && receipts.isEmpty && messages.isEmpty && matches.isEmpty)
        XCTAssertEqual(result.disposition, .disabled)
    }
}

private final class MailManagementGate: @unchecked Sendable {
    private let lock = NSLock()
    private var value = true
    var enabled: Bool { lock.withLock { value } }
    func disable() { lock.withLock { value = false } }
}
