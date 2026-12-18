import SwiftUI

enum PopoverActionRole {
  case primary
  case secondary
  case warning
  case danger
  case quiet
}

// MARK: - Action button

/// THE action button of rede (popover, settings, hubs, wizard, pill cards). Capsule shape like the
/// macOS 26 system push buttons, one type size (11pt semibold), flat fills, a quiet hover and a subtle
/// press. One accent only: violet marks the primary action, everything else is neutral.
/// - primary: solid violet, white label
/// - secondary: neutral control fill with a hairline (the native bordered button)
/// - quiet: barely-there fill that firms up on hover
/// - warning / danger: orange / red label on a faint tint (status, not decoration)
struct PopoverActionButtonStyle: ButtonStyle {
  let role: PopoverActionRole

  init(_ role: PopoverActionRole = .secondary) {
    self.role = role
  }

  func makeBody(configuration: Configuration) -> some View {
    ActionButtonBody(role: role, configuration: configuration)
  }
}

private struct ActionButtonBody: View {
  let role: PopoverActionRole
  let configuration: ButtonStyleConfiguration

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.colorScheme) private var colorScheme
  @State private var isHovered = false

  private var isQuiet: Bool { role == .quiet }
  private var hot: Bool { isHovered && isEnabled }

  var body: some View {
    let shape = Capsule(style: .continuous)
    configuration.label
      .font(.system(size: 11, weight: .semibold))
      .foregroundStyle(foregroundColor)
      .padding(.horizontal, isQuiet ? 9 : 12)
      .padding(.vertical, isQuiet ? 4 : 6)
      .frame(minHeight: isQuiet ? 24 : 28)
      .background(shape.fill(fillColor))
      .overlay(shape.strokeBorder(borderColor, lineWidth: 0.5))
      .overlay(
        shape.fill(Color.black.opacity(configuration.isPressed ? 0.10 : 0))
          .allowsHitTesting(false)
      )
      .contentShape(shape)
      .opacity(isEnabled ? 1 : 0.45)
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .onHover { isHovered = $0 }
      .redeAnimation(.easeOut(duration: 0.12), value: isHovered)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }

  private var foregroundColor: Color {
    guard isEnabled else { return .secondary }
    switch role {
    case .primary: return .white
    case .secondary, .quiet: return .primary
    case .warning: return .orange
    case .danger: return .red
    }
  }

  private var fillColor: Color {
    switch role {
    case .primary:
      // E3 (DESIGN.md D2): the primary action is brand violet, not the system accent.
      return RedeBrand.violet.opacity(hot ? 0.90 : 1)
    case .secondary:
      return MenuBarTokens.controlFill(colorScheme: colorScheme, hovered: hot)
    case .quiet:
      return hot
        ? MenuBarTokens.hoverFill(colorScheme: colorScheme)
        : (colorScheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.03))
    case .warning:
      return Color.orange.opacity(tintOpacity)
    case .danger:
      return Color.red.opacity(tintOpacity)
    }
  }

  private var tintOpacity: Double {
    let base = colorScheme == .dark ? 0.14 : 0.08
    return hot ? base + 0.05 : base
  }

  private var borderColor: Color {
    switch role {
    case .primary:
      return Color.black.opacity(colorScheme == .dark ? 0 : 0.08)
    case .secondary:
      return MenuBarTokens.controlStroke(colorScheme: colorScheme)
    case .quiet:
      return colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
    case .warning:
      return Color.orange.opacity(colorScheme == .dark ? 0.34 : 0.22)
    case .danger:
      return Color.red.opacity(colorScheme == .dark ? 0.34 : 0.22)
    }
  }
}

// MARK: - Icon button

/// Icon-only button: a 28 pt circle (the system's icon-button shape on macOS 26) with the same
/// roles and hover behaviour as `PopoverActionButtonStyle`. Callers give it an accessibility label.
struct PopoverIconButtonStyle: ButtonStyle {
  let role: PopoverActionRole

  init(_ role: PopoverActionRole = .quiet) {
    self.role = role
  }

  func makeBody(configuration: Configuration) -> some View {
    IconButtonBody(role: role, configuration: configuration)
  }
}

private struct IconButtonBody: View {
  let role: PopoverActionRole
  let configuration: ButtonStyleConfiguration

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.colorScheme) private var colorScheme
  @State private var isHovered = false

  private var hot: Bool { isHovered && isEnabled }

  var body: some View {
    configuration.label
      .font(.system(size: 12, weight: .semibold))
      .foregroundStyle(foregroundColor)
      .frame(width: 28, height: 28)
      .background(Circle().fill(fillColor))
      .overlay(Circle().strokeBorder(borderColor, lineWidth: 0.5))
      .overlay(
        Circle().fill(Color.black.opacity(configuration.isPressed ? 0.10 : 0))
          .allowsHitTesting(false)
      )
      .contentShape(Circle())
      .opacity(isEnabled ? 1 : 0.45)
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .onHover { isHovered = $0 }
      .redeAnimation(.easeOut(duration: 0.12), value: isHovered)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }

  private var foregroundColor: Color {
    switch role {
    case .danger: return .red
    case .warning: return .orange
    case .primary: return .white
    case .secondary, .quiet: return hot ? .primary : .secondary
    }
  }

  private var fillColor: Color {
    switch role {
    case .primary: return RedeBrand.violet.opacity(hot ? 0.90 : 1)
    case .danger: return Color.red.opacity((colorScheme == .dark ? 0.13 : 0.07) + (hot ? 0.05 : 0))
    case .warning:
      return Color.orange.opacity((colorScheme == .dark ? 0.13 : 0.07) + (hot ? 0.05 : 0))
    case .secondary: return MenuBarTokens.controlFill(colorScheme: colorScheme, hovered: hot)
    case .quiet:
      return hot
        ? MenuBarTokens.hoverFill(colorScheme: colorScheme)
        : (colorScheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.03))
    }
  }

  private var borderColor: Color {
    switch role {
    case .primary: return Color.black.opacity(colorScheme == .dark ? 0 : 0.08)
    case .danger: return Color.red.opacity(0.22)
    case .warning: return Color.orange.opacity(0.22)
    case .secondary, .quiet:
      return colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }
  }
}

// MARK: - Status pill

struct RedeStatusPill: View {
  enum State {
    case ready
    case warning
    case download
    case local
    case online
    case muted

    var icon: String {
      switch self {
      case .ready: return "checkmark.circle.fill"
      case .warning: return "exclamationmark.triangle.fill"
      case .download: return "arrow.down.circle.fill"
      case .local: return "lock.shield.fill"
      case .online: return "cloud.fill"
      case .muted: return "minus.circle"
      }
    }

    var tint: Color {
      switch self {
      case .ready, .local: return .green
      case .warning: return .orange
      case .download, .online: return .blue
      case .muted: return .secondary
      }
    }
  }

  let state: State
  let label: String

  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: state.icon)
        .font(.system(size: 10, weight: .semibold))
        .accessibilityHidden(true)
      Text(label)
        .font(.system(size: 10.5, weight: .semibold))
        .lineLimit(1)
    }
    .foregroundStyle(state.tint)
    .padding(.horizontal, 8)
    .padding(.vertical, 3.5)
    .background(
      state.tint.opacity(colorScheme == .dark ? 0.16 : 0.10), in: Capsule(style: .continuous)
    )
    .overlay(
      Capsule(style: .continuous)
        .strokeBorder(state.tint.opacity(colorScheme == .dark ? 0.26 : 0.18), lineWidth: 0.5)
    )
  }
}

// MARK: - Info disclosure

struct InfoDisclosure<Content: View>: View {
  let label: String
  @ViewBuilder let content: Content

  @State private var isOpen = false

  init(_ label: String = "details", @ViewBuilder content: () -> Content) {
    self.label = label
    self.content = content()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button {
        withRedeAnimation(.easeInOut(duration: 0.14)) { isOpen.toggle() }
      } label: {
        Label(label, systemImage: isOpen ? "info.circle.fill" : "info.circle")
      }
      .buttonStyle(PopoverActionButtonStyle(.quiet))
      .accessibilityValue(isOpen ? "offen" : "zu")

      if isOpen {
        content
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .lineSpacing(1.5)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.leading, 4)
          .redeTransition(.opacity.combined(with: .move(edge: .top)))
      }
    }
  }
}
