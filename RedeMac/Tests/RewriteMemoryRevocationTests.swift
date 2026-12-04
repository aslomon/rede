import XCTest

@testable import Rede

final class RewriteMemoryRevocationTests: XCTestCase {
  func testRemoteModelFallbackCannotResendARevokedExample() async throws {
    let log = MemoryRewriteCallLog()
    let authorization = MemoryWorkAuthorization()
    let provider = OpenAIRewriteProvider(
      modelID: "gpt-6-luna", apiKey: "fixture", transport: { request in
        await log.append(String(decoding: request.httpBody ?? Data(), as: UTF8.self))
        authorization.revoke()
        let response = try XCTUnwrap(HTTPURLResponse(
          url: XCTUnwrap(request.url), statusCode: 404, httpVersion: nil, headerFields: nil))
        return (Data("{}".utf8), response)
      })
    do {
      _ = try await rewrite(provider: provider, authorization: authorization, backend: .remote)
      XCTFail("Expected revoked writing-example authorization to cancel the rewrite")
    } catch is CancellationError {}
    let requests = await log.requests
    XCTAssertEqual(requests.count, 1)
    XCTAssertTrue(requests.first?.contains("PRIVATE-EXAMPLE-CANARY") == true)
  }

  func testSequentialLocalVariantCannotReuseARevokedExample() async throws {
    let log = MemoryRewriteCallLog()
    let authorization = MemoryWorkAuthorization()
    let provider = RevokingMemoryRewriteProvider(log: log, authorization: authorization)
    do {
      _ = try await rewrite(
        provider: provider, authorization: authorization, backend: .local, showTwoVariants: true)
      XCTFail("Expected revoked writing example to cancel the optional variant")
    } catch is CancellationError {}
    let requests = await log.requests
    XCTAssertEqual(requests.count, 1)
    XCTAssertTrue(requests.first?.contains("PRIVATE-EXAMPLE-CANARY") == true)
  }

  func testExamplesExcludedFromThePromptDoNotCancelTheRewrite() async throws {
    let log = MemoryRewriteCallLog()
    let authorization = MemoryWorkAuthorization()
    let provider = RevokingMemoryRewriteProvider(log: log, authorization: authorization)
    _ = try await rewrite(
      provider: provider, authorization: authorization, backend: .local,
      showTwoVariants: true, budget: .cloud(characterLimit: 50))
    let requests = await log.requests
    XCTAssertEqual(requests.count, 2)
    XCTAssertFalse(requests.contains { $0.contains("PRIVATE-EXAMPLE-CANARY") })
  }

  private func rewrite(
    provider: any RewriteProvider, authorization: MemoryWorkAuthorization,
    backend: TranscriptionBackend, showTwoVariants: Bool = false,
    budget: RewriteContextBudget = .cloud()
  ) async throws -> WorkflowRewriteProcessingResult {
    let record = EmailSemanticMemoryRecord(
      date: Date(), modeID: "textImprover", appBundleID: nil, appName: nil, windowTitle: nil,
      rawTranscript: "raw example", finalText: "PRIVATE-EXAMPLE-CANARY", embedding: [1, 0],
      embeddingModel: "fixture")
    return try await WorkflowRewriteProcessor.textImprovementResult(
      cleanedRawText: "draft email", recordingDuration: 1, mode: .textImprover, backend: backend,
      rewrite: RewriteConfig(systemPrompt: "rewrite", showTwoVariants: showTwoVariants),
      provider: provider, rewriteTerms: [], selection: nil, automaticContext: nil, memoryContext: nil,
      userIdentity: nil, emailMemoryLevel: .medium, emailMemoryLoader: nil, contextBudget: budget,
      emailMemoryMatches: [.init(record: record, score: 1, authorization: authorization)])
  }
}

private actor MemoryRewriteCallLog {
  private(set) var requests: [String] = []
  func append(_ request: String) { requests.append(request) }
}

private struct RevokingMemoryRewriteProvider: RewriteProvider {
  let log: MemoryRewriteCallLog
  let authorization: MemoryWorkAuthorization

  func rewrite(systemPrompt: String, userText: String, temperature: Double) async throws
    -> RewriteOutcome {
    await log.append(systemPrompt)
    authorization.revoke()
    return .init(text: "draft", usedModelID: nil, requestedModelID: nil)
  }
}
