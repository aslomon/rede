import UIKit

extension KeyboardSurfaceView {
  /// Fires the key's action on release.
  func perform(_ spec: KeySpec) {
    // During a recording only the microphone key may act (it stops the dictation).
    guard !config.recording || spec.kind == .microphone else { return }
    switch spec.kind {
    case .character(let base):
      let uppercase = shift.isUppercase(parent: config.uppercase)
      emitInsert(spec.isCased ? KeyAlternates.cased(base, uppercase: uppercase) : base)
    case .space:
      emitInsert(" ")
      // A numeric-and-punctuation field stays on its page; everywhere else a space ends the symbol detour.
      if (page == .numbers || page == .symbols) && config.keyboardType != .numbersAndPunctuation {
        switchPage(.letters)
      }
    case .returnKey:
      emitInsert("\n")
    case .delete:
      onAction(.delete)
    default:
      performControl(spec.kind)
    }
  }

  private func performControl(_ kind: KeyKind) {
    switch kind {
    case .page(let target):
      switchPage(target)
    case .emoji:
      switchPage(.emoji)
    case .category(let index):
      emojiPanel.scrollToCategory(index)
    case .globe:
      onAction(.nextKeyboard)
    case .microphone:
      onAction(.microphone)
    default:
      break
    }
  }

  /// Inserting also ends a one-shot shift override (never caps lock) and marks a held shift as used.
  func emitInsert(_ text: String) {
    onAction(.insert(text))
    if heldShiftTouch != nil { shiftUsedWhileHeld = true }
    if !shift.held, shift.override == .upperOnce || shift.override == .off {
      shift.override = .follow
      refreshContent()
    }
  }

  func switchPage(_ target: KeyPage) {
    guard target != page else { return }
    page = target
    setNeedsLayout()
    layoutIfNeeded()
  }

  // MARK: Shift

  /// Resting a thumb on shift flips the case immediately; letters typed meanwhile use it, and
  /// releasing shift afterwards restores the previous state. A plain tap toggles / double tap locks.
  func beginShiftHold(_ identifier: ObjectIdentifier) {
    heldShiftTouch = identifier
    shiftUsedWhileHeld = false
    shift.held = true
    sessions[identifier]?.mode = .shiftHold
    refreshContent()
  }

  func endShiftHold(commit: Bool) {
    heldShiftTouch = nil
    shift.held = false
    if commit, !shiftUsedWhileHeld { applyShiftTap() }
    shiftUsedWhileHeld = false
    refreshContent()
  }

  private func applyShiftTap() {
    let now = ProcessInfo.processInfo.systemUptime
    let wasUppercase = shift.baseUppercase(parent: config.uppercase)
    if shift.override == .capsLock {
      shift.override = .off
    } else if now - lastShiftTap < KeyMetrics.doubleShiftWindow {
      shift.override = .capsLock
    } else {
      shift.override = wasUppercase ? .off : .upperOnce
    }
    lastShiftTap = now
  }
}
