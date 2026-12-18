import UIKit

/// A live position is independent from the lock. Never round it to the commit threshold.
public struct EdgeMovement: Equatable, Sendable {
  let travel: CGFloat
  let progress: CGFloat
  let claimed: Bool
  let ready: Bool
  let started: Bool

  static let resting = EdgeMovement(travel: 0, progress: 0, claimed: false, ready: false, started: false)
}

/// The grip is a visual hint. The gesture can begin across the right third of the keys.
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

  static func startWidth(span: CGFloat) -> CGFloat { min(185, max(116, span * 0.35)) }

  static func isActionTap(from start: CGPoint, to point: CGPoint) -> Bool {
    abs(point.x - start.x) <= 15 && abs(point.y - start.y) <= 18
  }

  mutating func update(at point: CGPoint) -> Decision {
    let travel = origin.x - point.x
    if !claimed {
      let vertical = abs(point.y - origin.y)
      // A thumb can arrive obliquely from outside the display. Once it is moving
      // left, keep following its horizontal position even if it curves up or down.
      if source != .margin && !previewing && (travel < -16 || vertical > max(22, travel * 1.25)) {
        return .reject
      }
      let horizontal = previewing || travel >= vertical * (source == .margin ? 0.55 : 0.95)
      guard horizontal, travel >= claim else {
        let previewDistance = source == .delete ? KeyMetrics.wordSwipeStart : 13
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
    let distance = max(0, origin.x - point.x)
    let inside = width - origin.x - inset
    // A short stroke on backspace still means one word. Pick up the glass
    // from there instead of jumping to the current finger position.
    let start: CGFloat = source == .margin ? 0 : source == .delete ? claim - 6 : 13
    let pickup = min(1, max(0, (distance - start) / min(98, reach - start)))
    let travel = max(0, distance - start + (inside + 9 + start) * pickup)
    return .edgePull(EdgeMovement(travel: min(width - inset, travel), progress: min(1, distance / reach),
                                  claimed: claimed, ready: ready, started: started))
  }
}

extension KeyboardSurfaceView {
  func considerEdgeTouch(_ touch: UITouch, at point: CGPoint) {
    let span = config.split ? (fieldWidth + config.handleWidth) / 2 : fieldWidth
    guard fieldWidth - point.x <= EdgeTouch.startWidth(span: span) else { return }
    var claim: CGFloat = 4
    var source = EdgeTouch.Source.margin
    if point.x < keyWidth {
      guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning,
        let index = geometry.keyIndex(at: biased(point)) else { return }
      let key = geometry.keys[index]
      switch key.spec.kind {
      case .character:
        source = .letter
        claim = max(43, min(82, key.hit.width * 1.18))
      case .delete:
        source = .delete
        claim = 66
      case .returnKey, .blank, .globe:
        source = .action
        claim = 19
      default: return
      }
    }
    let credit = min(32, max(0, keyWidth - point.x) * 0.32)
    let reach = max(96, min(172, max(104, span * 0.36)) - credit)
    edgeTouch = EdgeTouch(
      id: ObjectIdentifier(touch), origin: point, width: fieldWidth, inset: config.handleWidth,
      height: bounds.height, source: source, claim: claim, reach: reach)
  }

  func moveEdgeTouch(_ touch: UITouch) -> Bool {
    guard var edge = edgeTouch, edge.id == ObjectIdentifier(touch) else { return false }
    let point = touch.location(in: self)
    if !edge.claimed, let session = sessions[edge.id], session.mode != .pending {
      cancelEdgeTouch()
      return false
    }
    switch edge.update(at: point) {
    case .wait:
      edgeTouch = edge
      if edge.previewing {
        sessions[edge.id]?.hold?.cancel()
        if edge.source != .delete { onAction(edge.action(at: point)) }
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
