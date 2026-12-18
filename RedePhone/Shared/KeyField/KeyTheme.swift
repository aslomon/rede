import UIKit

/// Geometry and timing constants shared by the key field.
enum KeyMetrics {
  static let sideMargin: CGFloat = 3
  static let horizontalGap: CGFloat = 4
  static let verticalGap: CGFloat = 6
  static let topInset: CGFloat = 3
  static let bottomInset: CGFloat = 3
  static let cornerRadius: CGFloat = 13
  /// "Larger letters": faces grow into the gaps, hit areas are unchanged (they already meet).
  static let largeSideMargin: CGFloat = 1.5
  static let largeHorizontalGap: CGFloat = 2
  static let largeVerticalGap: CGFloat = 3.5
  static let largeCornerRadius: CGFloat = 11
  /// From this width on, ü ö ä ß get their own keys instead of living behind swipe-up.
  static let dedicatedUmlautWidth: CGFloat = 380
  /// Minimum width for the two-thumb split layout.
  static let splitWidth: CGFloat = 560
  static let splitGapFraction: CGFloat = 0.105
  static let minHeight: CGFloat = 156
  static let maxHeight: CGFloat = 196

  // MARK: Touch precision (purely geometric, never language-aware)

  /// Thumbs land slightly below the glyph they aim at; hit points are lifted by this much.
  static let touchBiasY: CGFloat = 2
  /// A sliding finger keeps its key until it is this far (fraction of the key width / row height) past the edge.
  static let stickyX: CGFloat = 0.2
  static let stickyY: CGFloat = 0.18

  // MARK: Gestures

  static let swipeUpDistance: CGFloat = 14
  /// Swipe-up distance as a fraction of the row height (whichever is larger wins).
  static let swipeUpRowFraction: CGFloat = 0.55
  static let holdDelay: Duration = .milliseconds(360)
  static let speechHoldDelay: Duration = .milliseconds(175)
  static let deleteRepeatDelay: Duration = .milliseconds(380)
  static let cursorStart: CGFloat = 20
  static let cursorStep: CGFloat = 9
  static let wordSwipeStart: CGFloat = 26
  static let wordSwipeStep: CGFloat = 46
  static let doubleShiftWindow: TimeInterval = 0.35
  /// Horizontal travel of the held waveform that arms lock (left) or cancel (right) …
  static let speechEngage: CGFloat = 56
  /// … and the travel it falls back below before the zone is left again.
  static let speechRelease: CGFloat = 38

  /// Height of the classic four rows at a given width, clamped to 156…196 pt.
  static func baseHeight(forWidth width: CGFloat) -> CGFloat {
    guard width.isFinite, width > 0 else { return 180 }
    // Wide containers (landscape phones, iPad) get a calmer 168 pt instead of the tallest size.
    if width >= splitWidth { return 168 }
    return min(max((width * 0.46).rounded(), minHeight), maxHeight)
  }

  /// One row of the four-row field.
  static func rowHeight(forWidth width: CGFloat) -> CGFloat { baseHeight(forWidth: width) / 4 }

  /// Total height: four rows, plus one more when the number row is on.
  static func height(forWidth width: CGFloat, numberRow: Bool = false) -> CGFloat {
    let base = baseHeight(forWidth: width)
    return numberRow ? base + base / 4 : base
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
  static let popupStroke = UIColor.separator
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

@MainActor
enum KeyMotion {
  /// Press-in / release timings: short and interruptible (DESIGN.md: 100–190 ms).
  static let pressIn: TimeInterval = 0.05
  static let release: TimeInterval = 0.16
  static let popupIn: TimeInterval = 0.11
  static var reduced: Bool { UIAccessibility.isReduceMotionEnabled }
}
