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

/// A pending key and its edge candidate share a finger. Only one can ever commit.
struct EdgeTouch {
  let id: ObjectIdentifier
  let origin: CGPoint
  let width: CGFloat
  let inset: CGFloat
  let height: CGFloat
  let claim: CGFloat
  let reach: CGFloat
  var previewing = false
  var claimed = false
  var ready = false
  var started = false

  enum Decision { case wait, reject, pull }

  mutating func update(at point: CGPoint) -> Decision {
    let travel = origin.x - point.x
    if !claimed {
      let vertical = abs(point.y - origin.y)
      if travel < -9 || (vertical > 12 && vertical * 1.5 > travel) { return .reject }
      guard travel >= claim, travel >= vertical * 1.5 else {
        if travel > 10, travel >= vertical * 1.5 { previewing = true }
        return .wait
      }
      claimed = true
    }
    ready = travel >= reach - (ready ? 18 : 0)
    started = started || ready
    return .pull
  }

  /// The boundary follows position, independently of whether the lock is armed.
  /// Pick up the extra gap of an inside start gradually to avoid a jump on takeover.
  func action(at point: CGPoint) -> KeyAction {
    let distance = max(0, origin.x - point.x)
    let inside = width - origin.x - inset
    let pickup = min(1, max(0, (distance - 10) / 58))
    let open = distance + (inside + 9) * pickup
    let travel = inside > 0 ? min(open, max(0, distance - 10) * 1.4 + (inside + 9) * pickup) : open
    return .edgePull(EdgeMovement(travel: min(width - inset, travel), progress: min(1, distance / reach),
                                  claimed: claimed, ready: ready, started: started))
  }
}

extension KeyboardSurfaceView {
  func considerEdgeTouch(_ touch: UITouch, at point: CGPoint) {
    let inside = keyWidth - point.x
    let span = config.split ? (bounds.width + config.handleWidth) / 2 : bounds.width
    guard inside <= min(54, max(38, span * 0.115)) else { return }
    var claim: CGFloat = 5
    if inside > 0 {
      guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning,
        let index = geometry.keyIndex(at: biased(point)) else { return }
      let key = geometry.keys[index]
      switch key.spec.kind {
      case .character: claim = max(42, key.hit.width * 1.18)
      case .returnKey, .blank: claim = 25
      default: return
      }
    }
    edgeTouch = EdgeTouch(
      id: ObjectIdentifier(touch), origin: point, width: bounds.width, inset: config.handleWidth,
      height: bounds.height, claim: claim, reach: min(172, max(104, span * 0.36)))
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
      if edge.previewing { onAction(edge.action(at: point)) }
      return false
    case .reject:
      cancelEdgeTouch()
      return false
    case .pull:
      if let pending = sessions.removeValue(forKey: edge.id) {
        finish(pending, identifier: edge.id, end: .discarded)
      }
      edgeTouch = edge
      onAction(edge.action(at: point))
      return true
    }
  }

  func endEdgeTouch(_ touch: UITouch) -> Bool {
    guard let edge = edgeTouch, edge.id == ObjectIdentifier(touch) else { return false }
    guard moveEdgeTouch(touch), let final = edgeTouch else {
      cancelEdgeTouch()
      return false
    }
    edgeTouch = nil
    onAction(.edgeRelease(locked: final.ready))
    return true
  }

  func cancelEdgeTouch() {
    guard let touch = edgeTouch else { return }
    edgeTouch = nil
    if touch.claimed || touch.previewing { onAction(.edgeRelease(locked: false)) }
  }
}
