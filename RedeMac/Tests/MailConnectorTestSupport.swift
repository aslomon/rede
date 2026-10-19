import Foundation
import XCTest

@testable import Rede

/// Synthetic Mail only: nothing here touches Apple Mail or any other app.
struct UnexpectedNil: Error {}

/// `XCTUnwrap` for async expressions, whose autoclosure can not suspend.
func unwrapAsync<T>(
  _ expression: () async throws -> T?, file: StaticString = #filePath,
  line: UInt = #line
) async throws -> T {
  guard let value = try await expression() else {
    XCTFail("expected a value", file: file, line: line)
    throw UnexpectedNil()
  }
  return value
}

final class VirtualClock: @unchecked Sendable {
  private let lock = NSLock()
  private var offset: Duration = .zero

  func now() -> Duration {
    lock.lock()
    defer { lock.unlock() }
    return offset
  }

  func advance(_ amount: Duration) {
    lock.lock()
    offset += amount
    lock.unlock()
  }

  var connectorClock: MailConnectorClock { MailConnectorClock(now: { self.now() }) }
}

/// Opens when released; a waiter that arrives later passes straight through. Ignores cancellation
/// on purpose: it stands in for an Apple event stuck inside Mail.
final class MailTestLatch: @unchecked Sendable {
  private let lock = NSLock()
  private var isOpen = false
  private var waiters: [CheckedContinuation<Void, Never>] = []

  func wait() async {
    await withCheckedContinuation { continuation in
      lock.lock()
      if isOpen {
        lock.unlock()
        continuation.resume()
      } else {
        waiters.append(continuation)
        lock.unlock()
      }
    }
  }

  func open() {
    lock.lock()
    isOpen = true
    let pending = waiters
    waiters = []
    lock.unlock()
    for waiter in pending { waiter.resume() }
  }
}

struct FakePermission: MailAutomationPermissionChecking {
  final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [Bool] = []
    var askUserValues: [Bool] {
      lock.lock()
      defer { lock.unlock() }
      return asked
    }
    func add(_ askUser: Bool) {
      lock.lock()
      asked.append(askUser)
      lock.unlock()
    }
  }

  var answer: MailAutomationState = .granted
  let recorder = Recorder()
  /// Runs while the answer is being "read", to model the toggle changing during the await.
  var onState: (@Sendable () -> Void)?

  func state(askUser: Bool) async -> MailAutomationState {
    recorder.add(askUser)
    onState?()
    return answer
  }
}

/// Stands in for the thread-safe mirror of the Settings toggle.
final class MailEnabledFlag: @unchecked Sendable {
  private let lock = NSLock()
  private var enabled = true

  var value: Bool {
    lock.lock()
    defer { lock.unlock() }
    return enabled
  }

  func set(_ newValue: Bool) {
    lock.lock()
    enabled = newValue
    lock.unlock()
  }
}

/// Hand-built mailboxes shared by the connector tests.
enum MailFixture {
  static let base = Date(timeIntervalSince1970: 1_800_000_000)
  static func id(_ name: String) -> String { "<\(name)@synthetic.invalid>" }
  static func date(_ index: Int) -> Date { base.addingTimeInterval(Double(index) * 3_600) }

  /// Six linked messages (apple ids 1…6, newest selected), four same-subject decoys that form a
  /// separate reference chain (11…14) and two unrelated messages (21, 22).
  static func sixLinkedPlusDecoys(visibleOrderReversed: Bool = false) -> FakeMailTransport {
    let fake = FakeMailTransport()
    for index in 1...6 {
      fake.add(
        FakeMessage(
          appleID: index, messageID: id("m\(index)"),
          references: (1..<index).map { id("m\($0)") },
          inReplyTo: index > 1 ? id("m\(index - 1)") : nil,
          body: "Linked body \(index)", dateSent: date(index)))
    }
    for index in 1...4 {
      fake.add(
        FakeMessage(
          appleID: 10 + index, messageID: id("d\(index)"),
          references: (1..<index).map { id("d\($0)") },
          inReplyTo: index > 1 ? id("d\(index - 1)") : nil,
          sender: "Mallory <mallory@example.com>", body: "Decoy body \(index)",
          dateSent: date(index)))
    }
    fake.add(
      FakeMessage(
        appleID: 21, messageID: id("u1"), subject: "Lunch", body: "Unrelated 1", dateSent: date(7)))
    fake.add(
      FakeMessage(
        appleID: 22, messageID: id("u2"), subject: "Invoice", body: "Unrelated 2", dateSent: date(8)
      ))
    var visible = [11, 1, 12, 2, 21, 3, 13, 4, 22, 5, 14, 6]
    if visibleOrderReversed { visible.reverse() }
    fake.viewers = [FakeViewer(id: 7, selected: [6], visible: visible)]
    return fake
  }

  static let linkedAppleIDs: Set<Int> = [1, 2, 3, 4, 5, 6]
  static let decoyAppleIDs: Set<Int> = [11, 12, 13, 14, 21, 22]
  static let viewerFacts = MailWindowFacts(kind: .viewer, windowTitle: "Posteingang")

  static func connector(
    _ fake: FakeMailTransport,
    permission: FakePermission = FakePermission(),
    enabled: Bool = true,
    isEnabled: (@Sendable () -> Bool)? = nil,
    limits: MailConnectorLimits = MailConnectorLimits(),
    clock: MailConnectorClock = .system,
    stored: @escaping MailStoredMessageReader = { _ in [] }
  ) -> MailConnector {
    MailConnector(
      transport: fake, permission: permission, isEnabled: isEnabled ?? { enabled },
      storedMessages: stored,
      limits: limits, clock: clock, now: { Date(timeIntervalSince1970: 1_900_000_000) })
  }
}
