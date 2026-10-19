import XCTest
@testable import Rede

final class MemoryRouteTests: XCTestCase {
  func testMailFactsNeverRouteIntoPromptCodeOrOtherApps() {
    for destination in [DestinationKind.prompt, .code, .chat, .document, .other] {
      for secure in [false, true] {
        XCTAssertEqual(MemoryRoute.allowed(destination: destination, liveMailBound: true, secureLocal: secure),
          [.vocabulary, .writingExamples])
      }
    }
    let emailSources = MemoryRoute.allowed(destination: .email, liveMailBound: false, secureLocal: true)
    XCTAssertTrue(emailSources.contains(.mailThreads))
    XCTAssertEqual(MemoryRoute.destination(slot: .textImprover, category: .code), .code)
    XCTAssertEqual(MemoryRoute.destination(slot: .dampfAblassen, category: .email), .prompt)
  }

  func testPromptExamplesExcludeHistoricalEmailsEvenWhenSameEmbeddingModel() {
    let email = record(mode: "textImprover", text: "PRIVATE MAIL FACT")
    let prompt = record(mode: "dampfAblassen", text: "Prompt writing example")
    let custom = record(mode: "custom-prompt", text: "Custom prompt example")
    var config = ModeConfig.default(for: .dampfAblassen)
    config.modeID = "custom-prompt"
    let selected = MemoryRoute.writingExamples([email, prompt, custom], destination: .prompt,
      modeConfigs: [config.id: config])
    XCTAssertEqual(selected.map(\.finalText), [prompt.finalText, custom.finalText])
    XCTAssertFalse(selected.contains(email))
    XCTAssertEqual(MemoryRoute.writingExamples([email], destination: .chat, modeConfigs: [:]), [email])
  }

  func testPromptAndCodePromptsCannotReceiveRawMailFactsThroughAXOrStoredSegments() {
    var rewrite = ModeConfig.default(for: .dampfAblassen).rewrite
    rewrite.useAutomaticFieldContext = true
    for destination in [DestinationKind.prompt, .code] {
      var context = AutomaticRewriteContext(text: "CURRENT CODE", appBundleID: "editor", appName: nil, windowTitle: nil)
      context.segments = [.init(text: "CURRENT CODE"),
        .init(text: "PRIVATE MAIL CANARY", provenance: .storedMail)]
      let safe = MemoryRoute.filteredContext(context, destination: destination)
      let prompt = LLMService.rewriteSystemPrompt(rewrite, customTerms: [], selection: nil, automaticContext: safe)
      XCTAssertTrue(prompt.contains("CURRENT CODE"))
      XCTAssertFalse(prompt.contains("PRIVATE MAIL CANARY"))
      context.appBundleID = "com.apple.mail"
      context.text = "PRIVATE MAIL CANARY"
      XCTAssertNil(MemoryRoute.filteredContext(context, destination: destination))
    }
  }

  private func record(mode: String, text: String) -> EmailSemanticMemoryRecord {
    .init(date: .now, modeID: mode, appBundleID: nil, appName: nil, windowTitle: nil,
      rawTranscript: "synthetic", finalText: text, embedding: [1, 0], embeddingModel: "same")
  }
}
