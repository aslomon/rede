import SwiftUI
import UIKit

extension EnvironmentValues {
  @Entry var keyboardBorder: KeyboardBorder?
}

/// In other apps the extension root sees the grip, the safe margin and the toolbar.
/// Track the same contact across all three, even when UIKit delivers the view touch late.
@MainActor
final class KeyboardBorder: NSObject, UIGestureRecognizerDelegate {
  weak var field: KeyboardSurfaceView? {
    willSet {
      guard field !== newValue else { return }
      cancel()
      field?.border = nil
      newValue?.border = self
    }
  }
  private lazy var stroke = BorderStroke(target: self, action: #selector(track))

  func install(on view: UIView) {
    stroke.delegate = self
    stroke.delaysTouchesBegan = false
    stroke.cancelsTouchesInView = true
    view.addGestureRecognizer(stroke)
  }

  func owns(_ touch: UITouch) -> Bool {
    stroke.contact == ObjectIdentifier(touch)
  }

  // A second thumb that starts typing disarms a resting grip. Keep the contact
  // ID until reset so a late delivery cannot also start a raw field gesture.
  func yieldToTyping() {
    guard stroke.contact != nil, !stroke.handedOff else { return }
    stroke.surface = nil
  }

  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    guard stroke.contact == nil, let field, let root = stroke.view, field.window != nil,
      field.isDescendant(of: root), field.config.handleWidth > 0, field.keyWidth > 0,
      !field.config.recording, field.canBeginPull, !UIAccessibility.isVoiceOverRunning,
      !UIAccessibility.isSwitchControlRunning else { return false }

    let point = touch.location(in: field)
    // A clipped stroke can enter above either of the two trailing toolbar buttons.
    let toolbar = point.y < 0 && point.x >= field.fieldWidth - min(96, field.thumbSpan * 0.25)
    guard toolbar || point.x >= field.keyWidth, point.y <= field.bounds.maxY,
      point.x <= field.bounds.maxX + 1 else { return false }
    stroke.beginTracking(touch, in: field, at: point)
    return true
  }

  // A toolbar button can win on touch-down, before the first movement.
  // Only the toolbar's own recognizers wait for this specific stroke to fail.
  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    guard let candidate = stroke.candidate, candidate.origin.y < 0,
      let root = gestureRecognizer.view, let other = otherGestureRecognizer.view else { return false }
    return other !== root && other.isDescendant(of: root)
  }

  @objc private func track() {
    guard let field, field === stroke.surface, let candidate = stroke.candidate else { return }
    switch stroke.state {
    case .began, .changed, .ended:
      if !stroke.handedOff {
        guard field.canBeginPull, !field.config.recording,
          candidate.width == field.fieldWidth, candidate.height == field.bounds.height,
          candidate.inset == field.config.handleWidth else {
          cancel()
          return
        }
        stroke.handedOff = true
        field.beginBorderPull(candidate)
      }
      guard field.edgeTouch?.id == candidate.id else { return }
      _ = field.moveEdgeTouch(candidate.id, to: stroke.point)
      if stroke.state == .ended, let edge = field.edgeTouch, edge.id == candidate.id {
        field.edgeTouch = nil
        field.onAction(.edgeRelease(locked: edge.ready))
      }
    default:
      cancel()
    }
  }

  func cancel() {
    if field?.edgeTouch?.id == ObjectIdentifier(stroke) { field?.cancelEdgeTouch() }
    stroke.surface = nil
  }
}

/// A pan recognizer asks for a direction just once. Stay possible while the thumb
/// rounds the corner, then cancel the underlying button only for a leftward pull.
private final class BorderStroke: UIGestureRecognizer {
  weak var surface: KeyboardSurfaceView?
  private(set) var contact: ObjectIdentifier?
  private(set) var candidate: EdgeTouch?
  private(set) var point = CGPoint.zero
  var handedOff = false

  func beginTracking(_ touch: UITouch, in field: KeyboardSurfaceView, at point: CGPoint) {
    contact = ObjectIdentifier(touch)
    surface = field
    candidate = field.marginTouch(ObjectIdentifier(self), at: point)
    self.point = point
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    advance(touches, ending: false)
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    advance(touches, ending: true)
  }

  private func advance(_ touches: Set<UITouch>, ending: Bool) {
    guard let surface, let candidate, let touch = touches.first(where: { ObjectIdentifier($0) == contact })
    else {
      state = state == .possible ? .failed : .cancelled
      return
    }
    point = touch.location(in: surface)
    if state == .possible && !candidate.canClaimMargin(at: point) {
      if ending { state = .failed }
      return
    }
    state = ending ? .ended : state == .possible ? .began : .changed
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    state = state == .possible ? .failed : .cancelled
  }

  override func reset() {
    if surface?.edgeTouch?.id == ObjectIdentifier(self) { surface?.cancelEdgeTouch() }
    contact = nil
    candidate = nil
    surface = nil
    handedOff = false
    super.reset()
  }
}
