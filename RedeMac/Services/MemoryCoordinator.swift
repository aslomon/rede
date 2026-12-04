import CryptoKit
import Foundation
import OSLog
import Observation

private let coordinatorLogger = Logger(
  subsystem: "app.rede.mac", category: "MemoryCoordinator")

/// Drives the two-speed Memory cadence (docs/MEMORY-spezifikation.md):
/// - per-run incremental fold off the main actor, never blocking,
/// - a daily decay/prune pass,
/// - a manual full recompute over the archive, which can auto-promote recurring domain terms,
/// - app-launch catch-up gated by an archive content hash.
///
/// Candidate computation is conservative: recurring names/foreign terms auto-promote after two
/// documents, generic domain terms after three; denylist/manual removal always wins.
@Observable
@MainActor
final class MemoryCoordinator {
  /// True while a full recompute / catch-up is running, for UI ("Analysieren…").
  private(set) var isRecomputing = false
  private(set) var lastDailyPassDay: Date?

  private let memory: MemoryStore
  private let archive: ArchiveStore
  private let extract: @Sendable (String) async -> [ExtractedTerm]
  private var recomputeID: UUID?

  init(
    memory: MemoryStore,
    archive: ArchiveStore,
    extract: @escaping @Sendable (String) async -> [ExtractedTerm] = {
      await MemoryExtractionService().extract(from: $0)
    }
  ) {
    self.memory = memory
    self.archive = archive
    self.extract = extract
  }

  // MARK: - Per-run incremental fold (background, non-blocking)

  /// Folds one raw transcript off the main actor.
  @discardableResult
  func ingest(rawTranscript: String, date: Date = Date()) -> Task<Void, Never> {
    let authorization = memory.authorization
    let archiveAuthorization = archive.authorization
    let extract = self.extract
    return Task(priority: .utility) { [weak self] in
      let terms = await authorization.perform { () -> [ExtractedTerm] in
        await archiveAuthorization.perform { await extract(rawTranscript) } ?? []
      }
      guard authorization.isValid, archiveAuthorization.isValid,
        let terms, !terms.isEmpty else { return }
      self?.memory.fold(extracted: terms, at: date)
    }
  }

  func revokeWork() {
    memory.revokeWork()
    resetRecompute()
  }

  func resetRecompute() {
    recomputeID = nil
    isRecomputing = false
  }

  // MARK: - Daily decay/prune

  /// Runs the decay/prune pass at most once per calendar day.
  func runDailyPassIfNeeded(now: Date = Date()) {
    let today = Calendar.current.startOfDay(for: now)
    if let last = lastDailyPassDay, Calendar.current.isDate(last, inSameDayAs: today) {
      return
    }
    lastDailyPassDay = today
    memory.decayAndPrune(now: now)
  }

  // MARK: - Manual full recompute

  /// Full pass over the entire archive ("Jetzt analysieren"). Rebuilds the candidate index and
  /// auto-promotes recurring domain terms. Existing learned terms/denylist are preserved.
  /// Extraction runs off the main actor.
  func recomputeMemory() async {
    await recompute(entries: archive.entries, explicit: true)
  }

  private func recompute(entries: [ArchiveEntry], explicit: Bool) async {
    guard recomputeID == nil, !Task.isCancelled else { return }
    let id = UUID()
    recomputeID = id
    isRecomputing = true
    defer {
      if recomputeID == id { resetRecompute() }
    }

    let authorization = memory.authorization
    let archiveAuthorization = archive.authorization
    let transcripts = entries.map(\.rawTranscript)
    let extract = self.extract
    let result = await authorization.perform { () -> [[ExtractedTerm]] in
      await archiveAuthorization.perform {
        var perDocument: [[ExtractedTerm]] = []
        perDocument.reserveCapacity(transcripts.count)
        for transcript in transcripts {
          guard !Task.isCancelled else { break }
          perDocument.append(await extract(transcript))
        }
        return perDocument
      } ?? []
    }

    guard recomputeID == id, authorization.isValid, archiveAuthorization.isValid,
      let result, result.count == entries.count else { return }
    let currentEntries = explicit ? archive.entries : automaticArchiveEntries
    guard currentEntries.map(\.id) == entries.map(\.id) else { return }
    memory.replaceCandidates(result, dates: entries.map(\.date))
    memory.updateWatermark(
      contentHash: Self.contentHash(of: transcripts), resetArchiveExclusions: explicit)
  }

  // MARK: - App-launch catch-up (mtime/hash gated)

  /// On launch, recompute only when the archive content changed since the last watermark.
  /// Cheap no-op when nothing changed (the central reason to hash the archive).
  func catchUpIfNeeded() async {
    let entries = automaticArchiveEntries
    let transcripts = entries.map(\.rawTranscript)
    let contentHash = Self.contentHash(of: transcripts)
    guard !memory.isUpToDate(with: contentHash) else {
      coordinatorLogger.debug("Memory catch-up skipped; archive unchanged.")
      return
    }
    await recompute(entries: entries, explicit: false)
  }

  private var automaticArchiveEntries: [ArchiveEntry] {
    guard let ignored = memory.snapshot.ignoredArchiveEntryIDs else { return archive.entries }
    let ignoredIDs = Set(ignored)
    return archive.entries.filter { !ignoredIDs.contains($0.id) }
  }

  // MARK: - Hashing

  /// Stable content hash over the raw transcripts; gates catch-up + records the watermark.
  static func contentHash(of transcripts: [String]) -> String {
    var hasher = SHA256()
    hasher.update(data: Data("\(transcripts.count)\u{0}".utf8))
    for transcript in transcripts {
      hasher.update(data: Data(transcript.utf8))
      hasher.update(data: Data([0]))
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }
}
