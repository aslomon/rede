import UIKit

/// Geometry and timing constants shared by the key field.
enum KeyMetrics {
  static let sideMargin: CGFloat = 3
  static let horizontalGap: CGFloat = 4
  static let verticalGap: CGFloat = 6
  static let topInset: CGFloat = 3
  static let bottomInset: CGFloat = 3
  static let cornerRadius: CGFloat = 13
  /// From this width on, ü ö ä ß get their own keys instead of living behind swipe-up.
  static let dedicatedUmlautWidth: CGFloat = 380
  /// Minimum width for the two-thumb split layout.
  static let splitWidth: CGFloat = 560
  static let splitGapFraction: CGFloat = 0.13
  static let minHeight: CGFloat = 156
  static let maxHeight: CGFloat = 196

  static let swipeUpDistance: CGFloat = 14
  /// Swipe-up distance as a fraction of the row height (whichever is larger wins).
  static let swipeUpRowFraction: CGFloat = 0.55
  static let holdDelay: Duration = .milliseconds(360)
  static let deleteRepeatDelay: Duration = .milliseconds(380)
  static let cursorStart: CGFloat = 20
  static let cursorStep: CGFloat = 9
  static let wordSwipeStart: CGFloat = 26
  static let wordSwipeStep: CGFloat = 46
  static let doubleShiftWindow: TimeInterval = 0.35

  /// Total height for a given width: four rows, clamped to 156…196 pt.
  static func height(forWidth width: CGFloat) -> CGFloat {
    guard width.isFinite, width > 0 else { return 180 }
    // Wide containers (landscape phones, iPad) get a calmer 168 pt instead of the tallest size.
    if width >= splitWidth { return 168 }
    return min(max((width * 0.46).rounded(), minHeight), maxHeight)
  }
}

/// Brand and system colors. Everything is a dynamic `UIColor`; CGColors are re-resolved on trait change.
enum KeyPalette {
  static let violet = UIColor(red: 110 / 255, green: 86 / 255, blue: 248 / 255, alpha: 1)
  static let violetPressed = UIColor(red: 90 / 255, green: 68 / 255, blue: 226 / 255, alpha: 1)
  static let ink = UIColor(red: 14 / 255, green: 11 / 255, blue: 26 / 255, alpha: 1)
  /// Only ever drawn on `ink`.
  static let lime = UIColor(red: 204 / 255, green: 1, blue: 26 / 255, alpha: 1)

  static let letterFill = UIColor.clear
  static let functionFill = UIColor.label.withAlphaComponent(0.065)
  static let actionFill = violet
  static let actionText = UIColor.white
  static let shadow = UIColor.clear
  static let popupFill = UIColor.secondarySystemBackground
  static let glyph = UIColor.label
}

enum KeyFont {
  /// SF Rounded at the given size and weight.
  static func rounded(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
    let base = UIFont.systemFont(ofSize: size, weight: weight)
    guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
    return UIFont(descriptor: descriptor, size: size)
  }
}

/// Haptics and the system keyboard click. Haptics need Full Access in an extension; they fail silently otherwise.
@MainActor
final class KeyFeedback {
  var enabled = true
  private let impact: UIImpactFeedbackGenerator
  private let selection: UISelectionFeedbackGenerator

  init(view: UIView) {
    impact = UIImpactFeedbackGenerator(style: .light, view: view)
    selection = UISelectionFeedbackGenerator(view: view)
    impact.prepare()
  }

  func tap() {
    guard enabled else { return }
    impact.impactOccurred(intensity: 0.55)
    impact.prepare()
    UIDevice.current.playInputClick()
  }

  func select() {
    guard enabled else { return }
    selection.selectionChanged()
    selection.prepare()
  }
}
