import SwiftUI

extension RecordingPillView {
  /// Wide compare panel (~620 pt) on regular glass: two equally weighted text cards side by side,
  /// each with a neutral number badge, a scrollable text area and `einfügen` (primary) /
  /// `kopieren` (secondary) — the shared rede action buttons. Nothing is pasted while it shows.
  var variantChoiceContent: some View {
    let variants = pendingVariants?.variants ?? []

    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Image(systemName: "square.split.2x1")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        Text("version wählen")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.primary)
        Text("einfügen oder kopieren")
          .font(.system(size: 10.5, weight: .medium))
          .foregroundStyle(.secondary)
        Spacer(minLength: 8)
        CopyOnlyDismissButton(action: onDismiss)
      }
      .padding(.horizontal, 14)
      .padding(.top, 12)
      .padding(.bottom, 10)

      Rectangle()
        .fill(Color.primary.opacity(0.07))
        .frame(height: 0.5)

      HStack(alignment: .top, spacing: 10) {
        ForEach(Array(variants.enumerated()), id: \.element.id) { item in
          variantCard(item.element, index: item.offset)
        }
      }
      .padding(12)
    }
    .frame(width: 620)
    .fontDesign(.rounded)
    .modifier(CardGlassSurface())
  }

  private func variantCard(_ variant: RewriteVariant, index: Int) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 7) {
        Text("\(index + 1)")
          .font(.system(size: 10, weight: .bold))
          .foregroundStyle(.secondary)
          .frame(width: 20, height: 20)
          .background(Color.primary.opacity(0.07), in: Circle())
          .accessibilityHidden(true)
        Text(variant.title)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.primary)
        Spacer(minLength: 0)
      }

      ScrollView(.vertical, showsIndicators: false) {
        Text(variant.text)
          .font(.system(size: 12))
          .foregroundStyle(.primary)
          .textSelection(.enabled)
          .lineSpacing(3)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.trailing, 4)
      }
      .frame(minHeight: 180, maxHeight: 220)

      HStack(spacing: 8) {
        Button {
          onChooseVariant(variant.id)
        } label: {
          Label("einfügen", systemImage: "doc.on.clipboard")
        }
        .buttonStyle(PopoverActionButtonStyle(.primary))
        .help("version an der ursprünglichen cursor-position einfügen")

        Button {
          onCopyVariant(variant.id)
        } label: {
          Label("kopieren", systemImage: "doc.on.doc")
        }
        .buttonStyle(PopoverActionButtonStyle(.secondary))
        .help("version in die zwischenablage kopieren")

        Spacer(minLength: 0)
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    // Reading surface for the text: the flat content card (no glass inside the glass panel).
    .tokenCard(cornerRadius: 12)
  }
}
