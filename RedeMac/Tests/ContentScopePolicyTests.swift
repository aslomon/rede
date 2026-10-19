import XCTest
@testable import Rede

final class ContentScopePolicyTests: XCTestCase {
  func testFocusedOrdinaryEditableFieldsAreContentButUnknownFieldsStayUnread() {
    XCTAssertEqual(ContentScopePolicy.classify(.init(role: "AXTextArea", focused: true)), .content)
    XCTAssertEqual(ContentScopePolicy.classify(.init(role: "AXTextField", editable: true, focused: true)), .content)
    XCTAssertEqual(ContentScopePolicy.classify(.init(role: "AXTextField", focused: true)), .unknown)
    XCTAssertEqual(ContentScopePolicy.classify(.init(role: "AXGroup", domClasses: ["contenteditable"],
      editable: true, focused: true)), .content)
  }

  func testSecureSearchAddressAndNavigationAreRejectedBeforeAnyTextRead() {
    for facts in [
      AXNodeFacts(role: "AXTextField", subrole: "AXSecureTextField", editable: true, focused: true),
      AXNodeFacts(role: "AXTextField", subrole: "AXSearchField", editable: true, focused: true),
      AXNodeFacts(role: "AXTextField", identifier: "addressBar", editable: true, focused: true),
      AXNodeFacts(role: "AXTextArea", focused: true, ancestorRoles: ["AXToolbar"]),
      AXNodeFacts(role: "AXStaticText", ancestorRoles: ["AXNavigation"], insideContentRegion: true),
      AXNodeFacts(role: "AXStaticText", domClasses: ["sidebar"], insideContentRegion: true)
    ] { XCTAssertEqual(ContentScopePolicy.classify(facts), .interface) }
  }

  func testDocumentContentNeedsPositiveScopeAndNeverReadsWholeWebArea() {
    XCTAssertEqual(ContentScopePolicy.classify(.init(role: "AXStaticText")), .unknown)
    XCTAssertEqual(ContentScopePolicy.classify(.init(role: "AXStaticText", insideContentRegion: true)), .content)
    XCTAssertEqual(ContentScopePolicy.classify(.init(role: "AXWebArea", insideContentRegion: true)), .unknown)
    for role in ["AXDocument", "AXDocumentText", "AXArticle", "AXDialog"] {
      XCTAssertTrue(ContentScopePolicy.isRegion(.init(role: role)))
    }
    XCTAssertFalse(ContentScopePolicy.isRegion(.init(role: "AXWebArea")))
  }

  func testAdapterUsesOnlyNearestRegionContainingFocusAndMarksSiblingAmbiguity() {
    let selected = ContextAdapterRegistry.select(
      focused: .init(role: "AXTextArea", focused: true),
      ancestors: [.init(role: "AXGroup"), .init(role: "AXArticle"), .init(role: "AXWebArea")],
      siblingRegions: 2)
    XCTAssertEqual(selected.kind, .editableText)
    XCTAssertEqual(selected.regionAncestorIndex, 1)
    XCTAssertTrue(selected.ambiguousRegions)
    let rejected = ContextAdapterRegistry.select(
      focused: .init(role: "AXTextArea", focused: true),
      ancestors: [.init(role: "AXArticle"), .init(role: "AXList")])
    XCTAssertEqual(rejected.kind, .selectionOnly)
    XCTAssertNil(rejected.regionAncestorIndex)
  }

  func testNavigationAncestorIdentifierRevokesEditableClaim() {
    for ancestor in [AXNodeFacts(role: "AXGroup", identifier: "addressBar"),
      AXNodeFacts(role: "AXGroup", roleDescription: "navigation sidebar")] {
      let result = ContextAdapterRegistry.select(
        focused: .init(role: "AXTextField", editable: true, focused: true), ancestors: [ancestor])
      XCTAssertEqual(result.kind, .selectionOnly)
    }
  }

  func testReadOnlyNativeAndElectronDocumentsAreScopedWithoutEnablingAXManually() {
    for region in [AXNodeFacts(role: "AXDocumentText"), AXNodeFacts(role: "AXGroup", domClasses: ["article"])] {
      let selected = ContextAdapterRegistry.select(
        focused: .init(role: "AXStaticText", focused: true), ancestors: [region])
      XCTAssertEqual(selected.kind, .documentRegion)
      XCTAssertEqual(selected.regionAncestorIndex, 0)
    }
  }
}
