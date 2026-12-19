import UIKit

/// A live position is independent from the lock. Never round it to the commit threshold.
public struct EdgeMovement: Equatable, Sendable {
  let travel: CGFloat
  let progress: CGFloat
  let claimed: Bool
  let ready: Bool
  let started: Bool
  var downward = false
  var leadingHalf = false

  static let resting = EdgeMovement(travel: 0, progress: 0, claimed: false, ready: false, started: false)
}

/// The grip is a visual hint. A stroke can also start inside the right-hand keys.
struct EdgeTouch {
  enum Source: Equatable { case margin, letter, delete, action }
  enum Decision { case wait, reject, pull }

  let id: ObjectIdentifier
  let origin: CGPoint
  let width: CGFloat
  let inset: CGFloat
  let height: CGFloat
  let source: Source
  let claim: CGFloat
  let reach: CGFloat
  var previewing = false
  var claimed = false
  var ready = false
  var started = false
  var downward = false

  static func startWidth(span: CGFloat) -> CGFloat { min(205, max(124, span * 0.40)) }

  private var previewDistance: CGFloat {
    switch source {
    case .margin: 0
    case .letter, .action: 13
    case .delete: KeyMetrics.wordSwipeStart
    }
  }

  static func isActionTap(from start: CGPoint, to point: CGPoint) -> Bool {
    abs(point.x - start.x) <= 15 && abs(point.y - start.y) <= 18
  }

  mutating func chooseDirection(at point: CGPoint, sideAllowed: Bool, downAllowed: Bool) -> Bool {
    let left = origin.x - point.x
    let down = point.y - origin.y
    if downAllowed, origin.y < 0, down >= claim, down >= abs(left) {
      downward = true
      return true
    }
    return sideAllowed && left >= claim && left >= abs(down) * 0.58
  }

  mutating func update(at point: CGPoint) -> Decision {
    let travel = downward ? point.y - origin.y : origin.x - point.x
    if downward { claimed = true }
    if !claimed {
      let vertical = abs(point.y - origin.y)
      // A thumb can arrive obliquely from outside the display. Once it is moving
      // left, keep following its horizontal position even if it curves up or down.
      if source != .margin && travel < -16 { return .reject }
      // A vertical first sample is inconclusive. The alternate-key recognizer
      // still has priority on upward flicks, and Return disarms on movement.
      let horizontal = previewing || (travel > 0 && travel >= vertical * 0.58)
      guard horizontal, travel >= claim else {
        if horizontal && travel >= previewDistance { previewing = true }
        return .wait
      }
      claimed = true
    }
    ready = travel >= reach - (ready ? 18 : 0)
    started = started || ready
    return .pull
  }

  /// Pick up the gap at the start of an inside swipe. The grip then tracks
  /// absolute position, including on the way back through the unlock threshold.
  func action(at point: CGPoint) -> KeyAction {
    if downward {
      let distance = max(0, point.y - origin.y)
      return .edgePull(EdgeMovement(travel: min(height, distance), progress: min(1, distance / reach),
                                    claimed: claimed, ready: ready, started: started, downward: true,
                                    leadingHalf: origin.x < (width - inset) / 2))
    }
    let distance = max(0, origin.x - point.x)
    // The accessible trailing margin can extend past the visible keyboard.
    // Anchor those pulls to the grip so the lock stays visible in one-hand mode.
    let inside = width - min(width, origin.x) - inset
    // Let the glass catch up gradually on inside starts. On the grip itself
    // it follows the finger after the first few points of travel.
    let start = previewDistance
    let pickup = min(1, max(0, (distance - start) / max(30, inside + 32)))
    let travel = max(0, distance - start + max(0, inside + 9 + start) * pickup)
    // Keep a neighboring-letter correction quiet. Reach full feedback at the
    // same physical lock point without jumping when the stroke is claimed.
    let response = source == .letter ? min(1, max(0, distance - start) / (reach - start)) : 1
    return .edgePull(EdgeMovement(travel: min(width - inset, travel * response),
                                  progress: min(1, distance / reach) * response,
                                  claimed: claimed, ready: ready, started: started))
  }
}

extension KeyboardSurfaceView {
  var thumbSpan: CGFloat { config.split ? (fieldWidth + config.handleWidth) / 2 : fieldWidth }

  func marginTouch(_ id: ObjectIdentifier, at point: CGPoint) -> EdgeTouch {
    // The host may deliver only the last part of a swipe from outside its bounds.
    // Keep normal tap drift on toolbar controls. Only the grip has no competing action.
    let toolbar = point.y < 0
    let reach = toolbar ? 56 : min(50, max(38, thumbSpan * 0.10))
    return EdgeTouch(id: id, origin: point, width: fieldWidth, inset: config.handleWidth,
                     height: bounds.height, source: .margin, claim: toolbar ? 16 : 4, reach: reach)
  }

  func considerEdgeTouch(_ touch: UITouch, at point: CGPoint) {
    guard fieldWidth - point.x <= EdgeTouch.startWidth(span: thumbSpan) else { return }
    if point.x >= keyWidth {
      edgeTouch = marginTouch(ObjectIdentifier(touch), at: point)
      return
    }
    guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning,
      let index = geometry.keyIndex(at: biased(point)) else { return }
    let key = geometry.keys[index]
    let claim: CGFloat
    let source: EdgeTouch.Source
    switch key.spec.kind {
    case .character:
      source = .letter
      claim = max(43, min(82, key.hit.width * 1.18))
    case .delete:
      source = .delete
      claim = 54
    case .returnKey, .blank, .globe:
      source = .action
      claim = 19
    default: return
    }
    // A clipped stroke can first appear on the last key. Preserve a whole
    // neighboring-key slide and the short word-delete gesture before taking it.
    let outer = keyWidth - point.x <= min(44, key.hit.width)
    let reach = outer ? max(claim + 8, 50)
      : max(claim + 12, min(88, max(64, thumbSpan * 0.18)))
    edgeTouch = EdgeTouch(
      id: ObjectIdentifier(touch), origin: point, width: fieldWidth, inset: config.handleWidth,
      height: bounds.height, source: source, claim: claim, reach: reach)
  }

  func moveEdgeTouch(_ touch: UITouch) -> Bool {
    moveEdgeTouch(ObjectIdentifier(touch), to: touch.location(in: self))
  }

  func moveEdgeTouch(_ id: ObjectIdentifier, to point: CGPoint) -> Bool {
    guard var edge = edgeTouch, edge.id == id else { return false }
    if !edge.claimed, let session = sessions[edge.id] {
      guard session.mode == .pending else {
        cancelEdgeTouch()
        return false
      }
      let upward = edge.origin.y - point.y
      if edge.source == .letter, upward >= swipeUpThreshold, upward > abs(edge.origin.x - point.x),
        !geometry.keys[session.startKey].spec.alternates.isEmpty {
        cancelEdgeTouch()
        openCallout(edge.id, viaHold: false, at: point)
        return true
      }
    }
    switch edge.update(at: point) {
    case .wait:
      edgeTouch = edge
      if edge.previewing {
        sessions[edge.id]?.hold?.cancel()
        onAction(edge.action(at: point))
      }
      // Never delete text speculatively while the same stroke could start dictation.
      return edge.source == .delete
    case .reject:
      if edge.source == .action { discardKey(edge.id) }
      cancelEdgeTouch()
      return false
    case .pull:
      discardKey(edge.id)
      edgeTouch = edge
      onAction(edge.action(at: point))
      return true
    }
  }

  func endEdgeTouch(_ touch: UITouch) -> Bool {
    guard let edge = edgeTouch, edge.id == ObjectIdentifier(touch) else { return false }
    _ = moveEdgeTouch(touch)
    guard let final = edgeTouch else { return false }
    edgeTouch = nil
    if final.claimed {
      onAction(.edgeRelease(locked: final.ready))
      return true
    }
    if final.previewing { onAction(.edgeRelease(locked: false)) }
    guard final.source == .delete || final.source == .action else { return false }
    let point = touch.location(in: self)
    let left = final.origin.x - point.x
    let vertical = abs(point.y - final.origin.y)
    // Let a slightly drifting backspace tap or hold use the ordinary key path.
    if final.source == .delete && !final.previewing { return false }
    guard final.previewing || !EdgeTouch.isActionTap(from: final.origin, to: point) else { return false }
    discardKey(final.id)
    if final.source == .delete && left >= KeyMetrics.wordSwipeStart && left > vertical {
      onAction(.deleteWord)
      feedback.select()
    }
    return true
  }

  func discardKey(_ id: ObjectIdentifier) {
    if let pending = sessions.removeValue(forKey: id) {
      finish(pending, identifier: id, end: .discarded)
    }
  }

  func cancelEdgeTouch() {
    guard let touch = edgeTouch else { return }
    edgeTouch = nil
    // A second finger must not turn a partly completed drag into Send or Delete.
    if touch.previewing, touch.source == .delete || touch.source == .action,
      sessions[touch.id]?.mode == .pending {
      discardKey(touch.id)
    }
    if touch.claimed || touch.previewing { onAction(.edgeRelease(locked: false)) }
  }
}
