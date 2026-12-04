import XCTest

@testable import Rede

@MainActor
final class WorkflowProcessingWatchdogTests: XCTestCase {
  func testExpiryRunsWithoutWaitingForProcessing() async {
    let watchdog = WorkflowProcessingWatchdog(timeout: .milliseconds(5))
    let expired = expectation(description: "Processing deadline expired")

    watchdog.start { expired.fulfill() }

    await fulfillment(of: [expired], timeout: 1)
  }

  func testRepeatedStartKeepsTheOriginalProcessingDeadline() async {
    let watchdog = WorkflowProcessingWatchdog(timeout: .milliseconds(5))
    let expired = expectation(description: "Original processing deadline expired")

    watchdog.start { expired.fulfill() }
    watchdog.start { XCTFail("Changing the processing stage replaced its deadline") }

    await fulfillment(of: [expired], timeout: 1)
  }

  func testCancelledDeadlineCannotExpireDuringTheNextWorkflow() async {
    let watchdog = WorkflowProcessingWatchdog(timeout: .milliseconds(5))
    let expired = expectation(description: "Replacement processing deadline expired")

    watchdog.start { XCTFail("A cancelled deadline expired") }
    watchdog.cancel()
    watchdog.start { expired.fulfill() }

    await fulfillment(of: [expired], timeout: 1)
  }
}
