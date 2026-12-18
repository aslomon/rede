import UIKit

/// How a key should feel when it goes down.
enum KeyHaptic: Sendable { case letter, space, control, anchor }

/// Haptics and the system keyboard click. Haptics need Full Access in an extension; they fail silently otherwise.
/// Generators are kept warm from the first touch of a gesture so the tick lands with the finger, not after it.
@MainActor
final class KeyFeedback {
  var enabled = true
  private let light: UIImpactFeedbackGenerator
  private let soft: UIImpactFeedbackGenerator
  private let rigid: UIImpactFeedbackGenerator
  private let selection: UISelectionFeedbackGenerator

  init(view: UIView) {
    light = UIImpactFeedbackGenerator(style: .light, view: view)
    soft = UIImpactFeedbackGenerator(style: .soft, view: view)
    rigid = UIImpactFeedbackGenerator(style: .rigid, view: view)
    selection = UISelectionFeedbackGenerator(view: view)
  }

  /// Call on touch-down: wakes the Taptic Engine for the taps that follow.
  func warmUp() {
    guard enabled else { return }
    light.prepare()
    rigid.prepare()
    selection.prepare()
  }

  func press(_ haptic: KeyHaptic) {
    guard enabled else { return }
    switch haptic {
    case .letter:
      light.impactOccurred(intensity: 0.85)
      light.prepare()
    case .space:
      soft.impactOccurred(intensity: 0.9)
      soft.prepare()
    case .control:
      rigid.impactOccurred(intensity: 0.78)
      rigid.prepare()
    case .anchor:
      rigid.impactOccurred(intensity: 0.95)
      rigid.prepare()
    }
    UIDevice.current.playInputClick()
  }

  func select() {
    guard enabled else { return }
    selection.selectionChanged()
    selection.prepare()
  }
}
