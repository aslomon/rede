import SwiftUI

/// One big glass tile of the input chooser: a symbol over a caption. Both tiles (typing and
/// speech) are drawn by this view, so their resting layout can never drift apart.
///
/// The glass and its contents share one layout rectangle. The parent sizes this view; the
/// content keeps its resting layout and is shrunk with a transform (`scale`) rather than by
/// changing font sizes, because font sizes snap under animation while transforms interpolate
/// and text laid out in a shrinking frame would truncate. Press feedback (`sink`) is a
/// content transform as well. The glass shape follows the rectangle and its corner radius
/// follows `scale`, so a squeezed tile keeps its proportions.
struct ChoiceSurface<Caption: View>: View {
  let symbol: String
  let symbolSize: CGFloat
  let foreground: Color
  let tint: Color?
  /// Uniform content scale while a neighbour squeezes this tile (1 at rest).
  let scale: CGFloat
  /// Press feedback for the content (1 at rest, 0.94 pressed).
  let sink: CGFloat
  @ViewBuilder let caption: Caption
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { proxy in
      VStack(spacing: 10) {
        Image(systemName: symbol)
          .font(.system(size: symbolSize, weight: .medium))
          .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
          .frame(height: 50)
        caption
      }
      .padding(.horizontal, 8)
      // Lay the content out at its resting size, then shrink it: text never reflows.
      .frame(width: proxy.size.width / scale, height: proxy.size.height / scale)
      .scaleEffect(scale * sink)
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .foregroundStyle(foreground)
    .glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: max(3, 32 * scale)))
  }
}

/// The lowercase tile caption in the shared rounded face.
struct ChoiceTitle: View {
  let title: LocalizedStringKey

  init(_ title: LocalizedStringKey) {
    self.title = title
  }

  var body: some View {
    Text(title)
      .font(.system(size: 19, weight: .semibold, design: .rounded))
      .lineLimit(1)
      .minimumScaleFactor(0.8)
  }
}

/// One glass rectangle in the chooser's bounds, plus how its content is drawn.
struct ChoiceTile {
  var rect: CGRect
  var scale: CGFloat = 1
  var opacity: Double = 1
  var sink: CGFloat = 1
}

/// The chooser's bounds and the two resting rectangles (the original layout).
struct ChoiceMetrics {
  let size: CGSize
  let gutter: CGFloat

  var tile: CGFloat { max(1, (size.width - gutter) / 2) }
  var whole: CGRect { CGRect(origin: .zero, size: size) }
  var keyboardRest: CGRect { CGRect(x: 0, y: 0, width: tile, height: size.height) }
  var microphoneRest: CGRect {
    CGRect(x: tile + gutter, y: 0, width: max(0, size.width - tile - gutter), height: size.height)
  }
}
