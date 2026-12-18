import UIKit

/// Cursor trackpad, word delete and the alternates callout.
extension KeyboardSurfaceView {
  func moveCursor(_ identifier: ObjectIdentifier, to point: CGPoint) {
    guard var session = sessions[identifier] else { return }
    session.cursorRemainder += point.x - session.lastX
    session.lastX = point.x
    let steps = Int((session.cursorRemainder / KeyMetrics.cursorStep).rounded(.towardZero))
    if steps != 0 {
      session.cursorRemainder -= CGFloat(steps) * KeyMetrics.cursorStep
      session.emittedMoves += 1
      feedback.select()
      onAction(.move(steps))
    }
    sessions[identifier] = session
  }

  func moveWordDelete(_ identifier: ObjectIdentifier, to point: CGPoint) {
    guard var session = sessions[identifier] else { return }
    let travelled = session.start.x - point.x - KeyMetrics.wordSwipeStart
    let wanted = travelled < 0 ? 0 : Int(travelled / KeyMetrics.wordSwipeStep) + 1
    guard case .wordDelete(let done) = session.mode, wanted > done else { return }
    for _ in done..<wanted { onAction(.deleteWord) }
    feedback.select()
    session.mode = .wordDelete(steps: wanted)
    sessions[identifier] = session
  }

  // MARK: Alternates callout

  func openCallout(_ identifier: ObjectIdentifier, viaHold: Bool, at point: CGPoint?) {
    guard var session = sessions[identifier], session.mode == .pending else { return }
    let placed = geometry.keys[session.startKey]
    let uppercase = shift.isUppercase(parent: config.uppercase)
    let options = placed.spec.alternates.map {
      placed.spec.isCased ? KeyAlternates.cased($0, uppercase: uppercase) : $0
    }
    guard !options.isEmpty else { return }
    session.hold?.cancel()
    let popup = session.popup ?? acquirePopup()
    session.popup = popup
    popup.showCallout(
      options, over: placed.visual, in: bounds, topLimit: popupTopLimit(), selection: 0)
    // A diagonal flick should still pick the default alternate. Only a
    // deliberate lateral continuation selects another cell in the callout.
    session.defaultAlternateOnSwipe = !viaHold
    let selection = point.flatMap { alternateIndex(&session, popup: popup, at: $0.x) } ?? 0
    popup.setSelected(selection)
    session.mode = .callout(selection: selection)
    sessions[identifier] = session
    feedback.press(.control)
  }

  func moveCallout(_ identifier: ObjectIdentifier, to point: CGPoint) {
    guard var session = sessions[identifier], let popup = session.popup else { return }
    let key = geometry.keys[session.startKey]
    let selection = point.y > key.hit.maxY + 6 ? nil : alternateIndex(&session, popup: popup, at: point.x)
    guard case .callout(let current) = session.mode, current != selection else { return }
    session.mode = .callout(selection: selection)
    sessions[identifier] = session
    popup.setSelected(selection)
    if selection != nil { feedback.select() }
  }

  private func alternateIndex(_ session: inout TouchSession, popup: KeyPopupView, at position: CGFloat) -> Int? {
    if session.defaultAlternateOnSwipe && abs(position - session.start.x) <= swipeUpThreshold + 6 { return 0 }
    session.defaultAlternateOnSwipe = false
    return popup.nearestCell(toX: position)
  }
}
