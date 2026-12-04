import Foundation
import OSLog
import Observation

private let emailMemoryLogger = Logger(subsystem: "app.rede.mac", category: "EmailMemory")

struct EmailSemanticMemorySnapshot: Codable, Sendable {
  var records: [EmailSemanticMemoryRecord]

  init(records: [EmailSemanticMemoryRecord] = []) {
    self.records = records
  }
}

@Observable
@MainActor
final class EmailSemanticMemoryStore {
  nonisolated static let maxEntries = 300
  nonisolated static let retentionDays = 30

  private(set) var snapshot: EmailSemanticMemorySnapshot
  @ObservationIgnored private(set) var authorization = MemoryWorkAuthorization()

  private let fileURL: URL
  private let encoder: JSONEncoder
  private let decoder: JSONDecoder

  init(fileURL: URL = AppSupportPaths.emailSemanticMemoryURL) {
    self.fileURL = fileURL
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.sortedKeys]
    self.encoder = encoder
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    self.decoder = decoder
    self.snapshot = Self.loadSnapshot(from: fileURL, decoder: decoder)
    prune()
  }

  var records: [EmailSemanticMemoryRecord] {
    let cutoff = Self.retentionCutoff()
    return snapshot.records.filter { $0.date >= cutoff }
  }

  func append(
    _ record: EmailSemanticMemoryRecord, authorizedBy authorization: MemoryWorkAuthorization? = nil
  ) {
    guard authorization == nil || authorization === self.authorization else { return }
    guard !record.finalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return
    }
    guard !record.embedding.isEmpty else { return }
    snapshot.records.removeAll { $0.id == record.id }
    snapshot.records.insert(record, at: 0)
    prune()
    persist()
  }

  func revokeWork() {
    authorization.revoke()
    authorization = MemoryWorkAuthorization()
  }

  func clear() {
    revokeWork()
    snapshot = EmailSemanticMemorySnapshot()
    try? FileManager.default.removeItem(at: fileURL)
  }

  private func prune(now: Date = Date()) {
    let cutoff = Self.retentionCutoff(now: now)
    snapshot.records.removeAll { $0.date < cutoff }
    snapshot.records.sort { $0.date > $1.date }
    if snapshot.records.count > Self.maxEntries {
      snapshot.records = Array(snapshot.records.prefix(Self.maxEntries))
    }
  }

  private static func retentionCutoff(now: Date = Date()) -> Date {
    Calendar.current.date(byAdding: .day, value: -retentionDays, to: now)
      ?? now.addingTimeInterval(-TimeInterval(retentionDays) * 86_400)
  }

  private static func loadSnapshot(
    from url: URL,
    decoder: JSONDecoder
  ) -> EmailSemanticMemorySnapshot {
    guard let data = try? Data(contentsOf: url) else { return EmailSemanticMemorySnapshot() }
    if let snapshot = try? decoder.decode(EmailSemanticMemorySnapshot.self, from: data) {
      return snapshot
    }
    if let legacyRecords = try? decoder.decode([EmailSemanticMemoryRecord].self, from: data) {
      return EmailSemanticMemorySnapshot(records: legacyRecords)
    }
    emailMemoryLogger.error("Failed to decode semantic email memory; starting empty.")
    return EmailSemanticMemorySnapshot()
  }

  private func persist() {
    do {
      try FileManager.default.createDirectory(
        at: fileURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      let data = try encoder.encode(snapshot)
      try SecureFileWriter.write(data, to: fileURL)
    } catch {
      emailMemoryLogger.error(
        "Failed to persist semantic email memory: \(error.localizedDescription, privacy: .public)")
    }
  }
}
