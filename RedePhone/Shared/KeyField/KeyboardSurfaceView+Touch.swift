import UIKit

extension KeyboardSurfaceView {
  // MARK: Hit points and guards

  /// Thumbs land a little below the glyph they aim at, so hit tests use a point lifted by a fixed 2 pt.
  /// Gesture origins and deliberate slides always use this geometric position.
  func biased(_ point: CGPoint) -> CGPoint {
    CGPoint(x: point.x, y: point.y - KeyMetrics.touchBiasY)
  }

  var isHoldingSpeech: Bool { sessions.values.contains { $0.mode == .speaking } }

  /// While the held waveform is down, or a recording runs, only the microphone key answers.
  func accepts(_ spec: KeySpec) -> Bool {
    if isHoldingSpeech { return false }
    return !config.recording || spec.kind == .microphone
  }

  var swipeUpThreshold: CGFloat {
    max(KeyMetrics.swipeUpDistance, geometry.rowHeight * KeyMetrics.swipeUpRowFraction)
  }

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
      finish(session, identifier: identifier, end: .committedEarly)
    }
  }

  // Both entry paths can roll over a pending letter. Held keys keep their gestures.
  var canBeginPull: Bool {
    if let edgeTouch, edgeTouch.claimed || edgeTouch.source != .letter { return false }
    return sessions.values.allSatisfy {
      $0.mode == .pending && geometry.keys[$0.startKey].spec.isCased
    }
  }

  func beginBorderPull(_ candidate: EdgeTouch) {
    cancelEdgeTouch()
    commitPendingTypingSessions()
    edgeTouch = candidate
  }

  func handleBegan(_ touches: Set<UITouch>) {
    if edgeTouch?.claimed == true { return }
    // Inside the extension the root already tracks the grip, even if this raw
    // view touch arrives after its first movement. The editor owns its own grip.
    let touches = touches.filter { border?.owns($0) != true }
    guard !touches.isEmpty else { return }
    border?.yieldToTyping()
    let mayPull = touches.count == 1 && canBeginPull
    if edgeTouch != nil { cancelEdgeTouch() }
    for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
      // Committing a preceding space or a page toggle can change the number of keys.
      let point = touch.location(in: self)
      if config.handleWidth > 0 {
        if mayPull && !config.recording { considerEdgeTouch(touch, at: point) }
        if point.x >= keyWidth {
          if mayPull { commitPendingTypingSessions() }
          continue
        }
      }
      guard let first = geometry.keyIndex(at: biased(point)), accepts(geometry.keys[first].spec) else { continue }
      feedback.warmUp()
      commitPendingTypingSessions()
      guard let index = geometry.keyIndex(at: biased(point)),
        !geometry.keys[index].spec.isInert, accepts(geometry.keys[index].spec)
      else { continue }
      begin(ObjectIdentifier(touch), at: point, key: index, time: touch.timestamp)
    }
  }

  private func begin(_ identifier: ObjectIdentifier, at point: CGPoint, key index: Int, time: TimeInterval) {
    var session = TouchSession(start: point, startKey: index)
    // Rollover has committed the previous letter. Ask for the current word now,
    // without waiting for the next SwiftUI update. Holds use the physical key.
    let spec = geometry.keys[index].spec
    let previous = lastLetterDown
    lastLetterDown = page == .letters && spec.isCased ? time : nil
    if page == .letters, spec.isCased || spec.kind == .character("."),
      !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning {
      let model = prediction()
      let fast = spec.isCased && model != .none && previous.map { (0...0.21).contains(time - $0) } == true
      if fast { session.quickRollUntil = time + 0.13 }
      session.currentKey = model.resolve(index, at: biased(point), in: geometry, fast: fast)
      // Apply the same thumb-drift allowance on either side of a letter seam.
      // A raw hit a fraction inside the right key should be just as stable.
      session.stableLanding = spec.isCased || session.currentKey != index
    }
    sessions[identifier] = session
    press(session.currentKey, for: identifier)
    if case .page(let target) = geometry.keys[index].spec.kind, canPeek(to: target) {
      beginPageSlide(identifier, to: target)
    } else {
      startHold(for: identifier, key: index)
    }
  }

  private func press(_ index: Int, for identifier: ObjectIdentifier) {
    let spec = geometry.keys[index].spec
    keyViews[index].isPressed = true
    feedback.press(spec.haptic)
    if spec.kind == .shift { beginShiftHold(identifier) }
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
          self.feedback.select()
          self.onAction(count < 14 ? .delete : .deleteWord)
        })
    } else if spec.kind == .microphone, !config.recording {
      sessions[identifier]?.hold = scheduleOnMain(after: KeyMetrics.speechHoldDelay) { [weak self] in
        self?.beginSpeech(identifier)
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
      if moveEdgeTouch(touch) { continue }
      let identifier = ObjectIdentifier(touch)
      guard let session = sessions[identifier] else { continue }
      let point = touch.location(in: self)
      sessions[identifier]?.latestX = point.x
      switch session.mode {
      case .pending: movePending(identifier, session, to: point, time: touch.timestamp)
      case .callout: moveCallout(identifier, to: point)
      case .cursor: moveCursor(identifier, to: point)
      case .wordDelete: moveWordDelete(identifier, to: point)
      case .speaking: updateSpeechZone(identifier, atX: point.x)
      case .pageSlide: movePageSlide(identifier, to: point)
      case .repeating, .shiftHold: break
      }
    }
  }

  private func movePending(
    _ identifier: ObjectIdentifier, _ session: TouchSession, to point: CGPoint, time: TimeInterval
  ) {
    let spec = geometry.keys[session.startKey].spec
    let horizontal = point.x - session.start.x
    let vertical = point.y - session.start.y
    switch spec.kind {
    case .returnKey where !config.showsMicrophone && !EdgeTouch.isActionTap(from: session.start, to: point):
      // A second thumb can prevent edge recognition. A drag must still disarm
      // Send, even if it reverses and lifts exactly where it started.
      discardKey(identifier)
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
    where !spec.alternates.isEmpty && edgeTouch?.id != identifier && -vertical >= swipeUpThreshold
      && -vertical > abs(horizontal) * 0.6:
      openCallout(identifier, viaHold: false, at: point)
    default:
      retarget(identifier, session, to: point, time: time)
    }
  }

  /// Release-over-adjacent: a sliding finger commits whichever typing key it ends on.
  /// The finger keeps its key until it is clearly past the edge (see `KeyGeometry.keyIndex(at:preferring:)`).
  private func retarget(
    _ identifier: ObjectIdentifier, _ session: TouchSession, to point: CGPoint, time: TimeInterval
  ) {
    // Measure drift from the actual touchdown, even for a tap several points
    // across the border. Once a slide takes over, only geometry applies.
    if session.stableLanding {
      let pitch = geometry.keys[session.startKey].visual.width + geometry.metrics.gap
      // Allow a quick thumb roll after landing. A longer correction slide still retargets.
      let drift = time < session.quickRollUntil ? min(13, pitch * 0.36) : min(10, pitch * 0.28)
      if abs(point.x - session.start.x) <= drift,
        abs(point.y - session.start.y) <= min(11, geometry.rowHeight * 0.23) { return }
      sessions[identifier]?.stableLanding = false
    }
    guard geometry.keys[session.startKey].spec.isTypingKey,
      geometry.keys[session.startKey].spec.kind != .space,
      let target = geometry.keyIndex(at: biased(point), preferring: session.currentKey),
      target != session.currentKey, geometry.keys[target].spec.isTypingKey
    else { return }
    keyViews[session.currentKey].isPressed = false
    keyViews[target].isPressed = true
    sessions[identifier]?.currentKey = target
    sessions[identifier]?.hold?.cancel()
    feedback.select()
    showPreview(for: identifier, key: target)
  }
}
