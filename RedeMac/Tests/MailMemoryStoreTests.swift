import Foundation
import Darwin
import XCTest
@testable import Rede

final class MailMemoryStoreTests: XCTestCase {
    func testLinkedMessagesDedupePersistAndNeverMergeBySubject() async throws {
        let fixture = MailStoreFixture()
        let operations = MailOperationCounter()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true }, onOperation: { operations.hit($0) })
        let chain = (0..<6).map { fixture.message("m\($0)", references: $0 == 0 ? [] : ["m\($0 - 1)"]) }
        let first = await store.upsert(fixture.snapshot(chain))
        XCTAssertNil(first.failure)
        XCTAssertEqual(first.disposition, .stored)
        _ = await store.upsert(fixture.snapshot([fixture.message("decoy")]))
        try await store.flush()
        let bytes = try fixture.bytes()
        let writes = operations.writes
        var recapture = chain
        recapture[0].capturedAt = Date(timeIntervalSince1970: 999_999)
        recapture[0].provenance = .viewerVisible
        let duplicate = await store.upsert(fixture.snapshot(recapture))
        XCTAssertEqual(duplicate.disposition, .unchanged)
        try await store.flush()
        XCTAssertEqual(operations.writes, writes)
        XCTAssertEqual(try fixture.bytes(), bytes)
        let reopened = MailMemoryStore(rootURL: fixture.root, isEnabled: { true },
            now: { Date(timeIntervalSince1970: 400 * 86_400) })
        let restored = await reopened.thread(key: "m0")
        XCTAssertEqual(restored?.messages.count, 6)
        let decoy = await reopened.thread(key: "decoy")
        XCTAssertEqual(decoy?.messages.count, 1)
    }

    func testReferenceOnlyChangeBridgesExactlyTwoComponentsAndKeepsBodyBackup() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a"), fixture.message("b")]))
        _ = await store.upsert(fixture.snapshot([fixture.message("unrelated")]))
        var bridge = fixture.message("b", references: ["a"])
        let bridged = await store.upsert(fixture.snapshot([bridge]))
        XCTAssertEqual(bridged.disposition, .stored)
        let joined = await store.thread(key: "a")
        XCTAssertEqual(Set(joined?.messages.map(\.messageID) ?? []), ["a", "b"])
        let state = await store.state
        XCTAssertEqual(state.threadCount, 2)
        bridge.text = "Changed body"
        bridge.contentHash = MailMessageRecord.contentHash(subject: bridge.subject, sender: bridge.sender,
                                                          text: bridge.text)
        _ = await store.upsert(fixture.snapshot([bridge]))
        XCTAssertTrue(try fixture.relativeFiles().contains { $0.hasPrefix("backup/") && $0.hasSuffix(".bak") })
    }

    func testDisabledStoreDoesNoIOOrRetrievalAndLeavesExistingBytesUntouched() async throws {
        let fixture = MailStoreFixture()
        let enabled = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await enabled.upsert(fixture.snapshot([fixture.message("a")]))
        try await enabled.flush()
        let before = try fixture.bytes()
        let operations = MailOperationCounter()
        let disabled = MailMemoryStore(rootURL: fixture.root, onOperation: { operations.hit($0) })
        let result = await disabled.upsert(fixture.snapshot([fixture.message("b")]))
        let messages = await disabled.messages(ids: ["a"])
        let thread = await disabled.thread(key: "a")
        let matches = await disabled.search(.init(scope: .email, text: "Synthetic"))
        XCTAssertEqual(result.disposition, .disabled)
        XCTAssertTrue(messages.isEmpty)
        XCTAssertNil(thread)
        XCTAssertTrue(matches.isEmpty)
        XCTAssertEqual(operations.count, 0)
        XCTAssertEqual(try fixture.bytes(), before)
    }

    func testMetadataIndexCannotInventReferenceEdgesBetweenIndependentMessages() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        try await store.flush()
        let index = fixture.root.appendingPathComponent("index.json")
        var manifest = try JSONDecoder().decode(MailMemoryManifest.self, from: Data(contentsOf: index))
        manifest.threads[0].identifiers.append("ghost")
        try JSONEncoder().encode(manifest).write(to: index)
        let reopened = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        let leaked = await reopened.search(.init(scope: .email, text: "unseen", referencedIDs: ["ghost"]))
        XCTAssertTrue(leaked.isEmpty)
        _ = await reopened.upsert(fixture.snapshot([fixture.message("ghost")]))
        let independent = await reopened.thread(key: "ghost")
        XCTAssertEqual(independent?.messages.map(\.messageID), ["ghost"])
        let state = await reopened.state
        XCTAssertEqual(state.threadCount, 2)
    }
}

struct MailStoreFixture {
    let root = Self.physicalTemporaryDirectory()
        .appendingPathComponent("SyntheticMailStore-\(UUID().uuidString)/mail-memory/v1")
    private static func physicalTemporaryDirectory() -> URL {
        // Foundation retains the macOS /var alias here; the product correctly rejects symlink ancestors.
        guard let path = realpath(FileManager.default.temporaryDirectory.path, nil) else {
            return FileManager.default.temporaryDirectory
        }
        defer { free(path) }
        return URL(fileURLWithPath: String(cString: path), isDirectory: true)
    }
    func message(_ id: String, references: [String] = []) -> MailMessageRecord {
        let subject = "Synthetic subject", sender = "anna@example.invalid", text = "Synthetic \(id) schedule Friday"
        return .init(messageID: id, references: references, subject: subject, sender: sender, recipients: [],
                     text: text, textTruncated: false,
                     contentHash: MailMessageRecord.contentHash(subject: subject, sender: sender, text: text),
                     capturedAt: Date(timeIntervalSince1970: 100), provenance: .viewerSelected)
    }
    func snapshot(_ messages: [MailMessageRecord], binding: MailThreadCoverage.Binding = .viewerSelected,
                  ancestors: [MailMessageRecord] = []) -> MailThreadSnapshot {
        .init(subjectNormalized: "synthetic subject", messages: messages, storedAncestors: ancestors,
              seedMessageIDs: Array(messages.map(\.messageID).prefix(3)),
              componentIDs: (messages + ancestors).reduce(into: Set<String>()) {
                $0.formUnion(MailThreadGraph.identifiers($1))
              }.sorted(),
              coverage: .init(binding: binding, completeness: .closedSet, automation: .granted),
              capturedAt: Date(timeIntervalSince1970: 100))
    }
    func relativeFiles() throws -> [String] {
        guard let iterator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return []
        }
        return iterator.compactMap { $0 as? URL }.filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        }.map { String($0.path.dropFirst(root.path.count + 1)) }.sorted()
    }
    func bytes() throws -> [String: Data] {
        try Dictionary(uniqueKeysWithValues: relativeFiles().map {
            ($0, try Data(contentsOf: root.appendingPathComponent($0)))
        })
    }
}

final class MailOperationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    private var writeCount = 0
    var count: Int { lock.withLock { value } }
    var writes: Int { lock.withLock { writeCount } }
    func hit(_ operation: MailMemoryOperation) {
        lock.withLock {
            value += 1
            if case .write = operation { writeCount += 1 }
        }
    }
}
