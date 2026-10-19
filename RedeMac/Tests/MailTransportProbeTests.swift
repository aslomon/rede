import XCTest

@testable import Rede

/// Runs the real `NSAppleScriptMailTransport` against a pure-local probe script: its handlers
/// only echo, sleep or raise errors inside this process. No application is addressed, no Apple
/// event leaves the test process, and Mail is never involved.
final class MailTransportProbeTests: XCTestCase {

  private static let probe = #"""
    on viewerstate(args)
        return {"echo", item 1 of args, count of args, item 2 of args}
    end viewerstate

    on headersbatch(args)
        return {{"a", 1}, {missing value, true, false}, (current date), {}}
    end headersbatch

    on bodiesbatch(args)
        delay 0.6
        return {{"slow", "done"}}
    end bodiesbatch

    on outgoingmeta(args)
        error "canary-subject-must-not-leak" number -1743
    end outgoingmeta

    on viewerindex(args)
        error "canary-body-must-not-leak" number -77
    end viewerindex
    """#

  private func makeTransport(
    running: (@Sendable () -> Bool)? = nil, onExecute: (@Sendable () -> Void)? = nil
  ) -> NSAppleScriptMailTransport {
    NSAppleScriptMailTransport(source: Self.probe, isTargetRunning: running, onExecute: onExecute)
  }

  /// The in-flight permit is process-wide: a slow probe call that an earlier test abandoned would
  /// make the first call of the next test report `busy`.
  override func setUp() async throws {
    try await Self.waitForIdleTransports()
  }

  private static func waitForIdleTransports() async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    while NSAppleScriptMailTransport.isAnyCallInFlight && ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }
  }

  func testArgumentsTravelAsDataAndRepliesDecodeToPlainValues() async throws {
    let hostile = "Ünï \"quoted\" \\ backslash\nnewline `tick` end tell -- comment"
    let reply = try await makeTransport().run(
      .viewerState, args: [hostile, "second"], deadline: .seconds(2))

    XCTAssertEqual(reply, .list([.text("echo"), .text(hostile), .integer(2), .text("second")]))
  }

  func testAllReplyTypesDecode() async throws {
    let reply = try await makeTransport().run(.headersBatch, args: [], deadline: .seconds(2))

    guard case .list(let items) = reply, items.count == 4 else { return XCTFail("shape: \(reply)") }
    XCTAssertEqual(items[0], .list([.text("a"), .integer(1)]))
    XCTAssertEqual(items[1], .list([.missing, .bool(true), .bool(false)]))
    let date = try XCTUnwrap(items[2].asDate)
    XCTAssertLessThan(abs(date.timeIntervalSinceNow), 5)
    XCTAssertEqual(items[3], .list([]))
  }

  func testExecutionHappensOffTheMainThreadOnOneQueue() async throws {
    let seen = ThreadLog()
    let transport = makeTransport(onExecute: { seen.record(Thread.isMainThread) })

    _ = try await transport.run(.viewerState, args: ["a", "b"], deadline: .seconds(2))
    _ = try await transport.run(.viewerState, args: ["a", "b"], deadline: .seconds(2))

    XCTAssertEqual(seen.values, [false, false])
  }

  func testScriptErrorsMapToNumbersAndNeverCarryMailText() async {
    let transport = makeTransport()
    do {
      _ = try await transport.run(.outgoingMeta, args: [], deadline: .seconds(2))
      XCTFail("expected an error")
    } catch let error as MailTransportError {
      XCTAssertEqual(error, .automationDenied)
      XCTAssertFalse(String(describing: error).contains("canary"))
    } catch {
      XCTFail("unexpected \(error)")
    }
    do {
      _ = try await transport.run(.viewerIndex, args: [], deadline: .seconds(2))
      XCTFail("expected an error")
    } catch let error as MailTransportError {
      XCTAssertEqual(error, .scriptFailed(code: -77))
      XCTAssertFalse(String(describing: error).contains("canary"))
    } catch {
      XCTFail("unexpected \(error)")
    }
  }

  func testSlowHandlerHitsTheWaitDeadlineAndHoldsThePermitUntilItReturns() async throws {
    let transport = makeTransport()
    let began = ContinuousClock.now
    do {
      _ = try await transport.run(.bodiesBatch, args: [], deadline: .milliseconds(100))
      XCTFail("expected a timeout")
    } catch {
      XCTAssertEqual(error as? MailTransportError, .timedOut)
    }
    XCTAssertLessThan(
      began.duration(to: .now), .milliseconds(450), "the waiter did not wait for the script")
    XCTAssertTrue(transport.isBusy)

    do {
      _ = try await transport.run(.viewerState, args: ["a", "b"], deadline: .seconds(1))
      XCTFail("expected busy")
    } catch {
      XCTAssertEqual(error as? MailTransportError, .busy, "no second worker piles up behind it")
    }

    let deadline = ContinuousClock.now.advanced(by: .seconds(3))
    while transport.isBusy && ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertFalse(transport.isBusy)
    let reply = try await transport.run(.viewerState, args: ["a", "b"], deadline: .seconds(2))
    XCTAssertEqual(reply.asList?.first, .text("echo"))
  }

  func testTwoInstancesShareOnePermitSoNoTwoScriptsEverOverlap() async throws {
    let first = makeTransport()
    let entered = ThreadLog()
    let second = makeTransport(onExecute: { entered.record(true) })

    do {
      _ = try await first.run(.bodiesBatch, args: [], deadline: .milliseconds(100))
      XCTFail("expected a timeout")
    } catch {
      XCTAssertEqual(error as? MailTransportError, .timedOut)
    }
    XCTAssertTrue(first.isBusy)
    XCTAssertTrue(second.isBusy, "the permit belongs to the process, not to one instance")

    do {
      _ = try await second.run(.viewerState, args: ["a", "b"], deadline: .seconds(1))
      XCTFail("expected busy")
    } catch {
      XCTAssertEqual(error as? MailTransportError, .busy)
    }
    XCTAssertTrue(entered.values.isEmpty, "the second instance never entered NSAppleScript")

    try await Self.waitForIdleTransports()
    XCTAssertFalse(first.isBusy)
    let reply = try await second.run(.viewerState, args: ["a", "b"], deadline: .seconds(2))
    XCTAssertEqual(reply.asList?.first, .text("echo"))
    XCTAssertEqual(entered.values, [true], "and runs normally once the first call has returned")
  }

  func testCancellationReturnsPromptlyWhileTheScriptKeepsRunning() async throws {
    let transport = makeTransport()
    let task = Task { try await transport.run(.bodiesBatch, args: [], deadline: .seconds(5)) }
    try await Task.sleep(for: .milliseconds(50))
    let cancelledAt = ContinuousClock.now
    task.cancel()
    do {
      _ = try await task.value
      XCTFail("expected cancellation")
    } catch {
      XCTAssertTrue(error is CancellationError)
    }
    XCTAssertLessThan(cancelledAt.duration(to: .now), .milliseconds(100))
    XCTAssertTrue(transport.isBusy, "the abandoned call still owns the permit")
  }

  func testStoppedTargetIsReportedWithoutExecutingAnything() async {
    let executed = ThreadLog()
    let transport = makeTransport(running: { false }, onExecute: { executed.record(true) })
    do {
      _ = try await transport.run(.viewerState, args: ["a", "b"], deadline: .seconds(1))
      XCTFail("expected mailNotRunning")
    } catch {
      XCTAssertEqual(error as? MailTransportError, .mailNotRunning)
    }
    XCTAssertTrue(executed.values.isEmpty, "nothing was compiled or sent, so Mail can not launch")
    XCTAssertFalse(transport.isBusy)
  }

  func testStatusMappingOfTheSystemPermissionCall() {
    XCTAssertEqual(SystemMailAutomationPermission.state(forStatus: 0), .granted)
    XCTAssertEqual(SystemMailAutomationPermission.state(forStatus: -1743), .denied)
    XCTAssertEqual(SystemMailAutomationPermission.state(forStatus: -1744), .unknown)
    XCTAssertEqual(SystemMailAutomationPermission.state(forStatus: -600), .mailNotRunning)
    XCTAssertEqual(MailTransportError.fromScriptError(number: -1712), .timedOut)
    XCTAssertEqual(MailTransportError.fromScriptError(number: -609), .mailNotRunning)
    XCTAssertEqual(MailTransportError.fromScriptError(number: -1744), .consentRequired)
  }
}

final class ThreadLog: @unchecked Sendable {
  private let lock = NSLock()
  private var items: [Bool] = []
  var values: [Bool] {
    lock.lock()
    defer { lock.unlock() }
    return items
  }
  func record(_ value: Bool) {
    lock.lock()
    items.append(value)
    lock.unlock()
  }
}
