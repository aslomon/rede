import XCTest

@testable import Rede

final class EmailMemoryContextTests: XCTestCase {
  func testQueryIncludesSubjectAndRelevantMessageButNotSidebar() {
    var context = AutomaticRewriteContext(
      text: "", appBundleID: nil, appName: nil, windowTitle: nil)
    context.segments = [
      .init(text: "Inbox CANARY_UI 5030 messages", kind: .userInterface),
      .init(text: "Subject: Contract\nFrom: Anna\nThe revised amount is 140 euros.")
    ]
    let query = EmailMemoryQuery.make(
      dictatedText: "Please answer about the revised contract", context: context)
    XCTAssertTrue(query.contains("Contract"))
    XCTAssertTrue(query.contains("140 euros"))
    XCTAssertFalse(query.contains("CANARY_UI"))
    XCTAssertLessThanOrEqual(query.count, 1602)
  }

  func testExplicitReplySelectionSuppliesCueWhenGenericWindowIsUnavailable() {
    let selected = SelectionContext(selectedText: "Subject: Meeting\nFrom: Anna\nLatest date is the 14th",
      surroundingText: "", appBundleID: nil)
    let query = EmailMemoryQuery.make(dictatedText: "Please answer", context: nil, selection: selected)
    XCTAssertTrue(query.contains("Anna"))
    XCTAssertTrue(query.contains("14th"))
  }

  func testMemoryFromDifferentEmbeddingModelIsExcludedEvenWithIdenticalDimensions() {
    func record(_ model: String) -> EmailSemanticMemoryRecord {
      .init(
        date: Date(), modeID: "textImprover", appBundleID: nil, appName: nil, windowTitle: nil,
        rawTranscript: "raw", finalText: model, embedding: [1, 0], embeddingModel: model)
    }
    let matches = EmailMemoryRetriever.retrieve(
      queryEmbedding: [1, 0], records: [record("old"), record("current")],
      limit: 4, minScore: 0.1, embeddingModel: "current")
    XCTAssertEqual(matches.map(\.record.finalText), ["current"])
  }

  func testExistingEmailRecordEncodingKeysStayUnchanged() throws {
    let record = EmailSemanticMemoryRecord(
      date: Date(), modeID: "textImprover", appBundleID: "synthetic", appName: "Mail",
      windowTitle: "test",
      rawTranscript: "raw", finalText: "final", embedding: [1], embeddingModel: "fixture")
    let data = try JSONEncoder().encode(record)
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(
      Set(json.keys),
      Set([
        "id", "date", "modeID", "appBundleID", "appName", "windowTitle",
        "rawTranscript", "finalText", "embedding", "embeddingModel"
      ]))
  }
}
