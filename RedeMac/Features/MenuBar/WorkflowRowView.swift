import SwiftUI

struct WorkflowRowView: View {
  let config: ModeConfig
  let name: String
  let available: Bool
  let configured: Bool
  let hotkey: String
  let detail: String
  let namespace: Namespace.ID
  let action: () -> Void
  @State private var hovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: config.slot.icon)
          .font(.system(size: 16, weight: .medium))
          .foregroundStyle(hovered ? RedeBrand.violet : .primary)
          .frame(width: 24)
        Text(name)
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(config.isEnabled ? .primary : .secondary)
          .lineLimit(1)
        Spacer(minLength: 4)
        if !config.isEnabled {
          Text("aus").font(.system(size: 11)).foregroundStyle(.secondary)
        } else if !available && configured {
          if hovered {
            Text("einrichten").font(.system(size: 11)).foregroundStyle(.secondary)
          } else {
            Image(systemName: "wrench").foregroundStyle(.secondary).accessibilityHidden(true)
          }
        }
        HotkeyBadge(label: hotkey, enabled: available)
      }
      .padding(.horizontal, 12)
      .frame(minHeight: 45)
      .glassRowBackground(id: AnyHashable(config.id), namespace: namespace, isHovered: hovered,
                          accentColor: config.slot.accentColorValue)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 6)
    .help(available ? detail : hint)
    .accessibilityLabel(name + ", " + hotkey)
    .accessibilityHint(hint)
    .onHover { value in
      withRedeAnimation(.easeOut(duration: 0.12)) { hovered = value }
    }
  }

  private var hint: String {
    if !config.isEnabled { return "modus in den einstellungen aktivieren" }
    if !available { return configured ? "modell oder zugang einrichten" : "diktat einrichten" }
    return "aufnahme starten · " + detail
  }
}

struct HotkeyBadge: View {
  let label: String
  let enabled: Bool

  var body: some View {
    HStack(spacing: 4) {
      ForEach(Array(label.components(separatedBy: " + ").enumerated()), id: \.offset) { _, key in
        Text(key)
          .font(.system(size: 11, weight: .medium, design: .rounded))
          .lineLimit(1)
          .foregroundStyle(enabled ? .primary : .secondary)
          .padding(.horizontal, 7)
          .frame(minWidth: 24, minHeight: 22)
          .background(.primary.opacity(0.055), in: .rect(cornerRadius: 5))
          .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.10)))
      }
    }
    .fixedSize()
  }
}
