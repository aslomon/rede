import AppKit
import XCTest

@testable import Rede

@MainActor
final class DictationClipboardTests: XCTestCase {
  func testPasteReadsFinalOutputAndKeepsItAvailable() async throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.setString("previous clipboard", forType: .string)
    let clipboard = DictationClipboard(pasteboard: pasteboard)
    let changeCount = try XCTUnwrap(clipboard.copy("Final dictation"))
    var pastedText: String?

    XCTAssertTrue(clipboard.paste(ifUnchanged: changeCount) {
      pastedText = pasteboard.string(forType: .string)
      return true
    })
    try await Task.sleep(for: .seconds(1))

    XCTAssertEqual(pastedText, "Final dictation")
    XCTAssertEqual(pasteboard.string(forType: .string), "Final dictation")
    XCTAssertTrue(pasteboard.types?.contains(ArchiveClipboard.concealedType) == true)
  }

  func testCopyWithoutPasteKeepsFallbackAvailable() {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let clipboard = DictationClipboard(pasteboard: pasteboard)

    clipboard.copy("Manual paste fallback")

    XCTAssertEqual(pasteboard.string(forType: .string), "Manual paste fallback")
  }

  func testLaterUserCopyIsNeverReplacedByDelayedRestore() async throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let clipboard = DictationClipboard(pasteboard: pasteboard)
    let firstChange = clipboard.copy("First dictation")
    XCTAssertTrue(clipboard.paste(ifUnchanged: firstChange) { true })
    let secondChange = clipboard.copy("Second dictation")
    XCTAssertTrue(clipboard.paste(ifUnchanged: secondChange) { true })
    pasteboard.clearContents()
    pasteboard.setString("User copied something else", forType: .string)
    try await Task.sleep(for: .seconds(1))

    XCTAssertEqual(pasteboard.string(forType: .string), "User copied something else")
  }

  func testDelayedPasteDoesNotSendWhenClipboardChanges() throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let clipboard = DictationClipboard(pasteboard: pasteboard)
    let changeCount = try XCTUnwrap(clipboard.copy("Dictation"))
    pasteboard.clearContents()
    pasteboard.setString("User copy", forType: .string)

    XCTAssertFalse(clipboard.paste(ifUnchanged: changeCount) {
      XCTFail("Must not send Cmd+V for the new clipboard")
      return true
    })
    XCTAssertNil(clipboard.copy(""))
    XCTAssertFalse(clipboard.paste(ifUnchanged: nil) {
      XCTFail("Must not send Cmd+V when the dictation was never copied")
      return true
    })
    XCTAssertEqual(pasteboard.string(forType: .string), "User copy")
  }

  func testDelayedDeliveryDecisionRequiresTheSameRunAndOutput() {
    let workflow = NSObject()
    let laterWorkflow = NSObject()
    let generation = UUID()
    let authorization = PasteAttemptAuthorization(
      workflowID: ObjectIdentifier(workflow), generation: generation, clipboardChangeCount: 20)
    XCTAssertEqual(authorization.validate(workflowID: ObjectIdentifier(workflow), generation: generation,
      attemptID: authorization.id, clipboardChangeCount: 20), .authorized)
    XCTAssertEqual(authorization.validate(workflowID: ObjectIdentifier(workflow), generation: generation,
      attemptID: authorization.id, clipboardChangeCount: 21), .clipboardChanged)
    XCTAssertEqual(authorization.validate(workflowID: ObjectIdentifier(workflow), generation: UUID(),
      attemptID: authorization.id, clipboardChangeCount: 21), .obsolete)
    XCTAssertEqual(authorization.validate(workflowID: ObjectIdentifier(laterWorkflow), generation: generation,
      attemptID: authorization.id, clipboardChangeCount: 20), .obsolete)
    XCTAssertEqual(authorization.validate(workflowID: ObjectIdentifier(workflow), generation: generation,
      attemptID: UUID(), clipboardChangeCount: 20), .obsolete)
    XCTAssertEqual(authorization.validate(workflowID: nil, generation: generation,
      attemptID: authorization.id, clipboardChangeCount: 20), .obsolete)
  }
}
