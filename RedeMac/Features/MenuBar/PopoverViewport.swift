import SwiftUI

/// The hosting view's ideal height follows the page until its scroll area reaches the screen limit.
struct PopoverViewport<Content: View, Footer: View>: View {
  let availableHeight: CGFloat
  var preferredHeight: CGFloat?
  @ViewBuilder let content: () -> Content
  @ViewBuilder let footer: () -> Footer

  var body: some View {
    let fixedHeight = preferredHeight.map { min($0, availableHeight) }
    VStack(spacing: 0) {
      content()
      footer()
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
    }
    .frame(width: 410)
    .frame(minHeight: fixedHeight, maxHeight: fixedHeight ?? availableHeight, alignment: .top)
    .fixedSize(horizontal: false, vertical: true)
  }
}

@Observable
final class PopoverPresentation {
  static let settingsHeight: CGFloat = 600
  private static let arrowClearance: CGFloat = 24

  var heightLimit: CGFloat = 500
  var openingCount = 0

  /// The status item may be above the visible frame or on a display with a non-zero origin.
  static func availableHeight(visibleFrame: CGRect, anchor: CGRect) -> CGFloat {
    let top = min(visibleFrame.maxY, anchor.minY)
    return max(1, floor(top - visibleFrame.minY - arrowClearance))
  }
}
