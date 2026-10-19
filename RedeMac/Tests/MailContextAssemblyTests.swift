import XCTest
@testable import Rede

final class MailContextAssemblyTests: XCTestCase {
  func testTwoHundredMailMessagesDoNotChangeClassifierBytes() {
    let initial = AutomaticRewriteContext(text: "SMALL FIELD", appBundleID: "com.apple.mail",
      appName: "Mail", windowTitle: nil)
    let messages = (0..<200).map { message(id: "id\($0)@test", text: "THREAD BODY \($0)") }
    let snapshot = MailThreadSnapshot(subjectNormalized: "Synthetic", messages: messages, storedAncestors: [],
      seedMessageIDs: [messages[0].messageID], componentIDs: messages.map(\.messageID),
      coverage: .init(binding: .viewerSelected, completeness: .closedSet, automation: .granted), capturedAt: .now)
    let expanded = MailContextAssembly.applying(snapshot, to: initial)
    let small = DecisionContext(dictatedText: "answer", selectedText: nil, appName: "Mail", fieldText: initial.text)
    let large = DecisionContext(dictatedText: "answer", selectedText: nil, appName: "Mail", fieldText: expanded.text)
    XCTAssertEqual(PurposeRoutingInput.render(small), PurposeRoutingInput.render(large))
    XCTAssertEqual(expanded.segments.count, 200)
    XCTAssertEqual(expanded.mailThread?.messages.count, 200)
  }

  func testStoredHistoryGetsOnlyRemainingBudgetAfterLiveFacts() {
    var rewrite = RewriteConfig(systemPrompt: "system")
    rewrite.useAutomaticFieldContext = true
    var context = AutomaticRewriteContext(text: "", appBundleID: nil, appName: nil, windowTitle: nil)
    context.segments = [.init(text: "From: Current\nDate: 2026-10-19\nCURRENT FACT 14 November", provenance: .liveMail),
      .init(text: String(repeating: "From: Old\nDate: 2027-01-01\nOLD FACT 25 December\n\n", count: 1000),
        provenance: .storedMail)]
    let budget = RewriteContextBudget.local(contextTokenLimit: 4096, reservedOutputTokens: 384)
    let prompt = LLMService.rewriteSystemPrompt(rewrite, customTerms: [], selection: nil,
      automaticContext: context, dictatedText: "reply", contextBudget: budget, forActualRewrite: true)
    XCTAssertTrue(prompt.contains("CURRENT FACT 14 November"))
    XCTAssertLessThanOrEqual(prompt.utf8.count, budget.availableCharacters(basePrompt: "", dictatedText: "reply"))
  }

  func testCancelledStoredLookupCannotAppendLateMailData() async {
    var context = AutomaticRewriteContext(text: "small", appBundleID: nil, appName: nil, windowTitle: nil)
    context.storedMailLookup = { _, _ in
      await withCheckedContinuation { continuation in
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) {
          continuation.resume(returning: [.init(text: "LATE MAIL", provenance: .storedMail)])
        }
      }
    }
    let task = Task { await context.addingStoredMail(dictatedText: "reply") }
    try? await Task.sleep(for: .milliseconds(5))
    let started = ContinuousClock.now
    task.cancel()
    let result = await task.value
    XCTAssertFalse(result.segments.contains { $0.text == "LATE MAIL" })
    XCTAssertLessThan(started.duration(to: .now), .milliseconds(100))
  }

  func testPendingMailDoesNotDiscardAlreadyResolvedGenericDocument() async {
    var initial = AutomaticRewriteContext(text: "small", appBundleID: nil, appName: nil, windowTitle: nil)
    initial.prefetch = BoundedContextOperation {
      .init(text: "GENERIC DOCUMENT FACT", appBundleID: nil, appName: nil, windowTitle: nil)
    }
    initial.mailPrefetch = BoundedContextOperation {
      await withCheckedContinuation { continuation in
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
          continuation.resume(returning: AutomaticRewriteContext(
            text: "LATE MAIL", appBundleID: nil, appName: nil, windowTitle: nil))
        }
      }
    }
    let started = ContinuousClock.now
    let result = await initial.resolved()
    XCTAssertEqual(result.text, "GENERIC DOCUMENT FACT")
    XCTAssertLessThan(started.duration(to: .now), .milliseconds(350))
  }

  func testCompletedMailFallbackDoesNotDiscardExpandedGenericDocumentOrCoverage() async {
    let stageA = AutomaticRewriteContext(text: "small", appBundleID: nil, appName: nil, windowTitle: nil)
    var initial = stageA
    var expanded = stageA
    expanded.text = String(repeating: "GENERIC DOCUMENT FACT ", count: 5000)
    expanded.coverage = ContextCoverage(source: .scopedDocument, charsRead: expanded.text.count,
      charsKept: expanded.text.count, traversalFinished: true)
    let expected = expanded
    initial.prefetch = BoundedContextOperation { expected }
    let completedFallback = BoundedContextOperation { stageA }
    initial.mailPrefetch = completedFallback
    // Ensure this exercises an already completed fallback, rather than the pending-capture path.
    let fallback = await completedFallback.value(timeout: .seconds(1))
    XCTAssertEqual(fallback?.text, "small")

    let result = await initial.resolved()
    XCTAssertTrue(result.text == expected.text)
    XCTAssertEqual(result.coverage, expected.coverage)
  }

  private func message(id: String, text: String) -> MailMessageRecord {
    .init(messageID: id, references: [], inReplyTo: nil, subject: "Synthetic", sender: "anna@example.test",
      recipients: [], dateSent: .now, dateReceived: nil, mailboxName: nil, text: text, textTruncated: false,
      contentHash: MailMessageRecord.contentHash(subject: "Synthetic", sender: "anna@example.test", text: text),
      capturedAt: .now, provenance: .viewerSelected)
  }
}
