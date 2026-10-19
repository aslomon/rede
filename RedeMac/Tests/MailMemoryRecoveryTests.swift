import Foundation
import XCTest
@testable import Rede

final class MailMemoryRecoveryTests: XCTestCase {
    func testThreadTrashIncludesActualRollbackCopiesAndKeepsUnrelatedRecovery() async throws {
        let fixture = MailStoreFixture()
        try await createRollbackCopy(fixture)
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let unrelated = "recovery/unrelated.json"
        let unrelatedData = try Data(contentsOf: fixture.root.appendingPathComponent(
            "threads/" + MailMemoryFiles.fileName(key: "c")))
        try unrelatedData.write(to: fixture.root.appendingPathComponent(unrelated))
        let copies = try fixture.bytes().filter { $0.key.hasPrefix("recovery/") && $0.key != unrelated }
        XCTAssertFalse(copies.isEmpty, "Must exercise actual compensating rollback output")
        let receipt = try await store.trash(threadKey: "a")
        let retained = try fixture.bytes().filter { $0.key.hasPrefix("recovery/") }
        XCTAssertEqual(retained, [unrelated: unrelatedData])
        let inventory = try MailMemoryFiles.inventory(receipt.trashedURL)
        XCTAssertTrue(Set(copies.keys).isSubset(of: Set(inventory)))
        XCTAssertTrue(inventory.contains("threads/" + MailMemoryFiles.fileName(key: "a")))
        XCTAssertFalse(inventory.contains(unrelated))
        try await store.restore(receipt)
        let restoredCopies = try fixture.bytes().filter { $0.key.hasPrefix("recovery/") && $0.key != unrelated }
        XCTAssertEqual(restoredCopies, copies)
        let records = await store.messages(ids: ["a", "b", "c"])
        XCTAssertEqual(Set(records.map(\.messageID)), ["a", "b", "c"])
    }

    private func createRollbackCopy(_ fixture: MailStoreFixture) async throws {
        let setup = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await setup.upsert(fixture.snapshot([
            fixture.message("a"), fixture.message("b", references: ["a"]), fixture.message("c")
        ]))
        try await setup.flush()
        let fault = MailRecoveryFault()
        let obstructed = fixture.root.appendingPathComponent("threads/" + MailMemoryFiles.fileName(key: "b"))
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true }, onOperation: { operation in
            if case .write = operation, fault.once() {
                try? FileManager.default.createDirectory(at: obstructed, withIntermediateDirectories: false)
            }
        })
        let result = await store.upsert(fixture.snapshot([fixture.message("b")]))
        XCTAssertEqual(result.disposition, .failed)
        try FileManager.default.trashItem(at: obstructed, resultingItemURL: nil)
    }
}

private final class MailRecoveryFault: @unchecked Sendable {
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
