import UIKit

/// One VoiceOver element per key. VoiceOver bypasses `touchesBegan`, so each element carries its own activation.
@MainActor
final class KeyAccessibilityElement: UIAccessibilityElement {
  var onActivate: () -> Void = {}

  override func accessibilityActivate() -> Bool {
    onActivate()
    return true
  }
}

extension KeyboardSurfaceView {
  func refreshAccessibility() {
    guard geometry.keys.count == contents.count else { return }
    isAccessibilityElement = false
    let uppercase = shift.isUppercase(parent: config.uppercase)
    // Elements are reused in place so VoiceOver focus survives case and recording changes.
    if accessibilityKeyElements.count != geometry.keys.count {
      accessibilityKeyElements = geometry.keys.map { _ in
        KeyAccessibilityElement(accessibilityContainer: self)
      }
    }
    for index in geometry.keys.indices {
      let placed = geometry.keys[index]
      let element = accessibilityKeyElements[index]
      element.accessibilityLabel = KeyCopy.name(
        for: placed.spec, content: contents[index], shift: shift)
      element.accessibilityValue = KeyCopy.value(
        for: placed.spec, shift: shift, uppercase: uppercase)
      element.accessibilityTraits = [.keyboardKey]
      element.onActivate = { [weak self] in self?.activateFromVoiceOver(index) }
      element.accessibilityCustomActions = customActions(
        for: placed.spec, index: index, uppercase: uppercase)
    }
    refreshAccessibilityFrames()
  }

  func refreshAccessibilityFrames() {
    accessibilityElementsHidden = config.recording
    guard !config.recording else { accessibilityElements = []; return }
    guard accessibilityKeyElements.count == geometry.keys.count else { return }
    for (element, placed) in zip(accessibilityKeyElements, geometry.keys) {
      element.accessibilityFrameInContainerSpace = placed.visual.insetBy(
        dx: -geometry.metrics.gap / 2, dy: -geometry.metrics.verticalGap / 2)
    }
    let panel: [Any] = page == .emoji ? [emojiPanel] : []
    let keys = zip(accessibilityKeyElements, geometry.keys).filter { !$1.spec.isInert }.map { $0.0 }
    accessibilityElements = panel + keys
  }

  private func activateFromVoiceOver(_ index: Int) {
    guard geometry.keys.indices.contains(index) else { return }
    let spec = geometry.keys[index].spec
    guard !config.recording || spec.kind == .microphone else { return }
    if spec.kind == .shift {
      shiftFromVoiceOver()
    } else {
      perform(spec)
    }
  }

  /// VoiceOver cannot hold shift; activation toggles one-shot, activating again while on locks caps.
  private func shiftFromVoiceOver() {
    let uppercase = shift.baseUppercase(parent: config.uppercase)
    switch shift.override {
    case .capsLock: shift.override = .off
    case .upperOnce: shift.override = .capsLock
    case .off, .follow: shift.override = uppercase ? .off : .upperOnce
    }
    refreshContent()
  }

  private func customActions(for spec: KeySpec, index: Int, uppercase: Bool)
    -> [UIAccessibilityCustomAction] {
    switch spec.kind {
    case .character:
      return spec.alternates.map { alternate in
        let value = spec.isCased ? KeyAlternates.cased(alternate, uppercase: uppercase) : alternate
        return UIAccessibilityCustomAction(name: KeyCopy.name(forCharacter: value)) { [weak self] _ in
          guard let self, !self.config.recording else { return false }
          self.emitInsert(value)
          return true
        }
      }
    case .delete:
      return [
        UIAccessibilityCustomAction(name: "wort löschen") { [weak self] _ in
          guard let self, !self.config.recording else { return false }
          self.onAction(.deleteWord)
          return true
        }
      ]
    case .space:
      return [(-1, "cursor nach links"), (1, "cursor nach rechts")].map { step, name in
        UIAccessibilityCustomAction(name: name) { [weak self] _ in
          guard let self, !self.config.recording else { return false }
          self.onAction(.move(step))
          return true
        }
      }
    default:
      return []
    }
  }
}
