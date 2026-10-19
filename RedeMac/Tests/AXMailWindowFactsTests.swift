import XCTest
@testable import Rede

final class AXMailWindowFactsTests: XCTestCase {
  func testComposeNeedsRecipientsAndActualQuotedTextBeforeAnyConnectorCapture() {
    XCTAssertEqual(AXMailWindowFacts.compose(title: "Reply", recipients: [], quote: "quoted parent").kind, .other)
    XCTAssertEqual(AXMailWindowFacts.compose(title: "Reply", recipients: ["anna@example.test"], quote: "").kind, .other)
    let facts = AXMailWindowFacts.compose(title: "Reply", recipients: ["anna@example.test"], quote: "quoted parent")
    XCTAssertEqual(facts.kind, .compose)
    XCTAssertEqual(facts.composeRecipients, ["anna@example.test"])
    XCTAssertEqual(facts.composeQuote, "quoted parent")
  }

  func testExplicitRecipientIdentifierAllowsOtherwiseExcludedComboBox() {
    let metadata = AXNodeFacts(role: "AXComboBox")
    XCTAssertEqual(ContentScopePolicy.classify(metadata), .interface)
    for identifier in ["To", "cc", "An", "Kopie", "ToRecipients", "ccRecipients"] {
      let recipient = AXMailWindowFacts.recipientControlFacts(metadata, identifier: identifier)
      XCTAssertEqual(recipient?.role, "AXTextField")
      XCTAssertEqual(recipient?.identifier, identifier)
    }
    XCTAssertNotNil(AXMailWindowFacts.recipientControlFacts(.init(role: "AXTextField"), identifier: "To"))
    XCTAssertNotNil(AXMailWindowFacts.recipientControlFacts(.init(role: "AXTextArea"), identifier: "Cc"))
  }

  func testRecipientGateRejectsUnrelatedOrProtectedControlsBeforeAnyValueRead() {
    XCTAssertNil(AXMailWindowFacts.recipientControlFacts(.init(role: "AXComboBox"), identifier: "Subject"))
    XCTAssertNil(AXMailWindowFacts.recipientControlFacts(.init(role: "AXComboBox"), identifier: ""))
    XCTAssertNil(AXMailWindowFacts.recipientControlFacts(.init(role: "AXStaticText"), identifier: "To"))
    XCTAssertNil(AXMailWindowFacts.recipientControlFacts(
      .init(role: "AXComboBox", subrole: "AXSecureTextField"), identifier: "To"))
    XCTAssertNil(AXMailWindowFacts.recipientControlFacts(
      .init(role: "AXComboBox", subrole: "AXSearchField"), identifier: "Cc"))
    XCTAssertNil(AXMailWindowFacts.recipientControlFacts(
      .init(role: "AXTextField", ancestorRoles: ["navigation"]), identifier: "To"))
  }
}
