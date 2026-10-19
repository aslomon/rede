import XCTest

@testable import Rede

@MainActor
final class ContextCaptureRegressionTests: XCTestCase {
  func testGenericAutomaticSourceRejectsBrowserAddressAndSearchFields() {
    XCTAssertTrue(SelectionContextService.isAutomaticContentRole("AXTextArea"))
    XCTAssertFalse(SelectionContextService.isAutomaticContentRole("AXTextField"))
    XCTAssertFalse(SelectionContextService.isAutomaticContentRole("AXWebArea"))
    XCTAssertFalse(SelectionContextService.isAutomaticContentRole("AXToolbar"))
  }

  func testBroaderWindowContainingDraftKeepsSubjectAndEarlierMessage() {
    let context = SelectionContextService.automaticWindowContext(
      focusedFieldText: "I can attend", selectedRange: nil,
      windowText: "Subject: Meeting\nI can attend\nFrom: Anna\nThe meeting is on the 14th.",
      maxChars: 80_000)
    XCTAssertTrue(context.contains("Subject: Meeting"))
    XCTAssertTrue(context.contains("The meeting is on the 14th."))
    XCTAssertEqual(context.components(separatedBy: "I can attend").count, 2)
  }

  func testWhitespaceAndCaseDuplicatesRemainSingleWithoutLosingOtherText() {
    let context = SelectionContextService.automaticWindowContext(
      focusedFieldText: "I CAN  attend", selectedRange: nil,
      windowText: "Subject: Meeting\nI can attend\nLatest date: 14th", maxChars: 80_000)
    XCTAssertTrue(context.contains("Subject: Meeting"))
    XCTAssertTrue(context.contains("Latest date: 14th"))
    XCTAssertEqual(context.lowercased().components(separatedBy: "attend").count, 2)
  }
}
