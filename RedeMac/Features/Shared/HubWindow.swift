import AppKit
import SwiftUI

/// The one size contract of the two hub windows (`rede modelle`, `rede gedächtnis & privatsphäre`).
/// Set once on the `NSWindow`; the hub roots carry no `.frame(minWidth:…)` duplicate.
enum HubWindow {
  static let defaultSize = NSSize(width: 600, height: 700)
  static let minSize = NSSize(width: 540, height: 580)

  /// Window titles, identical to the heading inside the hub and to the buttons that open it.
  static let modelsTitle = "modelle"
  static let memoryTitle = "gedächtnis & privatsphäre"

  /// Applies the shared chrome: transparent full-size-content title bar, shared size and minimum.
  @MainActor
  static func configure(_ window: NSWindow, title: String) {
    window.title = "rede \(title)"
    // Transparent, full-size-content title bar so the content runs to the top with no separator line;
    // the traffic lights float over the content (matches the onboarding window).
    window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.titlebarSeparatorStyle = .none  // removes the hairline separator under the title bar
    window.isMovableByWindowBackground = true
    window.setContentSize(defaultSize)
    window.contentMinSize = minSize
    window.isReleasedWhenClosed = false
    window.center()
  }
}

/// Heading shared by both hubs: brand mark and the destination name as the one clear title, then
/// one calm subline. No tile, no decoration — the window's title bar area stays quiet.
struct HubHeader<Trailing: View>: View {
  let title: String
  let subtitle: String
  let trailing: Trailing

  init(title: String, subtitle: String, @ViewBuilder trailing: () -> Trailing) {
    self.title = title
    self.subtitle = subtitle
    self.trailing = trailing()
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 8) {
          BrandMark(size: 18)
          Text(title)
            .font(.system(size: 18, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
        }
        Text(subtitle)
          .font(.system(size: 11.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
      trailing
    }
  }
}

extension HubHeader where Trailing == EmptyView {
  init(title: String, subtitle: String) {
    self.init(title: title, subtitle: subtitle, trailing: { EmptyView() })
  }
}
