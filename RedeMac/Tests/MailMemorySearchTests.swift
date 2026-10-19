import Foundation
import XCTest
@testable import Rede

final class MailMemorySearchTests: XCTestCase {
    func testLexicalScopeExactAncestorsAndCurrentMessagePrecedence() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a"), fixture.message("b", references: ["a"])]))
        let lexical = await store.search(.init(scope: .email, text: "schedule Friday"))
        XCTAssertEqual(lexical.first?.source, .lexical)
        let other = await store.search(.init(scope: .other, text: "schedule Friday", referencedIDs: ["a"]))
        XCTAssertTrue(other.isEmpty)
        var current = fixture.message("a")
        current.text = "Current mail is authoritative"
        let exact = await store.search(.init(scope: .email, text: "unrelated words", referencedIDs: ["a"],
                                             currentMessages: [current]))
        XCTAssertEqual(exact.first?.source, .exactReference)
        XCTAssertEqual(exact.first?.messages.first(where: { $0.messageID == "a" })?.text, current.text)
        let unrelated = await store.search(.init(scope: .email, text: "schedule Friday",
                                                 participants: ["other@invalid"]))
        XCTAssertTrue(unrelated.isEmpty)
    }

    func testVectorModelMismatchUsesLexicalFallbackWithoutChangingRawBytes() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true }, isIdle: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        try await store.flush()
        let before = try fixture.bytes()
        let first = MailEmbeddingTag(model: "local", version: "one", dimensions: 2)
        let second = MailEmbeddingTag(model: "local", version: "two", dimensions: 3)
        _ = try await store.cacheEmbeddings(using: .init(tag: first, embed: { _ in [1, 0] }))
        let semantic = await store.search(.init(scope: .email, text: "unseen query",
                                                embedding: [1, 0], embeddingTag: first))
        XCTAssertEqual(semantic.first?.source, .embedding)
        let migrated = await store.search(.init(scope: .email, text: "schedule Friday",
                                                embedding: [1, 0, 0], embeddingTag: second))
        XCTAssertEqual(migrated.first?.source, .lexical)
        let count = try await store.cacheEmbeddings(using: .init(tag: second, embed: { _ in [1, 0, 0] }))
        XCTAssertGreaterThan(count, 0)
        XCTAssertEqual(try fixture.bytes(), before)
    }

    func testCacheNeverReusesAnotherModelTagOrNonfiniteQueryVector() async throws {
        let fixture = MailStoreFixture()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { true }, isIdle: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        let first = MailEmbeddingTag(model: "local:version", version: "one", dimensions: 2)
        let collision = MailEmbeddingTag(model: "local", version: "version:one", dimensions: 2)
        _ = try await store.cacheEmbeddings(using: .init(tag: first, embed: { _ in [0, 1] }))
        let original = await store.search(.init(scope: .email, text: "unseen",
                                               embedding: [0, 1], embeddingTag: first))
        XCTAssertEqual(original.first?.source, .embedding)
        let invalid = await store.search(.init(scope: .email, text: "unseen",
                                               embedding: [.nan, 1], embeddingTag: first))
        XCTAssertTrue(invalid.isEmpty)
        let wrongTag = await store.search(.init(scope: .email, text: "unseen",
                                               embedding: [0, 1], embeddingTag: collision))
        XCTAssertTrue(wrongTag.isEmpty)
    }

    func testLateEmbeddingIsDiscardedAfterDisableAndCancellationIsTerminal() async throws {
        let fixture = MailStoreFixture()
        let gate = MailStoreGate()
        let store = MailMemoryStore(rootURL: fixture.root, isEnabled: { gate.enabled }, isIdle: { true })
        _ = await store.upsert(fixture.snapshot([fixture.message("a")]))
        try await store.flush()
        let before = try fixture.bytes()
        let tag = MailEmbeddingTag(model: "local", version: "one", dimensions: 2)
        let client = MailReadyEmbeddingClient(tag: tag, embed: { _ in
            try? await Task.sleep(for: .milliseconds(80))
            return [1, 0]
        })
        let work = Task { try await store.cacheEmbeddings(using: client) }
        try await Task.sleep(for: .milliseconds(20))
        gate.setEnabled(false)
        let count = try await work.value
        XCTAssertEqual(count, 0)
        gate.setEnabled(true)
        let missing = await store.search(.init(scope: .email, text: "unseen",
                                               embedding: [1, 0], embeddingTag: tag))
        XCTAssertTrue(missing.isEmpty)
        let cancelled = Task { try await store.cacheEmbeddings(using: client) }
        try await Task.sleep(for: .milliseconds(20))
        cancelled.cancel()
        do { _ = try await cancelled.value; XCTFail("Expected cancellation") } catch is CancellationError {}
        XCTAssertEqual(try fixture.bytes(), before)
    }
}

private final class MailStoreGate: @unchecked Sendable {
    private let lock = NSLock()
    private var value = true
    var enabled: Bool { lock.withLock { value } }
    func setEnabled(_ enabled: Bool) { lock.withLock { value = enabled } }
}
