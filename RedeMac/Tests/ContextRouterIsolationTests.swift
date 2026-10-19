import XCTest
@testable import Rede

private struct NoContextRouter: PurposeRouting {
  func route(_ context: DecisionContext) async -> PurposeDecision { .neutral(.notEligible) }
}

final class ContextRouterIsolationTests: XCTestCase {
  func testLargeRewriteContextNeverChangesFourFieldClassifierPayload() async {
    var context = AutomaticRewriteContext(text: "current draft", appBundleID: nil, appName: nil, windowTitle: nil)
    context.segments = [.init(text: String(repeating: "FULL_THREAD_ONLY ", count: 5000))]
    var resolved = context
    resolved.text = "FULL_THREAD_ONLY " + String(repeating: "thread ", count: 10_000)
    let enrichment = resolved
    context.prefetch = BoundedContextOperation { enrichment }
    let plan = PurposeRoutingPlan(router: NoContextRouter(), appName: "Mail", selection: nil,
      automaticContext: context, includesFieldText: true)
    let before = PurposeRoutingInput.render(
      DecisionContextAdapter.make(dictatedText: "Please reply to Anna", plan: plan))
    _ = await context.resolved()
    let after = PurposeRoutingInput.render(
      DecisionContextAdapter.make(dictatedText: "Please reply to Anna", plan: plan))
    XCTAssertEqual(before, "App: Mail\nSelected text: \nField text: current draft\nDictation: Please reply to Anna")
    XCTAssertEqual(after, before)
    XCTAssertFalse(after.contains("FULL_THREAD_ONLY"))
  }
}
