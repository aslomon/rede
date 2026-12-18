import UIKit

/// Per-finger state. Sessions are keyed by `UITouch`, so two thumbs are fully independent.
struct TouchSession {
  enum Mode: Equatable {
    case pending
    case callout(selection: Int?)
    case cursor
    case wordDelete(steps: Int)
    case repeating
    case shiftHold
    case speaking
  }

  var start: CGPoint
  var startKey: Int
  var currentKey: Int
  var mode: Mode = .pending
  var lastX: CGFloat
  var cursorRemainder: CGFloat = 0
  var emittedMoves = 0
  var hold: Task<Void, Never>?
  var popup: KeyPopupView?
}

extension KeyboardSurfaceView {
  // MARK: Begin

  /// Rollover: a new finger commits every other finger still waiting on a typing key,
  /// so "h down, i down, i up, h up" types "hi" in the order the fingers landed.
  private func commitPendingTypingSessions() {
    for identifier in Array(sessions.keys) {
      guard let session = sessions[identifier], session.mode == .pending,
        geometry.keys[session.startKey].spec.isTypingKey,
        geometry.keys[session.currentKey].spec.isTypingKey
      else { continue }
      sessions.removeValue(forKey: identifier)
      finish(session, identifier: identifier, commit: true, liftPoint: nil)
    }
  }

  func handleBegan(_ touches: Set<UITouch>) {
    commitPendingTypingSessions()
    for touch in touches {
      let point = touch.location(in: self)
      guard let index = geometry.keyIndex(at: point), !geometry.keys[index].spec.isInert else {
        continue
      }
      let identifier = ObjectIdentifier(touch)
      sessions[identifier] = TouchSession(
        start: point, startKey: index, currentKey: index, lastX: point.x)
      press(index, for: identifier)
      startHold(for: identifier, key: index)
    }
  }

  private func press(_ index: Int, for identifier: ObjectIdentifier) {
    keyViews[index].isPressed = true
    feedback.tap()
    if geometry.keys[index].spec.kind == .shift { beginShiftHold(identifier) }
    showPreview(for: identifier, key: index)
  }

  private func startHold(for identifier: ObjectIdentifier, key index: Int) {
    let spec = geometry.keys[index].spec
    if spec.kind == .delete {
      sessions[identifier]?.hold = repeatOnMain(
        after: KeyMetrics.deleteRepeatDelay,
        interval: { $0 < 14 ? .milliseconds(80) : .milliseconds(210) },
        { [weak self] count in
          guard let self, var session = self.sessions[identifier],
            session.mode == .pending || session.mode == .repeating
          else { return }
          session.mode = .repeating
          self.sessions[identifier] = session
          self.onAction(count < 14 ? .delete : .deleteWord)
        })
    } else if spec.kind == .microphone, !config.recording {
      sessions[identifier]?.hold = scheduleOnMain(after: .milliseconds(210)) { [weak self] in
        guard let self, sessions[identifier]?.mode == .pending else { return }
        sessions[identifier]?.mode = .speaking
        feedback.select()
        onAction(.startSpeech)
      }
    } else if !spec.alternates.isEmpty {
      sessions[identifier]?.hold = scheduleOnMain(after: KeyMetrics.holdDelay) { [weak self] in
        self?.openCallout(identifier, viaHold: true, at: nil)
      }
    }
  }

  // MARK: Move

  func handleMoved(_ touches: Set<UITouch>) {
    for touch in touches {
      let identifier = ObjectIdentifier(touch)
      guard let session = sessions[identifier] else { continue }
      let point = touch.location(in: self)
      switch session.mode {
      case .pending: movePending(identifier, session, to: point)
      case .callout: moveCallout(identifier, to: point)
      case .cursor: moveCursor(identifier, to: point)
      case .wordDelete: moveWordDelete(identifier, to: point)
      case .repeating, .shiftHold, .speaking: break
      }
    }
  }

  private func movePending(
    _ identifier: ObjectIdentifier, _ session: TouchSession, to point: CGPoint
  ) {
    let spec = geometry.keys[session.startKey].spec
    let horizontal = point.x - session.start.x
    let vertical = point.y - session.start.y
    switch spec.kind {
    case .delete where -horizontal >= KeyMetrics.wordSwipeStart && abs(horizontal) > abs(vertical):
      session.hold?.cancel()
      sessions[identifier]?.mode = .wordDelete(steps: 0)
      moveWordDelete(identifier, to: point)
    case .space where abs(horizontal) >= KeyMetrics.cursorStart:
      session.hold?.cancel()
      sessions[identifier]?.mode = .cursor
      sessions[identifier]?.lastX = point.x
      setCursorMode(true)
      feedback.select()
    case _
    where !spec.alternates.isEmpty && -vertical >= swipeUpThreshold && -vertical > abs(horizontal) * 0.6:
      openCallout(identifier, viaHold: false, at: point)
    default:
      retarget(identifier, session, to: point)
    }
  }

  /// Release-over-adjacent: a sliding finger commits whichever typing key it ends on.
  private func retarget(_ identifier: ObjectIdentifier, _ session: TouchSession, to point: CGPoint) {
    guard geometry.keys[session.startKey].spec.isTypingKey,
      geometry.keys[session.startKey].spec.kind != .space,
      let target = geometry.keyIndex(at: point), target != session.currentKey,
      geometry.keys[target].spec.isTypingKey
    else { return }
    keyViews[session.currentKey].isPressed = false
    keyViews[target].isPressed = true
    sessions[identifier]?.currentKey = target
    sessions[identifier]?.hold?.cancel()
    showPreview(for: identifier, key: target)
  }

  private func moveCursor(_ identifier: ObjectIdentifier, to point: CGPoint) {
    guard var session = sessions[identifier] else { return }
    session.cursorRemainder += point.x - session.lastX
    session.lastX = point.x
    let steps = Int((session.cursorRemainder / KeyMetrics.cursorStep).rounded(.towardZero))
    if steps != 0 {
      session.cursorRemainder -= CGFloat(steps) * KeyMetrics.cursorStep
      session.emittedMoves += 1
      onAction(.move(steps))
    }
    sessions[identifier] = session
  }

  private func moveWordDelete(_ identifier: ObjectIdentifier, to point: CGPoint) {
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

  private func openCallout(_ identifier: ObjectIdentifier, viaHold: Bool, at point: CGPoint?) {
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
    let selection = point.flatMap { popup.nearestCell(toX: $0.x) } ?? 0
    popup.setSelected(selection)
    session.mode = .callout(selection: selection)
    sessions[identifier] = session
    feedback.select()
  }

  private func moveCallout(_ identifier: ObjectIdentifier, to point: CGPoint) {
    guard var session = sessions[identifier], let popup = session.popup else { return }
    let key = geometry.keys[session.startKey]
    let selection = point.y > key.hit.maxY + 6 ? nil : popup.nearestCell(toX: point.x)
    guard case .callout(let current) = session.mode, current != selection else { return }
    session.mode = .callout(selection: selection)
    sessions[identifier] = session
    popup.setSelected(selection)
    if selection != nil { feedback.select() }
  }

  // MARK: End

  func handleEnded(_ touches: Set<UITouch>) {
    for touch in touches {
      let identifier = ObjectIdentifier(touch)
      guard let session = sessions.removeValue(forKey: identifier) else { continue }
      finish(session, identifier: identifier, commit: true, liftPoint: touch.location(in: self))
    }
  }

  func handleCancelled(_ touches: Set<UITouch>) {
    for touch in touches {
      let identifier = ObjectIdentifier(touch)
      guard let session = sessions.removeValue(forKey: identifier) else { continue }
      finish(session, identifier: identifier, commit: false, liftPoint: nil)
    }
  }

  func cancelAllSessions() {
    let all = sessions
    sessions.removeAll()
    for (identifier, session) in all {
      finish(session, identifier: identifier, commit: false, liftPoint: nil)
    }
  }

  private var swipeUpThreshold: CGFloat {
    max(KeyMetrics.swipeUpDistance, bounds.height / 4 * KeyMetrics.swipeUpRowFraction)
  }

  private func finish(
    _ session: TouchSession, identifier: ObjectIdentifier, commit: Bool, liftPoint: CGPoint?
  ) {
    session.hold?.cancel()
    if let popup = session.popup { releasePopup(popup) }
    for index in [session.startKey, session.currentKey] where keyViews.indices.contains(index) {
      keyViews[index].isPressed = false
    }
    if session.mode == .speaking {
      let cancel = !commit || (liftPoint?.x ?? session.start.x) < session.start.x - 55
      onAction(cancel ? .cancelSpeech : .finishSpeech)
      return
    }
    if session.mode == .cursor { setCursorMode(false) }
    if identifier == heldShiftTouch { endShiftHold(commit: commit) }
    guard commit, keyViews.indices.contains(session.currentKey) else { return }
    commitTouch(session, at: liftPoint)
  }

  private func commitTouch(_ session: TouchSession, at liftPoint: CGPoint?) {
    switch session.mode {
    case .pending:
      // Typing keys commit where the finger lifts; function keys only if it is still on them.
      let spec = geometry.keys[session.currentKey].spec
      if spec.isTypingKey || liftPoint.flatMap({ geometry.keyIndex(at: $0) }) == session.startKey {
        perform(spec)
      }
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
}
