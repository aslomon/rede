import Foundation

/// Revalidates installed assets after an app/OS change. This path cannot reach asset downloaders.
enum LocalASROfflineVerification {
  static func verify(
    engine: any LocalASREngine, configuration: LocalASRConfiguration,
    timeout: Duration = .seconds(8)
  ) async throws {
    try Task.checkCancellation()
    let operation = BoundedContextOperation<Result<Void, LocalASRFailure>> {
      let state = await engine.readiness(configuration)
      if state.canTranscribe { return .success(()) }
      guard state.state == .notVerified else {
        return .failure(state.state == .needsDownload ? .assetsMissing : .unsupported)
      }
      do {
        try Task.checkCancellation()
        try await engine.prepare(configuration)
        try Task.checkCancellation()
        return await engine.readiness(configuration).canTranscribe ? .success(()) : .failure(.notVerified)
      } catch is CancellationError { return .failure(.cancelled) } catch {
        return .failure(error as? LocalASRFailure ?? .engineFailed)
      }
    }
    defer { operation.cancel() }
    guard let result = await operation.value(timeout: timeout) else {
      try Task.checkCancellation()
      throw LocalASRFailure.timeout
    }
    try Task.checkCancellation()
    if case .failure(.cancelled) = result { throw CancellationError() }
    try result.get()
  }
}
