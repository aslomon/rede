import XCTest

@testable import Rede

private struct SyntheticContextNodes: AccessibleContextNodeSource {
  let nodes: [Int: AccessibleContextNode]
  func read(_ id: Int) -> AccessibleContextNode? { nodes[id] }
}

final class AccessibleContextTraversalTests: XCTestCase {
  func testContentWinsOverLargeSidebarAndSecureTextNeverAppears() {
    let source = SyntheticContextNodes(nodes: [
      0: .init(id: 0, children: [1, 2, 3]),
      1: .init(id: 1, text: "CANARY_SIDEBAR", kind: .userInterface),
      2: .init(id: 2, text: "From: Anna\nSubject: Meeting\nLatest date 14th", isContentRegion: true),
      3: .init(id: 3, text: "CANARY_PASSWORD", secure: true)
    ])
    let result = AccessibleContextTraversal.capture(source: source, root: 0)
    XCTAssertEqual(result.coverage.secureSkipped, 1)
    XCTAssertFalse(result.segments.map(\.text).joined().contains("CANARY_PASSWORD"))
    XCTAssertTrue(result.segments.contains { $0.kind == .content && $0.text.contains("14th") })
    XCTAssertEqual(result.coverage.status, .partial)
  }

  func testUnrelatedInboxRowsAndBrowserChromeNeverReachPackOrMemoryQuery() {
    let source = SyntheticContextNodes(nodes: [
      0: .init(id: 0, text: "UNSCOPED_WINDOW_CANARY", children: [1, 3, 4]),
      1: .init(id: 1, children: [2], kind: .userInterface),
      2: .init(id: 2, text: "OTHER_INBOX_SECRET_CANARY"),
      3: .init(id: 3, text: "Subject: Meeting\nLatest date 14th", isContentRegion: true),
      4: .init(id: 4, text: "BROWSER_URL_CANARY", kind: .userInterface)
    ])
    let result = AccessibleContextTraversal.capture(source: source, root: 0)
    let text = result.segments.map(\.text).joined(separator: "\n")
    let pack = RewriteContextAssembler.assemble(
      text: text, dictatedText: "reply", budget: .cloud(), basePrompt: "")
    var context = AutomaticRewriteContext(text: text, appBundleID: nil, appName: nil, windowTitle: nil)
    context.segments = result.segments
    let query = EmailMemoryQuery.make(dictatedText: "reply", context: context)
    XCTAssertFalse(pack.text.contains("CANARY"))
    XCTAssertFalse(query.contains("CANARY"))
    XCTAssertTrue(pack.text.contains("14th"))
    XCTAssertEqual(result.coverage.status, .partial)
    XCTAssertEqual(result.coverage.excludedInterfaceNodes, 2)
  }

  func testNodeDepthAndDeadlineCapsAreReportedHonestly() {
    let source = SyntheticContextNodes(nodes: [
      0: .init(id: 0, text: "root", children: [1], isContentRegion: true),
      1: .init(id: 1, text: "child", children: [2]), 2: .init(id: 2, text: "grandchild")
    ])
    XCTAssertTrue(
      AccessibleContextTraversal.capture(source: source, root: 0, maxNodes: 1).coverage.hitNodeCap)
    XCTAssertTrue(
      AccessibleContextTraversal.capture(source: source, root: 0, maxDepth: 0).coverage.hitDepthCap)
    XCTAssertTrue(
      AccessibleContextTraversal.capture(source: source, root: 0, duration: .zero).coverage
        .hitDeadline)
  }

  func testExhaustedAccessibleWindowIsNotClaimedAsFullEmailThread() {
    let result = AccessibleContextTraversal.capture(
      source: SyntheticContextNodes(nodes: [
        0: .init(id: 0, text: "accessible message", isContentRegion: true)
      ]), root: 0)
    XCTAssertEqual(result.coverage.source, .windowAX)
    XCTAssertEqual(result.coverage.status, .complete)
    XCTAssertTrue(result.coverage.traversalFinished)
  }
}
