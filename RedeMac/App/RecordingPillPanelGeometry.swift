import AppKit
import SwiftUI

/// Window contract of the floating pill panel: how much transparent room the hosted SwiftUI
/// shadows get, where the panel sits, and how the hosting view is anchored.
///
/// The panel has no AppKit shadow (`hasShadow = false`), so the only shadows are the SwiftUI/Liquid
/// Glass ones drawn INSIDE the hosting view. The panel bounds clip them, hence the margins below.
enum RecordingPillPanelGeometry {
  /// A Gaussian shadow (sigma = radius / 2) is invisible at 3 sigma = 1.5 x its radius.
  private static let shadowFalloff: CGFloat = 1.5
  /// Distance from the top of the visible frame to the capsule's top edge.
  static let capsuleTopGap: CGFloat = 20
  private static let minimumSize = NSSize(width: 160, height: 44)

  /// Transparent room around the capsule/card. The top margin is capped by `capsuleTopGap` so the
  /// panel never reaches into the menu bar / notch area; the card shadow is already below 1% of its
  /// peak there because the shadow is offset downwards.
  static var margins: EdgeInsets {
    let reach = (LiquidGlass.pillCardShadowRadius * shadowFalloff).rounded(.up)
    return EdgeInsets(
      top: capsuleTopGap, leading: reach,
      bottom: reach + LiquidGlass.pillCardShadowOffset, trailing: reach)
  }

  /// Panel frame for the hosted content (margins included): centred on the visible frame and
  /// hanging from its top, so the capsule sits `capsuleTopGap` below the menu bar / notch area.
  static func frame(contentSize: NSSize, in visibleFrame: NSRect) -> NSRect {
    let width = max(contentSize.width, minimumSize.width)
    let height = max(contentSize.height, minimumSize.height)
    let hang = max(0, capsuleTopGap - margins.top)
    return NSRect(
      x: visibleFrame.midX - width / 2, y: visibleFrame.maxY - height - hang,
      width: width, height: height)
  }

  /// Anchors the hosting view on the content view's horizontal centre and top edge. Only the
  /// position is constrained, never the width: the host keeps its natural size (pinning all four
  /// edges made `fittingSize` echo the locked frame), and a panel frame that is momentarily stale
  /// after a content change still shows the capsule centred instead of hugging the leading edge.
  static func pin(_ hosting: NSView, in contentView: NSView) {
    hosting.centerXAnchor.constraint(equalTo: contentView.centerXAnchor).isActive = true
    hosting.topAnchor.constraint(equalTo: contentView.topAnchor).isActive = true
  }
}
