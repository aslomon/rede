import XCTest
@testable import Rede

final class WorkflowActivityTests: XCTestCase {
  func testCancelIsAvailableOnlyWhileProcessing() {
    let recording = WorkflowActivity(phase: .running("aufnahme läuft"), isRecording: true)
    let processing = WorkflowActivity(phase: .running("wird verarbeitet"), isRecording: false)
    let awaitingVariant = WorkflowActivity(phase: .variantChoice([]), isRecording: false)

    XCTAssertEqual(recording, .recording)
    XCTAssertEqual(recording?.showsCancel, false)
    XCTAssertEqual(processing, .processing)
    XCTAssertEqual(processing?.showsCancel, true)
    XCTAssertEqual(awaitingVariant, .awaitingVariant)
    XCTAssertEqual(awaitingVariant?.showsCancel, false)
  }

  func testTerminalPhasesDoNotAppearToBeProcessing() {
    XCTAssertNil(WorkflowActivity(phase: .done("fertig"), isRecording: false))
    XCTAssertNil(WorkflowActivity(phase: .error("fehlgeschlagen"), isRecording: false))
    XCTAssertNil(WorkflowActivity(phase: .idle, isRecording: false))
  }
}
