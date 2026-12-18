import SwiftUI

/// The glass and its contents share a layout rectangle. Transforming the
/// composite itself can leave the label behind when a glass group resizes.
struct ChoiceSurface: View {
    let pressed: Bool
    let engaged: Bool
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let inset = reduceMotion ? 0.0 : pressed ? 6.0 : engaged ? 2.0 : 0.0
        VStack(spacing: 10 * scale) {
            Image(systemName: "keyboard")
                .font(.system(size: max(1, 39 * scale), weight: .medium))
                .frame(height: 50 * scale)
            Text("tastatur")
                .font(.system(size: max(1, 19 * scale), weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .scaleEffect(pressed && !reduceMotion ? 0.94 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.primary)
        .glassEffect(.regular.tint(pressed ? Color.primary.opacity(0.13) : nil).interactive(),
                     in: .rect(cornerRadius: max(3, 32 * scale)))
        .padding(.vertical, inset * scale)
    }
}
