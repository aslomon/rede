import Foundation
import OSLog

/// A single uncooperative embedding query cannot accumulate another query on every dictation.
final class EmailMemoryLookupPermit: @unchecked Sendable {
  static let shared = EmailMemoryLookupPermit()
  private let lock = NSLock()
  private var busy = false
  func acquire() -> Bool {
    lock.withLock {
      guard !busy else { return false }
      busy = true
      return true
    }
  }
  func release() { lock.withLock { busy = false } }
}

enum EmailMemoryLookup {
  private static let logger = Logger(subsystem: "app.rede.mac", category: "ContextMemory")

  static func start(
    dictatedText: String, context: AutomaticRewriteContext?, loader: EmailMemoryMatchLoader?,
    selection: SelectionContext? = nil
  ) -> BoundedContextOperation<[EmailMemoryMatch]>? {
    guard let loader else { return nil }
    let query = EmailMemoryQuery.make(dictatedText: dictatedText, context: context, selection: selection)
    return BoundedContextOperation(timeout: .milliseconds(600)) {
      guard !Task.isCancelled else { return [] }
      return await loader(query)
    }
  }

  static func matches(_ operation: BoundedContextOperation<[EmailMemoryMatch]>?) async -> [EmailMemoryMatch] {
    guard let operation else { return [] }
    let result = await operation.value(timeout: .milliseconds(600))
    let status = Task.isCancelled ? "cancelled" : (result == nil ? "timeout" : "completed")
    logger.info(
      "stage=context_memory status=\(status, privacy: .public) matches=\(result?.count ?? 0, privacy: .public)"
    )
    return Task.isCancelled ? [] : (result ?? []).filter(\.isAuthorized)
  }

  /// Current Nomic vectors take priority. Legacy examples remain searchable with their original
  /// unprefixed query, within the same bounded lookup and without comparing scores across spaces.
  static func search(
    _ query: String, records: [EmailSemanticMemoryRecord], modelID: String,
    level: SemanticEmailEnrichmentLevel, authorization: MemoryWorkAuthorization,
    embed: @escaping @Sendable (String) async throws -> [Double]
  ) async -> [EmailMemoryMatch] {
    let current = EmailMemoryEmbeddingSpace.currentVersion(for: modelID)
    let versions: [String?] = current.map { [$0, nil] } ?? [nil]
    for version in versions {
      guard authorization.isValid, !Task.isCancelled else { return [] }
      guard records.contains(where: {
        $0.embeddingModel == modelID && $0.embeddingVersion == version
      }) else { continue }
      let input = EmailMemoryEmbeddingSpace.query(query, version: version)
      guard !input.isEmpty else { return [] }
      guard let embedding = try? await embed(input),
        authorization.isValid, !Task.isCancelled else { return [] }
      let matches = EmailMemoryRetriever.retrieve(
        queryEmbedding: embedding, records: records, limit: level.retrievalLimit,
        minScore: level.minimumScore, embeddingModel: modelID, embeddingVersion: version,
        authorization: authorization)
      if !matches.isEmpty { return matches }
    }
    return []
  }

  static func coldSkipped() { logger.info("stage=context_memory status=cold_skipped") }
}
