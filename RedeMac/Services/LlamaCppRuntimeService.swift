import Darwin
import Foundation
import OSLog

private let llamaRuntimeLogger = Logger(subsystem: "app.rede.mac", category: "LlamaCppRuntime")

private func llamaRuntimeMilliseconds(since start: Date, until end: Date = Date()) -> Int {
  Int((end.timeIntervalSince(start) * 1000).rounded())
}

actor LlamaCppRuntimeService {
  static let shared = LlamaCppRuntimeService()

  enum RuntimeError: LocalizedError {
    case helperMissing
    case helperNotExecutable
    case modelUnknown(String)
    case modelNotInstalled(String)
    case portOwnershipMismatch
    case startupTimedOut
    case processLaunchFailed(String)

    var errorDescription: String? {
      switch self {
      case .helperMissing:
        return "Der llama.cpp-Helfer ist noch nicht in rede gebündelt."
      case .helperNotExecutable:
        return "Der llama.cpp-Helfer ist nicht ausführbar."
      case .modelUnknown(let modelID):
        return "Unbekanntes lokales Modell: \(modelID)"
      case .modelNotInstalled(let modelID):
        return "Das lokale Modell „\(modelID)“ ist noch nicht installiert."
      case .portOwnershipMismatch:
        return "Der lokale llama.cpp-Port gehört nicht zum gestarteten rede-Helper."
      case .startupTimedOut:
        return "llama.cpp konnte das Modell nicht rechtzeitig starten."
      case .processLaunchFailed(let message):
        return "llama.cpp konnte nicht gestartet werden: \(message)"
      }
    }
  }

  private struct RunningServer {
    let process: Process
    let configuration: LocalRuntimeConfiguration
    let client: LlamaCppServerClient
    let contextBudget: LocalContextBudget?
  }

  private let store: LlamaCppModelStore
  private var running: RunningServer?
  private var runningEmbedding: RunningServer?
  private let embeddingStarts = LocalRuntimeSingleFlight<LlamaCppServerClient>()
  private var embeddingGeneration = UUID()

  init(store: LlamaCppModelStore = .default) {
    self.store = store
  }

  /// Client for the chat/rewrite server (one model at a time).
  func client(for modelID: String) async throws -> LlamaCppServerClient {
    try await startOrReuseServer(modelID: modelID, embedding: false)
  }

  /// Client for the embedding server — runs concurrently with the rewrite server so semantic
  /// e-mail memory can embed while a rewrite model is loaded. Started with `--embedding`.
  func embeddingClient(for modelID: String) async throws -> LlamaCppServerClient {
    let trimmed = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
    let generation = embeddingGeneration
    let configuration = LocalRuntimeConfiguration(modelID: trimmed, contextTokens: 4_096)
    let warm = await reusableClient(configuration: configuration, embedding: true)
    try validateGeneration(generation)
    if let warm { return warm }
    return try await embeddingStarts.value(for: trimmed) {
      try await self.startOrReuseServer(modelID: trimmed, embedding: true,
        expectedEmbeddingGeneration: generation)
    }
  }

  /// Reads only a ready, live embedding slot. Never starts a server or performs a health request.
  func cachedEmbeddingClient(for modelID: String) -> LlamaCppServerClient? {
    guard let server = runningEmbedding,
      server.configuration.modelID == modelID.trimmingCharacters(in: .whitespacesAndNewlines),
      server.contextBudget != nil, server.process.isRunning
    else { return nil }
    return server.client
  }

  func contextTokenLimit(for modelID: String) -> Int? {
    contextBudget(for: modelID)?.servedContextTokens
  }

  func contextBudget(for modelID: String) -> LocalContextBudget? {
    guard let server = running,
      server.configuration.modelID == modelID.trimmingCharacters(in: .whitespacesAndNewlines),
      server.process.isRunning
    else { return nil }
    return server.contextBudget
  }

  private func startOrReuseServer(
    modelID: String, embedding: Bool, expectedEmbeddingGeneration: UUID? = nil
  ) async throws -> LlamaCppServerClient {
    try validateGeneration(expectedEmbeddingGeneration)
    let trimmed = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
    let budget = requestedBudget(for: trimmed, embedding: embedding)
    let configuration = LocalRuntimeConfiguration(modelID: trimmed,
      contextTokens: budget.servedContextTokens)
    let reused = await reusableClient(configuration: configuration, embedding: embedding)
    try validateGeneration(expectedEmbeddingGeneration)
    if let client = reused {
      return client
    }
    try await stopSlot(embedding: embedding)
    try validateGeneration(expectedEmbeddingGeneration)
    return try await startServer(configuration: configuration, budget: budget, embedding: embedding,
      expectedEmbeddingGeneration: expectedEmbeddingGeneration)
  }

  private func validateGeneration(_ expected: UUID?) throws {
    try Task.checkCancellation()
    if let expected, expected != embeddingGeneration { throw CancellationError() }
  }

  private func requestedBudget(for modelID: String, embedding: Bool) -> LocalContextBudget {
    if !embedding, let manifest = store.installedManifests().first(where: { $0.modelID == modelID }),
      let evidence = LocalRewriteBenchmark.records.first(where: {
        $0.fileName == manifest.fileName && $0.sha256 == manifest.sha256
          && $0.sizeBytes == manifest.sizeBytes && $0.hasAcceptedRewriteEvidence
      })
    {
      return evidence.budget(for: modelID, capabilities: .current())
    }
    return LocalContextBudget(modelID: modelID, servedContextTokens: 4_096)
  }

  private func reusableClient(configuration: LocalRuntimeConfiguration, embedding: Bool) async
    -> LlamaCppServerClient? {
    guard let server = embedding ? runningEmbedding : running,
      server.configuration == configuration, server.contextBudget != nil, server.process.isRunning
    else { return nil }
    let started = Date()
    let status = await server.client.healthStatus()
    log(stage: "reuse_health_check", embedding: embedding, since: started)
    return status == .ready ? server.client : nil
  }

  private func pendingServer(configuration: LocalRuntimeConfiguration, embedding: Bool) throws
    -> RunningServer {
    guard let modelURL = try? store.installedFileURL(forID: configuration.modelID) else {
      throw RuntimeError.modelNotInstalled(configuration.modelID)
    }
    let port = try Self.findFreeLocalPort()
    let client = LlamaCppServerClient(baseURL: URL(string: "http://127.0.0.1:\(port)")!,
      apiKey: UUID().uuidString, servedContextTokens: configuration.contextTokens)
    let process = Process()
    process.executableURL = try Self.bundledExecutableURL()
    process.arguments = Self.launchArguments(modelURL: modelURL, port: port,
      alias: configuration.modelID, contextSize: configuration.contextTokens, apiKey: client.apiKey,
      embedding: embedding)
    process.environment = Self.sanitizedEnvironment()
    process.standardOutput = Pipe()
    process.standardError = Pipe()
    return RunningServer(process: process, configuration: configuration,
      client: client, contextBudget: nil)
  }

  private func startServer(
    configuration: LocalRuntimeConfiguration,
    budget: LocalContextBudget,
    embedding: Bool,
    expectedEmbeddingGeneration: UUID?
  ) async throws -> LlamaCppServerClient {
    let server = try pendingServer(configuration: configuration, embedding: embedding)
    let started = Date()
    do {
      try server.process.run()
    } catch {
      throw RuntimeError.processLaunchFailed(error.localizedDescription)
    }
    log(stage: "process_launch", embedding: embedding, since: started)
    if embedding { runningEmbedding = server } else { running = server }
    do {
      let ready = try await readyServer(server, budget: budget, embedding: embedding,
        expectedEmbeddingGeneration: expectedEmbeddingGeneration)
      if embedding { runningEmbedding = ready } else { running = ready }
      log(stage: "cold_start", embedding: embedding, since: started)
      return ready.client
    } catch {
      if (embedding ? runningEmbedding : running)?.process === server.process {
        try? await stopSlot(embedding: embedding)
      }
      throw error
    }
  }

  private func readyServer(
    _ server: RunningServer,
    budget: LocalContextBudget,
    embedding: Bool,
    expectedEmbeddingGeneration: UUID?
  ) async throws -> RunningServer {
    let started = Date()
    try await waitUntilReady(client: server.client, process: server.process)
    log(stage: "health_wait", embedding: embedding, since: started)
    guard let port = server.client.baseURL.port,
      Self.listeningPIDs(for: port).contains(server.process.processIdentifier)
    else { throw RuntimeError.portOwnershipMismatch }
    let actual = try await server.client.servedContext(requested: server.configuration.contextTokens)
    try validateGeneration(expectedEmbeddingGeneration)
    guard (embedding ? runningEmbedding : running)?.process === server.process else {
      throw CancellationError()
    }
    let client = LlamaCppServerClient(baseURL: server.client.baseURL, apiKey: server.client.apiKey,
      session: server.client.session, servedContextTokens: actual)
    let evidence: LocalContextBudget.Evidence =
      actual == budget.servedContextTokens ? budget.evidence : .estimated
    return RunningServer(process: server.process, configuration: server.configuration, client: client,
      contextBudget: LocalContextBudget(modelID: server.configuration.modelID,
        servedContextTokens: actual, evidence: evidence))
  }

  private func log(stage: String, embedding: Bool, since start: Date) {
    let role = Self.roleLabel(embedding: embedding)
    let elapsed = llamaRuntimeMilliseconds(since: start)
    llamaRuntimeLogger.info(
      """
      stage=\(stage, privacy: .public) role=\(role, privacy: .public) \
      elapsed_ms=\(elapsed, privacy: .public)
      """
    )
  }

  /// Clears the embedding slot and any in-flight cold start without interrupting rewrite.
  func stopEmbedding() async {
    embeddingGeneration = UUID()
    await embeddingStarts.cancel()
    try? await stopSlot(embedding: true)
  }

  /// Stops both servers (rewrite + embedding) — e.g. on app teardown.
  func stop() async throws {
    await stopEmbedding()
    try await stopSlot(embedding: false)
  }

  private func stopSlot(embedding: Bool) async throws {
    let server = embedding ? runningEmbedding : running
    guard let server else { return }
    if embedding { runningEmbedding = nil } else { running = nil }
    guard server.process.isRunning else { return }
    server.process.terminate()
    try? await Task.sleep(nanoseconds: 500_000_000)
    if server.process.isRunning {
      kill(server.process.processIdentifier, SIGKILL)
    }
  }

  private func waitUntilReady(client: LlamaCppServerClient, process: Process) async throws {
    let deadline = Date().addingTimeInterval(120)
    while Date() < deadline {
      guard process.isRunning else {
        throw RuntimeError.processLaunchFailed("Der Helper-Prozess wurde beendet.")
      }
      let status = await client.healthStatus()
      if status == .ready { return }
      try await Task.sleep(nanoseconds: 500_000_000)
    }
    throw RuntimeError.startupTimedOut
  }

}

struct LlamaCppRewriteProvider: RewriteProvider {
  let modelID: String
  let runtime: LlamaCppRuntimeService

  init(modelID: String, runtime: LlamaCppRuntimeService = .shared) {
    self.modelID = modelID
    self.runtime = runtime
  }

  func rewrite(systemPrompt: String, userText: String, temperature: Double) async throws
    -> RewriteOutcome {
    let trimmed = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      throw LLMError.localModelUnavailable(
        "Kein lokales llama.cpp-Modell ausgewählt. Lade zuerst ein GGUF-Modell in den Einstellungen."
      )
    }

    do {
      let client = try await runtime.client(for: trimmed)
      let text = try await client.chatCompletion(
        modelID: trimmed,
        systemPrompt: systemPrompt,
        userText: userText,
        temperature: temperature
      )
      return RewriteOutcome(text: text, usedModelID: trimmed, requestedModelID: trimmed)
    } catch let runtimeError as LlamaCppRuntimeService.RuntimeError {
      throw LLMError.localModelUnavailable(
        runtimeError.localizedDescription
      )
    }
  }
}
