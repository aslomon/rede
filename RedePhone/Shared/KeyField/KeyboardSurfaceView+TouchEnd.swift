import UIKit

extension KeyboardSurfaceView {
  // MARK: End

  func handleEnded(_ touches: Set<UITouch>) {
    for touch in touches {
      if endEdgeTouch(touch) { continue }
      let identifier = ObjectIdentifier(touch)
      guard let session = sessions.removeValue(forKey: identifier) else { continue }
      finish(session, identifier: identifier, end: .lifted(touch.location(in: self)))
    }
  }

  func handleCancelled(_ touches: Set<UITouch>) {
    for touch in touches {
      let identifier = ObjectIdentifier(touch)
      if edgeTouch?.id == identifier { cancelEdgeTouch() }
      guard let session = sessions.removeValue(forKey: identifier) else { continue }
      finish(session, identifier: identifier, end: .interrupted)
    }
  }

  func cancelAllSessions() {
    lastLetterDown = nil
    cancelEdgeTouch()
    cancelSessions { _ in true }
  }

  /// Ends every session the predicate picks, without committing it.
  func cancelSessions(where matches: (TouchSession) -> Bool) {
    let doomed = sessions.filter { matches($0.value) }
    for identifier in doomed.keys { sessions.removeValue(forKey: identifier) }
    for (identifier, session) in doomed { finish(session, identifier: identifier, end: .discarded) }
  }

  /// A rebuild replaced every key view and index: point surviving sessions at the matching key of the new page.
  func remapSurvivingSessions() {
    for (identifier, var session) in sessions where session.survivesRebuild {
      let match: Int?
      switch session.mode {
      case .speaking: match = geometry.keys.firstIndex { $0.spec.kind == .microphone }
      case .pageSlide(let home): match = geometry.keys.firstIndex { $0.spec.kind == .page(home) }
      default: match = nil
      }
      let key = match ?? min(session.startKey, max(geometry.keys.count - 1, 0))
      session.startKey = key
      session.currentKey = key
      sessions[identifier] = session
      if keyViews.indices.contains(key) { keyViews[key].isPressed = true }
    }
  }

  func finish(_ session: TouchSession, identifier: ObjectIdentifier, end: TouchEnd) {
    session.hold?.cancel()
    if let popup = session.popup { releasePopup(popup) }
    for index in [session.startKey, session.currentKey] where keyViews.indices.contains(index) {
      keyViews[index].isPressed = false
    }
    switch session.mode {
    case .speaking:
      finishSpeech(session, end: end)
      return
    case .pageSlide(let home):
      finishPageSlide(session, home: home, end: end)
      return
    case .cursor:
      setCursorMode(false)
    default:
      break
    }
    if identifier == heldShiftTouch { endShiftHold(commit: end.commits) }
    guard end.commits, geometry.keys.indices.contains(session.currentKey) else { return }
    commitTouch(session, at: end.point)
  }

  private func commitTouch(_ session: TouchSession, at liftPoint: CGPoint?) {
    switch session.mode {
    case .pending:
      // Typing keys commit where the finger lifts; function keys only if it is still on them.
      let spec = geometry.keys[session.currentKey].spec
      if spec.isTypingKey || stillOnStartKey(session, liftPoint) { perform(spec) }
    case .cursor:
      // A drag that never moved the cursor was just a slightly sloppy space tap.
      if session.emittedMoves == 0 { perform(geometry.keys[session.startKey].spec) }
    case .callout(let selection):
      let spec = geometry.keys[session.startKey].spec
      guard let selection, selection < spec.alternates.count else {
        perform(spec)
        return
      }
      let value = spec.alternates[selection]
      emitInsert(
        spec.isCased
          ? KeyAlternates.cased(value, uppercase: shift.isUppercase(parent: config.uppercase))
          : value)
    default:
      break
    }
  }

  private func stillOnStartKey(_ session: TouchSession, _ liftPoint: CGPoint?) -> Bool {
    guard let liftPoint else { return false }
    // A quick swipe may arrive as a lift without any intermediate move events.
    if !config.showsMicrophone, geometry.keys[session.startKey].spec.kind == .returnKey,
      !EdgeTouch.isActionTap(from: session.start, to: liftPoint) { return false }
    return geometry.keyIndex(at: biased(liftPoint), preferring: session.startKey) == session.startKey
  }
}
