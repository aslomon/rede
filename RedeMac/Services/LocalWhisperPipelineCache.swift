import Foundation

/// Tracks one reusable pipeline and shares an in-flight load among requests for the same model.
actor LocalWhisperPipelineCache<Pipeline> {
  private struct Flight {
    let id: UUID
    let task: Task<Void, Never>
    var waiters: [UUID: CheckedContinuation<Pipeline, Error>]
  }

  private var flights: [String: Flight] = [:]
  private var installs: [String: UUID] = [:]
  private var cached: (name: String, pipeline: Pipeline)?
  private var requestedModel: String?

  func pipeline(
    named name: String, load: @escaping @Sendable () async throws -> Pipeline
  ) async throws -> Pipeline {
    try Task.checkCancellation()
    requestedModel = name
    if let cached, cached.name == name { return cached.pipeline }
    let waiterID = UUID()
    let pipeline: Pipeline = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        addWaiter(continuation, id: waiterID, name: name, load: load)
      }
    } onCancel: {
      Task { await self.cancelWaiter(id: waiterID, name: name) }
    }
    try Task.checkCancellation()
    return pipeline
  }

  func beginInstall(_ name: String) throws -> UUID {
    try Task.checkCancellation()
    guard installs[name] == nil else { throw CancellationError() }
    let id = UUID()
    installs[name] = id
    return id
  }

  func checkInstall(_ name: String, id: UUID) throws {
    try Task.checkCancellation()
    guard installs[name] == id else { throw CancellationError() }
  }

  func endInstall(_ name: String, id: UUID) {
    if installs[name] == id { installs[name] = nil }
  }

  func commitInstall(_ name: String, id: UUID, update: @Sendable () throws -> Void) throws {
    try checkInstall(name, id: id)
    try invalidate(name, update: update)
  }

  func invalidate(_ name: String, update: @Sendable () throws -> Void) throws {
    try update()
    installs[name] = nil
    if cached?.name == name { cached = nil }
    guard let flight = flights.removeValue(forKey: name) else { return }
    flight.task.cancel()
    for waiter in flight.waiters.values {
      waiter.resume(throwing: CancellationError())
    }
  }

  private func addWaiter(
    _ continuation: CheckedContinuation<Pipeline, Error>, id: UUID, name: String,
    load: @escaping @Sendable () async throws -> Pipeline
  ) {
    if flights[name] != nil {
      flights[name]?.waiters[id] = continuation
      return
    }
    let flightID = UUID()
    let task = Task {
      let result: Result<Pipeline, Error>
      do {
        result = .success(try await load())
      } catch {
        result = .failure(error)
      }
      finish(result, id: flightID, name: name)
    }
    flights[name] = Flight(id: flightID, task: task, waiters: [id: continuation])
  }

  private func cancelWaiter(id: UUID, name: String) {
    guard let waiter = flights[name]?.waiters.removeValue(forKey: id) else { return }
    waiter.resume(throwing: CancellationError())
    // Keep an otherwise unobserved load alive so a workflow can reuse a cancelled prewarm.
  }

  private func finish(_ result: Result<Pipeline, Error>, id: UUID, name: String) {
    guard let flight = flights[name], flight.id == id else { return }
    flights[name] = nil
    if case .success(let pipeline) = result, requestedModel == name {
      cached = (name, pipeline)
    }
    for waiter in flight.waiters.values {
      waiter.resume(with: result)
    }
  }
}
