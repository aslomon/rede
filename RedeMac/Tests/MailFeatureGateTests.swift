import XCTest
@testable import Rede

final class MailFeatureGateTests: XCTestCase {
  func testDisabledFlagsAndModeMemoryFailClosed() {
    let gate = MailFeatureGate()
    let token = gate.beginRun(modeMemory: false)
    XCTAssertFalse(gate.allows(token))
    XCTAssertFalse(gate.allowsMemory(token))
    gate.update(connector: true, memory: true, references: false)
    let next = gate.beginRun(modeMemory: false)
    XCTAssertTrue(gate.allows(next))
    XCTAssertFalse(gate.allowsMemory(next))
  }

  func testDisableThenReenableCannotReviveOldCaptureOrCancelledGeneration() {
    let gate = MailFeatureGate()
    gate.update(connector: true, memory: true, references: false)
    let old = gate.beginRun(modeMemory: true)
    XCTAssertTrue(gate.allowsMemory(old))
    gate.update(connector: false, memory: false, references: false)
    gate.update(connector: true, memory: true, references: false)
    XCTAssertFalse(gate.allows(old))
    XCTAssertFalse(gate.allowsMemory(old))
    let current = gate.beginRun(modeMemory: true)
    gate.cancelRun()
    XCTAssertFalse(gate.allows(current))
    XCTAssertTrue(gate.isIdle)
  }
}
