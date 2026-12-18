import SwiftUI

// MARK: - Chip background (macOS 26: thinMaterial; macOS 14–25: MenuBarTokens fill)
//
// Used for the term chips (RecognizeChip) inside a settings card.
// Per no-stacking rule: .thinMaterial (not .glassEffect) inside a section card on macOS 26.

public struct ChipBackgroundModifier: ViewModifier {
  var accent: Color
  @Environment(\.colorScheme) private var colorScheme

  public init(accent: Color) {
    self.accent = accent
  }

  public func body(content: Content) -> some View {
    if #available(macOS 26.0, *) {
      // thinMaterial inside GroupBox — no .glassEffect to avoid stacking
      content
        .background(.thinMaterial, in: Capsule(style: .continuous))
    } else {
      content
        .background(
          Capsule(style: .continuous)
            .fill(MenuBarTokens.tintFill(accent, colorScheme: colorScheme))
        )
        .overlay(
          Capsule(style: .continuous)
            .strokeBorder(
              MenuBarTokens.tintStroke(accent, colorScheme: colorScheme), lineWidth: 0.5)
        )
    }
  }
}

// MARK: - GlassEffectContainerView
//
// Wraps content in GlassEffectContainer(spacing:) on macOS 26+.
// Falls back to a plain VStack or HStack on macOS 14–25.

public struct GlassEffectContainerView<Content: View>: View {
  var spacing: CGFloat
  var axis: Axis
  @ViewBuilder var content: Content

  public init(
    spacing: CGFloat = 0,
    axis: Axis = .vertical,
    @ViewBuilder content: () -> Content
  ) {
    self.spacing = spacing
    self.axis = axis
    self.content = content()
  }

  public var body: some View {
    if #available(macOS 26.0, *) {
      GlassEffectContainer(spacing: spacing) {
        content
      }
    } else {
      fallbackStack
    }
  }

  @ViewBuilder
  private var fallbackStack: some View {
    switch axis {
    case .horizontal:
      HStack(spacing: spacing) { content }
    case .vertical:
      VStack(spacing: spacing) { content }
    }
  }
}

// MARK: - Floating glass buttons
//
// For CTAs on floating surfaces (onboarding footer, pill). `.buttonStyle(.glass)` cannot be applied
// inside makeBody (it styles a Button, not a View), so the label carries `.glassEffect` directly,
// which reproduces the system glass button. Capsule shape, like the system's own glass buttons.
// Typography matches PopoverActionButtonStyle so button text is ONE size on every OS path.

/// Neutral floating glass button. macOS 14–25: `PopoverActionButtonStyle(.secondary)`.
public struct GlassActionButtonStyle: ButtonStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    if #available(macOS 26.0, *) {
      FloatingGlassButtonBody(configuration: configuration, prominent: false)
    } else {
      PopoverActionButtonStyle(.secondary).makeBody(configuration: configuration)
    }
  }
}

/// Prominent floating CTA in brand violet. macOS 14–25: `PopoverActionButtonStyle(.primary)`.
public struct GlassProminentButtonStyle: ButtonStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    if #available(macOS 26.0, *) {
      FloatingGlassButtonBody(configuration: configuration, prominent: true)
    } else {
      PopoverActionButtonStyle(.primary).makeBody(configuration: configuration)
    }
  }
}

@available(macOS 26.0, *)
private struct FloatingGlassButtonBody: View {
  let configuration: ButtonStyleConfiguration
  let prominent: Bool

  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    configuration.label
      .font(.system(size: 11.5, weight: .semibold))
      .foregroundStyle(prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
      .padding(.horizontal, 16)
      .padding(.vertical, 7)
      .frame(minHeight: 32)
      .contentShape(Capsule(style: .continuous))
      .glassEffect(
        prominent ? .regular.tint(RedeBrand.violet).interactive() : .regular.interactive(),
        in: .capsule
      )
      // Disabled buttons must read as disabled on the glass path too.
      .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }
}

// MARK: - Ink glass (live audio)

/// The live-audio surface: dark smoky glass on macOS 26 (solid ink underlay + ink-tinted glass, so
/// lime stays legible over any desktop), a flat deep ink fill on macOS 14–25. The
/// subtree is forced into the dark colour scheme, so `.primary`/`.secondary` resolve to light ink
/// text on both paths.
struct InkGlassModifier<S: InsettableShape>: ViewModifier {
  let shape: S
  let shadowRadius: CGFloat
  let shadowOffset: CGFloat

  func body(content: Content) -> some View {
    surface(content)
      .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
      .shadow(color: Color.black.opacity(0.22), radius: shadowRadius, y: shadowOffset)
      .environment(\.colorScheme, .dark)
  }

  @ViewBuilder
  private func surface(_ content: Content) -> some View {
    if #available(macOS 26.0, *) {
      content
        .background(shape.fill(RedeBrand.ink.opacity(LiquidGlass.inkUnderlayOpacity)))
        .glassEffect(.regular.tint(RedeBrand.ink.opacity(0.55)), in: shape)
    } else {
      content
        .background(shape.fill(RedeBrand.ink.opacity(LiquidGlass.inkFallbackOpacity)))
        .clipShape(shape)
    }
  }
}

// MARK: - Control group (glass capsule around a row of controls)

/// Groups a row of controls (tab bars) on one glass shape — the macOS 26 control-group look.
/// The items inside stay flat so glass never stacks on glass.
struct ControlGroupModifier: ViewModifier {
  let cornerRadius: CGFloat?
  @Environment(\.colorScheme) private var colorScheme

  func body(content: Content) -> some View {
    if let cornerRadius {
      surface(content, shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    } else {
      surface(content, shape: Capsule(style: .continuous))
    }
  }

  @ViewBuilder
  private func surface<S: InsettableShape>(_ content: Content, shape: S) -> some View {
    if #available(macOS 26.0, *) {
      content
        .glassEffect(.regular, in: shape)
    } else {
      content
        .background(shape.fill(MenuBarTokens.sectionFill(colorScheme: colorScheme)))
        .overlay(
          shape.strokeBorder(MenuBarTokens.sectionStroke(colorScheme: colorScheme), lineWidth: 0.5)
        )
    }
  }
}
