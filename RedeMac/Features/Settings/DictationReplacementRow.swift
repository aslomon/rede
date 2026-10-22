import SwiftUI

/// A single from→to replacement row in the Diktier-Wörterbuch. Shows the pair, a small
/// `textformat.abc` icon that indicates the `wholeWord` flag (tapping it toggles), and a
/// remove button. The inline Toggle checkbox is replaced by the icon indicator — less visual
/// weight per row while keeping the affordance accessible. Card fill/stroke route through
/// `MenuBarTokens` so the row reads correctly in both light and dark mode.
struct DictationReplacementRow: View {
  let replacement: DictationReplacement
  let onToggleWholeWord: (Bool) -> Void
  let onRemove: () -> Void

  var body: some View {
    HStack(spacing: 6) {
      Text(replacement.from)
        .font(.system(size: 10.5, weight: .medium))
      Image(systemName: "arrow.right")
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
      Text(replacement.to)
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
      Spacer(minLength: 4)
      wholeWordIndicator
      removeButton
    }
    .padding(.horizontal, 8)
    // The two icon buttons own a full 24×24pt hit area, so the row itself needs little padding.
    .padding(.vertical, 2)
    .tokenCard(cornerRadius: 6)
  }

  /// `textformat.abc` icon at 10pt in a 24×24pt hit area. `.tertiary` foreground when `wholeWord` is false (substring
  /// matching), `.primary` when true (whole-word matching). Tapping toggles the flag without
  /// the bulk of a checkbox Toggle per row.
  private var wholeWordIndicator: some View {
    Button {
      onToggleWholeWord(!replacement.wholeWord)
    } label: {
      Image(systemName: "textformat.abc")
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(replacement.wholeWord ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
        .frame(width: 24, height: 24)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(
      replacement.wholeWord
        ? "nur ganzes wort ersetzen (an) — tippen zum ausschalten"
        : "auch als teilwort ersetzen — tippen für ganzes-wort-modus"
    )
    .accessibilityLabel("nur ganzes wort ersetzen")
    .accessibilityValue(replacement.wholeWord ? "aktiv" : "inaktiv")
  }

  private var removeButton: some View {
    Button(action: onRemove) {
      Image(systemName: "xmark")
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(.tertiary)
        .frame(width: 24, height: 24)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help("ersetzung entfernen")
    .accessibilityLabel("ersetzung \(replacement.from) entfernen")
  }
}
