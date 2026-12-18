import Foundation

/// Scoped to a single provider call, including any transport-level retry it performs.
enum RewriteRequestAuthorization {
  @TaskLocal static var writingExamples: [MemoryWorkAuthorization] = []

  static func check() throws {
    try Task.checkCancellation()
    guard writingExamples.allSatisfy(\.isValid) else { throw CancellationError() }
  }
}

struct PreparedRewritePrompt: Sendable {
  let text: String
  let writingExamples: [MemoryWorkAuthorization]
  var input: RewriteInput = .plain

  func rewrite(
    provider: any RewriteProvider, userText: String, temperature: Double, alternative: Bool = false
  ) async throws -> RewriteOutcome {
    try await RewriteRequestAuthorization.$writingExamples.withValue(writingExamples) {
      let systemPrompt = alternative ? RewriteVariantBuilder.secondVariantPrompt(text) : text
      try RewriteRequestAuthorization.check()
      do {
        let outcome = try await provider.rewrite(
          systemPrompt: systemPrompt, userText: input.render(userText), temperature: temperature)
        try RewriteRequestAuthorization.check()
        return outcome
      } catch {
        try RewriteRequestAuthorization.check()
        throw error
      }
    }
  }
}
