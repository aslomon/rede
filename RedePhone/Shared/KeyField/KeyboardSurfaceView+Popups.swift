import UIKit

extension KeyboardSurfaceView {
  // MARK: Popups

  func showPreview(for identifier: ObjectIdentifier, key index: Int) {
    guard page != .pad, case .character = geometry.keys[index].spec.kind,
      contents.indices.contains(index),
      let text = contents[index].text, var session = sessions[identifier]
    else { return }
    let popup = session.popup ?? acquirePopup()
    session.popup = popup
    sessions[identifier] = session
    popup.showPreview(
      text, over: geometry.keys[index].visual, in: bounds, topLimit: popupTopLimit())
  }

  func acquirePopup() -> KeyPopupView {
    let popup = popupPool.popLast() ?? KeyPopupView()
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
