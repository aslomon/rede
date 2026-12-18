import UIKit

extension KeyboardSurfaceView {
  // MARK: Popups

  /// Preview balloon above the key under the finger. Off when the owner turned previews off;
  /// moving onto a key without a glyph (space, delete) clears the previous balloon.
  func showPreview(for identifier: ObjectIdentifier, key index: Int) {
    guard config.previews, page != .pad, case .character = geometry.keys[index].spec.kind,
      contents.indices.contains(index), let text = contents[index].text,
      var session = sessions[identifier]
    else {
      dropPreview(for: identifier)
      return
    }
    let popup = session.popup ?? acquirePopup()
    session.popup = popup
    sessions[identifier] = session
    popup.showPreview(
      text, over: geometry.keys[index].visual, in: bounds, topLimit: popupTopLimit())
  }

  func dropPreview(for identifier: ObjectIdentifier) {
    guard let popup = sessions[identifier]?.popup else { return }
    sessions[identifier]?.popup = nil
    releasePopup(popup)
  }

  func acquirePopup() -> KeyPopupView {
    let popup = popupPool.popLast() ?? KeyPopupView()
    popup.scale = config.largerLetters ? 1.14 : 1
    popup.keyRadius = geometry.metrics.cornerRadius
    addSubview(popup)
    return popup
  }

  func releasePopup(_ popup: KeyPopupView) {
    popup.hide()
    popup.removeFromSuperview()
    popupPool.append(popup)
  }

  /// Highest y (in surface coordinates) a popup may reach: the top of the host window.
  func popupTopLimit() -> CGFloat {
    guard window != nil else { return 0 }
    return -max(0, convert(CGPoint.zero, to: nil).y) + 2
  }

  func setCursorMode(_ active: Bool) {
    isCursorMode = active
    for (index, view) in keyViews.enumerated() where geometry.keys[index].spec.kind != .space {
      view.setDimmed(active)
    }
  }
}
