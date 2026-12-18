import UIKit

/// The held waveform: `.startSpeech` on a 175 ms hold, `.speechDrag` while the finger slides, and on release
/// neutral → `.finishSpeech`, right → `.cancelSpeech`, left → `.lockSpeech` (the dictation stays open).
/// A touch interrupted by the system or a teardown always ends in `.cancelSpeech`.
extension KeyboardSurfaceView {
  /// Zone for a horizontal offset: -1 left (lock), 0 neutral, 1 right (cancel). Entering needs the engage
  /// travel of that side; leaving needs the finger to come back inside the (proportionally smaller) release
  /// travel, so it cannot flicker.
  static func speechZone(offset: CGFloat, from current: Int, engage: (left: CGFloat, right: CGFloat))
    -> Int {
    let ratio = KeyMetrics.speechRelease / KeyMetrics.speechEngage
    if offset <= -engage.left { return -1 }
    if offset >= engage.right { return 1 }
    if current == -1, offset <= -engage.left * ratio { return -1 }
    if current == 1, offset >= engage.right * ratio { return 1 }
    return 0
  }

  /// The 56 pt travel shrinks when the screen edge is closer than that (right-hand pad column, narrow fields).
  private func speechEngage(from startX: CGFloat) -> (left: CGFloat, right: CGFloat) {
    let originX = window == nil ? startX : convert(CGPoint(x: startX, y: 0), to: nil).x
    let width = window?.bounds.width ?? bounds.width
    let reach = { (room: CGFloat) in min(KeyMetrics.speechEngage, max(room - 10, 20)) }
    return (reach(originX), reach(width - originX))
  }

  func beginSpeech(_ identifier: ObjectIdentifier) {
    guard var session = sessions[identifier], session.mode == .pending else { return }
    session.mode = .speaking
    session.speechZone = 0
    session.speechEngage = speechEngage(from: session.start.x)
    sessions[identifier] = session
    feedback.press(.anchor)
    onAction(.startSpeech)
    // The finger may already have slid before the hold fired.
    updateSpeechZone(identifier, atX: session.latestX)
  }

  /// Report continuous movement while keeping the discrete zone stable near each threshold.
  func updateSpeechZone(_ identifier: ObjectIdentifier, atX position: CGFloat) {
    guard var session = sessions[identifier], session.mode == .speaking else { return }
    let zone = Self.speechZone(
      offset: position - session.start.x, from: session.speechZone, engage: session.speechEngage)
    let distance = position - session.start.x
    let reach = distance < 0 ? session.speechEngage.left : session.speechEngage.right
    session.speechZone = zone
    sessions[identifier] = session
    onAction(.speechDrag(zone, max(-1, min(1, distance / reach))))
  }

  func finishSpeech(_ session: TouchSession, end: TouchEnd) {
    var zone = session.speechZone
    if let position = end.point?.x {
      let final = Self.speechZone(
        offset: position - session.start.x, from: zone, engage: session.speechEngage)
      if final != zone {
        zone = final
        onAction(.speechDrag(final, CGFloat(final)))
      }
    }
    switch end {
    case .lifted, .committedEarly:
      release(zone: zone)
    case .interrupted, .discarded:
      // Lock belongs to a release. A touch the system took away, or a teardown, must never leave a
      // dictation running without a release and without an event.
      onAction(.cancelSpeech)
    }
  }

  private func release(zone: Int) {
    switch zone {
    case -1:
      onAction(.lockSpeech)
    case 1:
      onAction(.cancelSpeech)
    default:
      onAction(.finishSpeech)
    }
  }
}
