import SwiftUI
import UIKit

extension EnvironmentValues {
  @Entry var keyboardBorder: KeyboardBorder?
  @Entry var toolbarPullEnabled = true
}

/// One recognizer owns the toolbar and the side grip. Key touches stay in the field.
@MainActor
final class KeyboardBorder: NSObject, UIGestureRecognizerDelegate {
  var toolbarPullEnabled = true
  var enabled = true
  weak var field: KeyboardSurfaceView? {
    willSet {
      guard field !== newValue else { return }
      cancel()
      field?.border = nil
      newValue?.border = self
    }
  }
  private lazy var stroke = BorderStroke(target: self, action: #selector(track))

  func recognizer() -> UIGestureRecognizer {
    stroke.delegate = self
    stroke.delaysTouchesBegan = false
    stroke.cancelsTouchesInView = true
    return stroke
  }

  func install(on view: UIView) {
    view.addGestureRecognizer(recognizer())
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
    guard enabled, stroke.contact == nil, let field, let root = stroke.view, field.window != nil,
      field.isDescendant(of: root), !field.config.showsMicrophone, field.keyWidth > 0,
      !field.config.recording, field.canBeginPull, !UIAccessibility.isVoiceOverRunning,
      !UIAccessibility.isSwitchControlRunning else { return false }

    let point = touch.location(in: field)
    guard field.acceptsBorderContact(at: point) else { return false }
    let side = field.config.handleWidth > 0 && point.x >= field.fieldWidth - min(96, field.thumbSpan * 0.25)
    guard side || (point.y < 0 && toolbarPullEnabled) else { return false }
    stroke.beginTracking(touch, in: field, at: point, side: side, down: toolbarPullEnabled)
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
    // In the editor, SwiftUI can install its button gestures on the same host.
    return other === root || other.isDescendant(of: root)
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
      if stroke.turnedLeft && field.edgeTouch?.started == false {
        field.edgeTouch?.downward = false
      }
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

extension KeyboardSurfaceView {
  func acceptsBorderContact(at point: CGPoint) -> Bool {
    guard point.x <= bounds.maxX + 1, point.y <= bounds.maxY else { return false }
    if point.y >= 0 { return point.x >= keyWidth }
    let leading = config.split ? -config.handleWidth : 0
    guard point.x >= leading, point.y >= -KeyboardOptions.toolbarHeight - 1 else { return false }
    if config.split && abs(point.x - keyWidth / 2) < keyWidth * KeyMetrics.splitGapFraction / 2 {
      return false
    }
    return true
  }
}

/// Keep the initial contact in window coordinates. The key field itself moves
/// during a downward pull and must never subtract its own offset from travel.
private final class BorderStroke: UIGestureRecognizer {
  weak var surface: KeyboardSurfaceView?
  private(set) var contact: ObjectIdentifier?
  private(set) var candidate: EdgeTouch?
  private(set) var point = CGPoint.zero
  private var initialLocation = CGPoint.zero
  private var sideAllowed = false
  private var downAllowed = false
  var handedOff = false

  // A swipe from the corner may enter vertically, then turn left. Keep that
  // path open until the microphone starts. Afterwards only reversal can cancel.
  var turnedLeft: Bool {
    guard sideAllowed, let candidate, candidate.downward else { return false }
    let left = candidate.origin.x - point.x
    return left >= candidate.claim && left > 1.5 * abs(point.y - candidate.origin.y)
  }

  func beginTracking(_ touch: UITouch, in field: KeyboardSurfaceView, at point: CGPoint, side: Bool, down: Bool) {
    contact = ObjectIdentifier(touch)
    surface = field
    initialLocation = touch.location(in: nil)
    sideAllowed = side
    downAllowed = down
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
    guard surface != nil, var candidate, let touch = touches.first(where: { ObjectIdentifier($0) == contact })
    else {
      state = state == .possible ? .failed : .cancelled
      return
    }
    let location = touch.location(in: nil)
    point = CGPoint(x: candidate.origin.x + location.x - initialLocation.x,
                    y: candidate.origin.y + location.y - initialLocation.y)
    if state == .possible {
      guard candidate.chooseDirection(at: point, sideAllowed: sideAllowed, downAllowed: downAllowed) else {
        if ending { state = .failed }
        return
      }
      self.candidate = candidate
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

/// The editor has no UIInputViewController. Mount the same border recognizer on
/// its board without installing recognizers anywhere else in the application.
struct EditorBorderGesture: UIGestureRecognizerRepresentable {
  let border: KeyboardBorder

  func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizer {
    border.recognizer()
  }
}
