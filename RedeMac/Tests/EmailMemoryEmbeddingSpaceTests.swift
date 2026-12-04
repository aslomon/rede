import XCTest

@testable import Rede

final class EmailMemoryEmbeddingSpaceTests: XCTestCase {
  func testNomicPrefixesCurrentInputAndPreservesLegacyQuery() {
    let model = LlamaCppEmbeddingProvider.defaultModelID
    let current = EmailMemoryEmbeddingSpace.currentVersion(for: model)
    XCTAssertNotNil(current)
    XCTAssertEqual(
      EmailMemoryEmbeddingSpace.document(" draft ", version: current), "search_document: draft")
    XCTAssertEqual(
      EmailMemoryEmbeddingSpace.query(" query ", version: current), "search_query: query")
    XCTAssertEqual(EmailMemoryEmbeddingSpace.query(" query ", version: nil), "query")
    XCTAssertNil(EmailMemoryEmbeddingSpace.currentVersion(for: "unknown-model"))
  }

  func testRetrievalNeverComparesAcrossVersionsOrDimensions() {
    let legacy = record(text: "legacy", version: nil)
    let current = record(text: "current", version: "nomic-search-v1")
    let unknown = record(text: "unknown", version: "unknown")
    let wrongDimension = record(text: "wrong dimension", version: "nomic-search-v1", embedding: [1])
    let records = [legacy, current, unknown, wrongDimension]
    let modernMatches = EmailMemoryRetriever.retrieve(
      queryEmbedding: [1, 0], records: records, limit: 5, minScore: 0,
      embeddingModel: "fixture", embeddingVersion: "nomic-search-v1")
    let legacyMatches = EmailMemoryRetriever.retrieve(
      queryEmbedding: [1, 0], records: records, limit: 5, minScore: 0, embeddingModel: "fixture")
    XCTAssertEqual(modernMatches.map(\.record.finalText), ["current"])
    XCTAssertEqual(legacyMatches.map(\.record.finalText), ["legacy"])
  }

  func testNomicLookupFallsBackToAnUnprefixedQueryForLegacyExamples() async {
    let model = LlamaCppEmbeddingProvider.defaultModelID
    let current = record(
      text: "unrelated", version: EmailMemoryEmbeddingSpace.currentVersion(for: model),
      embedding: [0, 1], model: model)
    let legacy = record(text: "related", version: nil, model: model)
    let inputs = CapturedEmbeddingInputs()
    let matches = await EmailMemoryLookup.search(
      "draft", records: [current, legacy], modelID: model, level: .medium,
      authorization: MemoryWorkAuthorization()
    ) { await inputs.embed($0) }
    let queries = await inputs.values
    XCTAssertEqual(queries, ["search_query: draft", "draft"])
    XCTAssertEqual(matches.map(\.record.finalText), ["related"])
  }

  func testLegacyRecordDecodesWithoutVersion() throws {
    let legacy = record(text: "legacy", version: nil)
    let encoded = try JSONEncoder().encode(legacy)
    let fields = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
    XCTAssertNil(fields?["embeddingVersion"])
    XCTAssertEqual(try JSONDecoder().decode(EmailSemanticMemoryRecord.self, from: encoded), legacy)
  }

  private func record(
    text: String, version: String?, embedding: [Double] = [1, 0], model: String = "fixture"
  )
    -> EmailSemanticMemoryRecord {
    .init(
      date: Date(), modeID: "textImprover", appBundleID: nil, appName: nil, windowTitle: nil,
      rawTranscript: text, finalText: text, embedding: embedding, embeddingModel: model,
      embeddingVersion: version)
  }
}

private actor CapturedEmbeddingInputs {
  private(set) var values: [String] = []

  func embed(_ input: String) -> [Double] {
    values.append(input)
    return [1, 0]
  }
}
