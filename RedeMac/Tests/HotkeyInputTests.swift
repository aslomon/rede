import XCTest

@testable import Rede

final class HotkeyInputTests: XCTestCase {
  func testCapsLockDoesNotBlockRegularShortcuts() {
    let dictation = HotkeyRegistry.defaultConfig(modeID: "dictation", slot: .transcription)

    XCTAssertEqual(
      HotkeyRegistry.matchingModeID(
        modifiers: [.capsLock, .function, .shift], configs: ["dictation": dictation]
      ),
      "dictation"
    )
  }

  func testExplicitCapsLockShortcutWinsOverOtherwiseIdenticalShortcut() {
    let regular = HotkeyConfig(modeID: "a-regular", modifiers: [.shift], keyCode: 8)
    let caps = HotkeyConfig(modeID: "z-caps", modifiers: [.capsLock, .shift], keyCode: 8)

    XCTAssertEqual(
      HotkeyRegistry.matchingModeID(
        modifiers: [.capsLock, .shift], keyCode: 8, configs: [regular.id: regular, caps.id: caps]
      ),
      caps.id
    )
  }

  func testCapsLockDoesNotMatchAnEmptyShortcut() {
    let config = HotkeyConfig(modeID: "empty")

    XCTAssertEqual(
      HotkeyRegistry.matchingModeID(modifiers: [.capsLock], configs: [config.id: config]), nil)
  }

  func testCapsLockDoesNotBlockPartialMultiKeyShortcut() {
    let config = HotkeyConfig(
      modeID: "dictation", modifiers: [.shift],
      keys: [
        HotkeyKeyBinding(keyCode: 8, keyLabel: "C"),
        HotkeyKeyBinding(keyCode: 9, keyLabel: "V"),
      ]
    )

    XCTAssertTrue(
      HotkeyRegistry.hasPotentialMatch(
        modifiers: [.capsLock, .shift], keyCodes: [8], configs: [config.id: config]
      )
    )
  }

  func testModifierReleaseDoesNotStartAShorterChord() {
    let short = HotkeyConfig(modeID: "short", modifiers: [.shift])
    let long = HotkeyConfig(modeID: "long", modifiers: [.shift, .control])
    var input = HotkeyInputState(configs: [short.id: short, long.id: long])

    XCTAssertEqual(input.flagsChanged([.shift, .control], keyCode: 56), [.down(long.id)])
    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 59), [.up(long.id)])
    XCTAssertEqual(input.flagsChanged([], keyCode: 56), [])
  }

  func testOverlappingModifierChordWaitsForFinalModifier() {
    let short = HotkeyConfig(modeID: "short", modifiers: [.function, .shift])
    let long = HotkeyConfig(modeID: "long", modifiers: [.function, .shift, .control])
    var input = HotkeyInputState(configs: [short.id: short, long.id: long])

    XCTAssertEqual(input.flagsChanged([.function, .shift], keyCode: 56), [])
    XCTAssertEqual(input.pendingModeID, short.id)
    XCTAssertEqual(input.flagsChanged([.function, .shift, .control], keyCode: 59), [.down(long.id)])
    XCTAssertEqual(input.pendingModeID, nil)
    XCTAssertEqual(input.activatePendingShortcut(), [])
  }

  func testUnchangedShorterChordActivatesAfterDelay() {
    let short = HotkeyConfig(modeID: "short", modifiers: [.shift])
    let long = HotkeyConfig(modeID: "long", modifiers: [.shift, .control])
    var input = HotkeyInputState(configs: [short.id: short, long.id: long])

    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 56), [])
    XCTAssertEqual(input.activatePendingShortcut(), [.down(short.id)])
    XCTAssertEqual(input.flagsChanged([], keyCode: 56), [.up(short.id)])
  }

  func testReleaseBeforeDelayDeliversOneCompleteShorterChord() {
    let short = HotkeyConfig(modeID: "short", modifiers: [.shift])
    let long = HotkeyConfig(modeID: "long", modifiers: [.shift, .control])
    var input = HotkeyInputState(configs: [short.id: short, long.id: long])

    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 56), [])
    XCTAssertEqual(input.flagsChanged([], keyCode: 56), [.down(short.id), .up(short.id)])
    XCTAssertEqual(input.activatePendingShortcut(), [])
  }

  func testModifierShortcutAllowsLongerKeyChordDuringDelay() {
    let short = HotkeyConfig(modeID: "short", modifiers: [.shift])
    let long = HotkeyConfig(modeID: "long", modifiers: [.shift], keyCode: 8)
    var input = HotkeyInputState(configs: [short.id: short, long.id: long])

    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 56), [])
    XCTAssertEqual(input.pendingModeID, short.id)
    let press = input.keyDown(8, modifiers: [.shift], isRepeat: false)
    XCTAssertEqual(press.events, [.down(long.id)])
    XCTAssertTrue(press.consume)
    XCTAssertEqual(input.activatePendingShortcut(), [])
    XCTAssertEqual(input.keyUp(8).events, [.up(long.id)])
  }

  func testUnrelatedKeyClearsPendingModifierShortcutWithoutConsumingTheKey() {
    let short = HotkeyConfig(modeID: "short", modifiers: [.shift])
    let long = HotkeyConfig(modeID: "long", modifiers: [.shift], keyCode: 8)
    var input = HotkeyInputState(configs: [short.id: short, long.id: long])

    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 56), [])
    let press = input.keyDown(9, modifiers: [.shift], isRepeat: false)
    XCTAssertFalse(press.consume)
    XCTAssertTrue(press.events.isEmpty)
    XCTAssertEqual(input.activatePendingShortcut(), [])
  }

  func testCapsLockChangeDoesNotReleaseActiveRegularChord() {
    let config = HotkeyConfig(modeID: "dictation", modifiers: [.function, .shift])
    var input = HotkeyInputState(configs: [config.id: config])

    XCTAssertEqual(input.flagsChanged([.function, .shift], keyCode: 56), [.down(config.id)])
    XCTAssertEqual(input.flagsChanged([.function, .shift, .capsLock], keyCode: 57), [])
    XCTAssertEqual(input.flagsChanged([.function, .capsLock], keyCode: 56), [.up(config.id)])
  }

  func testCapsLockChangeDoesNotCancelPendingRegularChord() {
    let short = HotkeyConfig(modeID: "short", modifiers: [.shift])
    let long = HotkeyConfig(modeID: "long", modifiers: [.shift, .control])
    var input = HotkeyInputState(configs: [short.id: short, long.id: long])

    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 56), [])
    XCTAssertEqual(input.flagsChanged([.shift, .capsLock], keyCode: 57), [])
    XCTAssertEqual(input.activatePendingShortcut(), [.down(short.id)])
  }

  func testShortcutRecorderOnlyCapturesCapsLockOnAnExplicitPress() {
    XCTAssertEqual(
      HotkeyKey.captureModifiers([.shift, .capsLock], flagsChangedKeyCode: 56), [.shift])
    XCTAssertEqual(HotkeyKey.captureModifiers([.shift, .capsLock]), [.shift])
    XCTAssertEqual(
      HotkeyKey.captureModifiers([.shift], flagsChangedKeyCode: 57), [.capsLock, .shift])
  }

  func testLostTypingKeyReleaseDoesNotBlockNextModifierShortcut() {
    let config = HotkeyRegistry.defaultConfig(modeID: "dictation", slot: .transcription)
    var input = HotkeyInputState(configs: [config.id: config])

    XCTAssertFalse(input.keyDown(0, modifiers: [], isRepeat: false).consume)
    XCTAssertEqual(input.reconcileReleasedKeys(modifiers: [], isKeyDown: { _ in false }), [])
    XCTAssertEqual(input.flagsChanged([.function, .shift], keyCode: 56), [.down(config.id)])
  }

  func testReconciliationEndsHeldShortcutOnlyOnceAfterMissingKeyUp() {
    let config = HotkeyConfig(modeID: "dictation", modifiers: [.shift], keyCode: 8)
    var input = HotkeyInputState(configs: [config.id: config])

    XCTAssertEqual(input.keyDown(8, modifiers: [.shift], isRepeat: false).events, [.down(config.id)])
    XCTAssertEqual(input.reconcileReleasedKeys(modifiers: [.shift], isKeyDown: { $0 == 8 }), [])
    XCTAssertEqual(input.reconcileReleasedKeys(modifiers: [.shift], isKeyDown: { _ in false }), [.up(config.id)])
    XCTAssertEqual(input.keyUp(8).events, [])
    XCTAssertEqual(input.keyDown(8, modifiers: [.shift], isRepeat: false).events, [.down(config.id)])
  }

  func testFreshPressOfActiveKeyRecoversEvenBeforeHealthCheck() {
    let config = HotkeyConfig(modeID: "dictation", modifiers: [.command], keyCode: 47)
    var input = HotkeyInputState(configs: [config.id: config])

    XCTAssertEqual(input.keyDown(47, modifiers: [.command], isRepeat: false).events, [.down(config.id)])
    XCTAssertEqual(input.keyDown(47, modifiers: [.command], isRepeat: true).events, [])
    let freshPress = input.keyDown(47, modifiers: [.command], isRepeat: false)
    XCTAssertEqual(freshPress.events, [.up(config.id), .down(config.id)])
    XCTAssertTrue(freshPress.consume)
  }

  func testLostModifierReleaseRearmsShortcutWithoutStartingItDuringRecovery() {
    let config = HotkeyConfig(modeID: "dictation", modifiers: [.shift])
    var input = HotkeyInputState(configs: [config.id: config])

    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 56), [.down(config.id)])
    XCTAssertEqual(input.reconcileReleasedKeys(modifiers: [.shift], isKeyDown: { _ in false }), [])
    XCTAssertEqual(input.reconcileReleasedKeys(modifiers: [], isKeyDown: { _ in false }), [.up(config.id)])
    XCTAssertEqual(input.reconcileReleasedKeys(modifiers: [.shift], isKeyDown: { _ in false }), [])
    XCTAssertEqual(input.flagsChanged([.shift], keyCode: 56), [.down(config.id)])
  }

  func testResetEndsHeldShortcutAndDiscardsStalePressedKeys() {
    let config = HotkeyConfig(modeID: "dictation", modifiers: [.shift], keyCode: 8)
    var input = HotkeyInputState(configs: [config.id: config])

    XCTAssertEqual(input.keyDown(8, modifiers: [.shift], isRepeat: false).events, [.down(config.id)])
    XCTAssertEqual(input.reset(), [.up(config.id)])
    XCTAssertEqual(input.keyDown(8, modifiers: [.shift], isRepeat: true).events, [])
    XCTAssertEqual(input.keyDown(8, modifiers: [.shift], isRepeat: false).events, [.down(config.id)])
  }

  func testKeyUpRemainsSuppressedWhenModifierIsReleasedFirst() {
    let config = HotkeyConfig(modeID: "dictation", modifiers: [.shift], keyCode: 8)
    var input = HotkeyInputState(configs: [config.id: config])

    XCTAssertTrue(input.keyDown(8, modifiers: [.shift], isRepeat: false).consume)
    XCTAssertEqual(input.flagsChanged([], keyCode: 56), [.up(config.id)])
    let release = input.keyUp(8)
    XCTAssertEqual(release.events, [])
    XCTAssertTrue(release.consume)
  }
}

@MainActor
final class HotkeyEscapeTests: XCTestCase {
  func testAbortConsumesTheRestOfBothPhysicalKeyPresses() async {
    let service = HotkeyService()
    let binding = HotkeyConfig(modeID: "dictation", modifiers: [.shift], keyCode: 8)
    service.reload(configs: [binding.id: binding])
    var abortable = false
    var events: [HotkeyEvent] = []
    service.isAbortable = { abortable }
    service.onHotkeyEvent = {
      events.append($0)
      abortable = $0 == .down(binding.id)
    }

    XCTAssertTrue(service.handleInput(type: .keyDown, keyCode: 8, modifiers: [.shift], isRepeat: false))
    await drainMainQueue()
    XCTAssertTrue(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [.shift], isRepeat: false))
    await drainMainQueue()
    XCTAssertTrue(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [.shift], isRepeat: true))
    XCTAssertTrue(service.handleInput(type: .keyDown, keyCode: 8, modifiers: [.shift], isRepeat: true))
    XCTAssertTrue(service.handleInput(type: .keyUp, keyCode: 53, modifiers: [.shift], isRepeat: false))
    XCTAssertTrue(service.handleInput(type: .keyUp, keyCode: 8, modifiers: [.shift], isRepeat: false))
    XCTAssertFalse(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [.shift], isRepeat: false))
    XCTAssertFalse(service.handleInput(type: .keyUp, keyCode: 53, modifiers: [.shift], isRepeat: false))
    XCTAssertEqual(events, [.down(binding.id), .cancel])
  }

  func testEscapeBeforeQueuedStartPreventsStartingTheWorkflow() async {
    let service = HotkeyService()
    let binding = HotkeyConfig(modeID: "dictation", modifiers: [.shift], keyCode: 8)
    service.reload(configs: [binding.id: binding])
    var events: [HotkeyEvent] = []
    service.isAbortable = { false }
    service.onHotkeyEvent = { events.append($0) }

    XCTAssertTrue(service.handleInput(type: .keyDown, keyCode: 8, modifiers: [.shift], isRepeat: false))
    XCTAssertTrue(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [.shift], isRepeat: false))
    XCTAssertTrue(service.handleInput(type: .keyUp, keyCode: 53, modifiers: [.shift], isRepeat: false))
    XCTAssertTrue(service.handleInput(type: .keyUp, keyCode: 8, modifiers: [.shift], isRepeat: false))
    await drainMainQueue()
    XCTAssertTrue(events.isEmpty)
  }

  func testEscapeWithUnrelatedHeldKeyPassesThrough() {
    let service = HotkeyService()
    XCTAssertFalse(service.handleInput(type: .keyDown, keyCode: 9, modifiers: [], isRepeat: false))
    XCTAssertFalse(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [], isRepeat: false))
    XCTAssertFalse(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [], isRepeat: true))
    XCTAssertFalse(service.handleInput(type: .keyUp, keyCode: 53, modifiers: [], isRepeat: false))
  }

  func testPreviouslyForwardedEscapeRepeatsStayForwardedDuringRecording() {
    let service = HotkeyService()
    var abortable = false
    service.isAbortable = { abortable }

    XCTAssertFalse(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [], isRepeat: false))
    abortable = true
    XCTAssertFalse(service.handleInput(type: .keyDown, keyCode: 53, modifiers: [], isRepeat: true))
    XCTAssertFalse(service.handleInput(type: .keyUp, keyCode: 53, modifiers: [], isRepeat: false))
  }

  private func drainMainQueue() async {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async { continuation.resume() }
    }
  }
}
