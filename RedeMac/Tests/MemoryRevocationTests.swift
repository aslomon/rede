import XCTest

@testable import Rede

@MainActor
final class MemoryRevocationTests: XCTestCase {
  func testSemanticClearRevokesCachedMatchesAndEarlierWrites() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = EmailSemanticMemoryStore(fileURL: directory.appendingPathComponent("email.json"))
    let authorization = store.authorization
    let record = EmailSemanticMemoryRecord(
      date: Date(), modeID: "textImprover", appBundleID: nil, appName: nil, windowTitle: nil,
      rawTranscript: "raw example", finalText: "prior draft", embedding: [1, 0],
      embeddingModel: "fixture")
    store.append(record, authorizedBy: authorization)

    let context = EmailSemanticMemoryContext(
      matches: [.init(record: record, score: 1, authorization: authorization)], level: .medium)
    XCTAssertNotNil(EmailMemoryPrompt.render(context))
    store.clear()
    store.append(record, authorizedBy: authorization)
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertNil(EmailMemoryPrompt.render(context))
    store.append(record, authorizedBy: store.authorization)
    XCTAssertEqual(store.records, [record])
  }

  func testVocabularyClearRejectsAnUncooperativeExtractor() async {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = MemoryStore(fileURL: directory.appendingPathComponent("memory.json"))
    let archive = ArchiveStore(fileURL: directory.appendingPathComponent("archive.json"))
    let extractor = PausedMemoryExtractor()
    let coordinator = MemoryCoordinator(memory: store, archive: archive) { await extractor.extract($0) }
    let ingestion = coordinator.ingest(rawTranscript: "private draft")
    await extractor.waitForStart()
    store.clear()
    await extractor.finish()
    await ingestion.value
    XCTAssertTrue(store.snapshot.candidates.isEmpty)
    XCTAssertNil(store.snapshot.lastProcessed)
  }

  func testArchiveDeletionRevokesAnInFlightRecompute() async {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = MemoryStore(fileURL: directory.appendingPathComponent("memory.json"))
    let archive = ArchiveStore(fileURL: directory.appendingPathComponent("archive.json"))
    archive.append(.init(
      mode: .textImprover, rawTranscript: "deleted document", finalText: "deleted document",
      backend: .remote, durationSec: 1))
    let extractor = PausedMemoryExtractor()
    let coordinator = MemoryCoordinator(memory: store, archive: archive) { await extractor.extract($0) }
    let recompute = Task { await coordinator.recomputeMemory() }
    await extractor.waitForStart()
    archive.clear()
    await extractor.finish()
    await recompute.value
    XCTAssertFalse(coordinator.isRecomputing)
    XCTAssertTrue(store.snapshot.candidates.isEmpty)
    XCTAssertNil(store.snapshot.lastProcessed)
  }

  func testAutomaticCatchupExcludesArchiveAtClearAcrossRelaunch() async {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fileURL = directory.appendingPathComponent("memory.json")
    let archiveURL = directory.appendingPathComponent("archive.json")
    let archive = ArchiveStore(fileURL: archiveURL)
    append("Oldterm", to: archive)
    append("Oldterm", to: archive)
    MemoryStore(fileURL: fileURL).clear(ignoringArchiveEntries: archive.entries.map(\.id))

    let reloadedArchive = ArchiveStore(fileURL: archiveURL)
    let reloaded = MemoryStore(fileURL: fileURL)
    let coordinator = MemoryCoordinator(memory: reloaded, archive: reloadedArchive) { text in
      [.init(lemma: text.lowercased(), surfaceForm: text, category: .name)]
    }
    await coordinator.catchUpIfNeeded()
    XCTAssertTrue(reloaded.snapshot.candidates.isEmpty)

    append("Newterm", to: reloadedArchive)
    append("Newterm", to: reloadedArchive)
    await coordinator.catchUpIfNeeded()
    XCTAssertEqual(reloaded.confirmed.map(\.term), ["Newterm"])
    XCTAssertFalse(reloaded.candidates.contains { $0.lemma == "oldterm" })

    await coordinator.recomputeMemory()
    XCTAssertEqual(Set(reloaded.confirmed.map(\.term)), ["Oldterm", "Newterm"])
    XCTAssertNil(reloaded.snapshot.ignoredArchiveEntryIDs)
  }

  private func append(_ text: String, to archive: ArchiveStore) {
    archive.append(.init(
      mode: .textImprover, rawTranscript: text, finalText: text, backend: .remote, durationSec: 1))
  }

  func testRevocationSurvivesReenableAndInvalidatesEarlierWork() {
    let store = EmailSemanticMemoryStore(
      fileURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let first = store.authorization
    store.revokeWork()
    let second = store.authorization
    store.revokeWork()
    XCTAssertFalse(first.isValid)
    XCTAssertFalse(second.isValid)
    XCTAssertTrue(store.authorization.isValid)
  }
}

private actor PausedMemoryExtractor {
  private var result: CheckedContinuation<[ExtractedTerm], Never>?
  private var started: CheckedContinuation<Void, Never>?

  func extract(_ text: String) async -> [ExtractedTerm] {
    await withCheckedContinuation { continuation in
      result = continuation
      started?.resume()
      started = nil
    }
  }

  func waitForStart() async {
    if result != nil { return }
    await withCheckedContinuation { started = $0 }
  }

  func finish() {
    result?.resume(returning: [
      .init(lemma: "zyrgalon", surfaceForm: "Zyrgalon", category: .name)
    ])
    result = nil
  }
}
