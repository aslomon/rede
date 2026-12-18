import UIKit

/// One-touch 123: put a finger on a page toggle, the page opens at once, slide to a key and lift —
/// the key is typed and the keyboard returns to where it was. Lifting on the toggle itself (a plain tap) stays.
extension KeyboardSurfaceView {
  /// Only the alphabet and the two symbol pages peek, and only into a symbol page.
  func canPeek(to target: KeyPage) -> Bool {
    guard !config.recording, target == .numbers || target == .symbols else { return false }
    return page == .letters || page == .numbers || page == .symbols
  }

  func beginPageSlide(_ identifier: ObjectIdentifier, to target: KeyPage) {
    sessions[identifier]?.hold?.cancel()
    sessions[identifier]?.mode = .pageSlide(home: page)
    // The rebuild keeps this session and `remapSurvivingSessions` moves it onto the new page's toggle.
    switchPage(target)
  }

  func movePageSlide(_ identifier: ObjectIdentifier, to point: CGPoint) {
    guard var session = sessions[identifier] else { return }
    let hit = geometry.keyIndex(at: biased(point), preferring: session.currentKey)
    // Off the keys: fall back to the toggle, which means "stay on this page".
    let next = hit.flatMap { slideTarget(geometry.keys[$0].spec) ? $0 : nil } ?? session.startKey
    guard next != session.currentKey, geometry.keys.indices.contains(next) else { return }
    if keyViews.indices.contains(session.currentKey) { keyViews[session.currentKey].isPressed = false }
    keyViews[next].isPressed = true
    session.currentKey = next
    sessions[identifier] = session
    feedback.select()
    showPreview(for: identifier, key: next)
  }

  private func slideTarget(_ spec: KeySpec) -> Bool {
    switch spec.kind {
    case .spacer, .blank, .category: false
    default: true
    }
  }

  func finishPageSlide(_ session: TouchSession, home: KeyPage, end: TouchEnd) {
    guard let point = end.point else {
      // Interrupted or torn down: never leave the keyboard on a page that was only a peek.
      if page != home { switchPage(home) }
      return
    }
    let landed = geometry.keyIndex(at: biased(point), preferring: session.currentKey)
    guard let landed, landed != session.startKey else { return }  // lifted on the toggle: stay
    let spec = geometry.keys[landed].spec
    guard slideTarget(spec) else { return }
    let before = page
    perform(spec)
    // A key that changed the page itself (#+=, abc, emoji, space on 123) decides where we end up.
    if page == before { switchPage(home) }
  }
}
