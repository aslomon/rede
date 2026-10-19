import Foundation
import OSLog

/// Optional background warmup of an already installed embedding. It is never awaited by capture,
/// routing or paste, and one slow cold start cannot enqueue another on every recording.
@MainActor
final class EmailMemoryWarmup {
  private var task: Task<Void, Never>?
  private let warm: @Sendable (String) async -> Void

  init(warm: @escaping @Sendable (String) async -> Void = { model in
    let logger = Logger(subsystem: "app.rede.mac", category: "ContextMemory")
    do {
      _ = try await LlamaCppRuntimeService.shared.embeddingClient(for: model)
      logger.info("stage=context_memory_warmup status=ready")
    } catch { logger.info("stage=context_memory_warmup status=failed") }
  }) {
    self.warm = warm
  }

  func start(modelID: String, isInstalled: Bool) {
    guard isInstalled, !modelID.isEmpty, task == nil else { return }
    let warm = warm
    task = Task { [weak self] in
      await warm(modelID)
      self?.task = nil
    }
  }
}
