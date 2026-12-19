import SwiftUI
import UIKit

extension EnvironmentValues {
  @Entry var keyboardBorder: KeyboardBorder?
}

/// The extension can receive the first contact in the toolbar or the unpainted
/// safe margin. Join those starts to the field's gesture without covering keys.
@MainActor
final class KeyboardBorder: NSObject, UIGestureRecognizerDelegate {
  weak var field: KeyboardSurfaceView? {
    willSet { if newValue !== field { cancel() } }
  }
  private var origin: CGPoint?
  private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(track))

  func install(on view: UIView) {
    pan.delegate = self
    pan.maximumNumberOfTouches = 1
    pan.delaysTouchesBegan = false
    pan.cancelsTouchesInView = true
    view.addGestureRecognizer(pan)
  }

  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    guard let field, field.window != nil, let root = pan.view, field.isDescendant(of: root),
      field.config.handleWidth > 0, !field.config.recording, field.edgeTouch == nil,
      field.sessions.isEmpty, !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning,
      let hit = touch.view, !hit.isDescendant(of: field) else { return false }

    let point = touch.location(in: field)
    guard point.x >= field.keyWidth, point.x <= field.bounds.maxX + 1,
      point.y <= field.bounds.maxY else { return false }
    origin = point
    return true
  }

  func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    guard let field, let origin, field.sessions.isEmpty, field.edgeTouch == nil else { return false }
    let point = pan.location(in: field)
    return origin.x - point.x > max(4, abs(origin.y - point.y) * 0.65)
  }

  @objc private func track() {
    guard let field, let origin else { return }
    let id = ObjectIdentifier(pan)
    switch pan.state {
    case .began:
      guard field.edgeTouch == nil, field.sessions.isEmpty, !field.config.recording else { return }
      field.edgeTouch = field.marginTouch(id, at: origin)
      fallthrough
    case .changed, .ended:
      guard field.edgeTouch?.id == id else { return }
      _ = field.moveEdgeTouch(id, to: pan.location(in: field))
      if pan.state == .ended {
        let locked = field.edgeTouch?.ready == true
        field.edgeTouch = nil
        self.origin = nil
        field.onAction(.edgeRelease(locked: locked))
      }
    default:
      cancel()
    }
  }

  func cancel() {
    origin = nil
    if field?.edgeTouch?.id == ObjectIdentifier(pan) { field?.cancelEdgeTouch() }
  }
}
