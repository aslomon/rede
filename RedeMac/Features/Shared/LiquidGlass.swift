import SwiftUI

// MARK: - Liquid Glass (single source of truth)
//
// The glass wrappers live here and in LiquidGlassControls. Views call named wrappers only —
// no direct .glassEffect, GlassEffectContainer, or if #available at call sites.
//
// Verified API signatures (macOS 26 SDK / WWDC 2025):
//   .glassEffect(_ glass: Glass = .regular, in shape: some Shape = .rect, isEnabled: Bool = true)
//   Glass modifiers: .tint(_:)  .interactive()   variants: .regular  .clear  .identity
//   GlassEffectContainer(spacing:) { content }  — spacing is a CGFloat, content is a ViewBuilder
//   .glassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View
//   .buttonStyle(.glass)          — type: GlassButtonStyle
//   .buttonStyle(.glassProminent) — type: GlassProminentButtonStyle
//
// Surface families:
//   regular glass  — floating chrome on a backdrop (expanded pill cards and banners)
//   ink glass      — live audio only (recording pill, live card, popover recording card); always
//                    dark, the one place lime appears
//   control group  — a glass capsule that groups controls (tab bars); its items stay flat

// MARK: - Shared tokens & constants

public enum LiquidGlass {
  /// Shared width for all expanded pill card states (copy-only and variant choice).
  public static let pillExpandedWidth: CGFloat = 340
  /// Standard corner radius for popover cards, banners, and OnboardingCard.
  public static let cardCornerRadius: CGFloat = 12
  /// Corner radius for expanded pill cards (CardGlassModifier).
  public static let pillCardRadius: CGFloat = 16
  /// Shadow of the expanded pill card (CardGlassModifier, macOS 26 path). The pill panel's
  /// transparent margin is derived from these values (`RecordingPillPanelGeometry`).
  public static let pillCardShadowRadius: CGFloat = 20
  public static let pillCardShadowOffset: CGFloat = 5
  /// Tint strength for accent-tinted glass on macOS 26. Full-strength accent glass produced
  /// saturated surfaces on which `.secondary` captions became hard to read (legibility bug);
  /// a soft wash keeps the accent identity while text stays on a near-neutral surface.
  public static let tintedGlassOpacity: CGFloat = 0.35
  /// Ink density under ink glass. Lime needs a dark substrate on any desktop, so ink glass always
  /// carries this much solid ink below the glass highlight.
  static let inkUnderlayOpacity: CGFloat = 0.62
  /// Ink density of the macOS 14–25 ink fallback (no glass to darken it further).
  static let inkFallbackOpacity: CGFloat = 0.94
}

// MARK: - Pill (capsule) glass

/// Applies the recording pill's background surface.
/// macOS 26+: native Liquid Glass capsule.
/// macOS 14–25: .regularMaterial capsule + shadow.
public struct PillGlassModifier: ViewModifier {
  var accent: Color?

  public init(accent: Color? = nil) {
    self.accent = accent
  }

  public func body(content: Content) -> some View {
    if #available(macOS 26.0, *) {
      content
        .glassEffect(accent.map { .regular.tint($0) } ?? .regular, in: .capsule)
        // Shadow on macOS 26 path (glass itself provides separation but still needs y lift)
        .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
    } else {
      content
        .background(Capsule(style: .continuous).fill(.regularMaterial))
        .clipShape(Capsule(style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 8, y: 2)
    }
  }
}

// MARK: - Card (rounded-rect) glass

/// Applies a rounded-rect glass surface for expanded pill cards.
/// macOS 26+: native Liquid Glass (radius 16) + shadow.
/// macOS 14–25: regularMaterial + stroke border + shadow.
public struct CardGlassModifier: ViewModifier {
  private let radius: CGFloat = LiquidGlass.pillCardRadius

  public init() {}

  public func body(content: Content) -> some View {
    if #available(macOS 26.0, *) {
      content
        .glassEffect(.regular, in: .rect(cornerRadius: radius))
        // Shadow on macOS 26 path
        .shadow(
          color: .black.opacity(0.15), radius: LiquidGlass.pillCardShadowRadius,
          y: LiquidGlass.pillCardShadowOffset)
    } else {
      content
        .background(
          RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(.regularMaterial)
        )
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.18), radius: 16, y: 4)
    }
  }
}

/// Rounded-rect glass for wide pill cards (variant choice). Same surface as `CardGlassModifier`;
/// kept as its own name for existing call sites. Moved here from RecordingPillView so the
/// availability gate lives in this file only.
struct CardGlassSurface: ViewModifier {
  func body(content: Content) -> some View {
    content.modifier(CardGlassModifier())
  }
}

// MARK: - Popover surface backstop

/// Opaque backstop for the entire popover content area (window back-plane).
/// macOS 26+: .glassEffect on .rect (the real design).
/// macOS 14–25: .regularMaterial + windowBackgroundColor underlay.
public struct RedeSurface: ViewModifier {
  public init() {}

  public func body(content: Content) -> some View {
    if #available(macOS 26.0, *) {
      content
        .glassEffect(.regular, in: .rect)
    } else {
      content
        .background(.regularMaterial)
        .background(Color(nsColor: .windowBackgroundColor))
    }
  }
}

// MARK: - Card-level fallback (macOS 14–25, internal)

/// Used by liquidGlassCard and liquidGlassTintedCard on macOS 14–25.
private struct LiquidGlassCardFallback: ViewModifier {
  var accent: Color?
  var cornerRadius: CGFloat
  @Environment(\.colorScheme) private var colorScheme

  private var fill: Color {
    if let accent {
      return MenuBarTokens.tintFill(accent, colorScheme: colorScheme)
    }
    return MenuBarTokens.sectionFill(colorScheme: colorScheme)
  }

  private var stroke: Color {
    if let accent {
      return MenuBarTokens.tintStroke(accent, colorScheme: colorScheme)
    }
    return MenuBarTokens.sectionStroke(colorScheme: colorScheme)
  }

  func body(content: Content) -> some View {
    content
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(fill)
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(stroke, lineWidth: 0.5)
      )
  }
}

// MARK: - Public View extensions

extension View {
  /// Applies the popover's opaque surface backstop.
  public func redeSurface() -> some View {
    modifier(RedeSurface())
  }

  /// A card-shaped glass surface with an optional accent tint.
  /// - macOS 26+: .glassEffect with a SOFT accent wash (tintedGlassOpacity) + shadow — full
  ///   accent tint made secondary text illegible on the saturated glass.
  /// - macOS 14–25: section-card fill (or accent tint) + hairline border
  @ViewBuilder
  public func liquidGlassCard(
    accent: Color? = nil, cornerRadius: CGFloat = LiquidGlass.cardCornerRadius
  ) -> some View {
    if #available(macOS 26.0, *) {
      self
        .glassEffect(
          accent.map { .regular.tint($0.opacity(LiquidGlass.tintedGlassOpacity)) } ?? .regular,
          in: .rect(cornerRadius: cornerRadius)
        )
        .shadow(color: .black.opacity(0.08), radius: 12, y: 3)
    } else {
      modifier(LiquidGlassCardFallback(accent: accent, cornerRadius: cornerRadius))
    }
  }

  /// A capsule-shaped glass surface with an optional accent tint (wraps PillGlassModifier).
  public func liquidGlassCapsule(accent: Color? = nil) -> some View {
    modifier(PillGlassModifier(accent: accent))
  }

  /// A tinted card-shaped glass surface for accent-colored banners and cards.
  /// - macOS 26+: .glassEffect with a SOFT accent wash (tintedGlassOpacity) — full accent tint
  ///   made `.secondary` banner copy illegible on the saturated glass.
  /// - macOS 14–25: MenuBarTokens.tintFill fill + tintStroke hairline border
  @ViewBuilder
  public func liquidGlassTintedCard(
    accent: Color, cornerRadius: CGFloat = LiquidGlass.cardCornerRadius
  ) -> some View {
    if #available(macOS 26.0, *) {
      self
        .glassEffect(
          .regular.tint(accent.opacity(LiquidGlass.tintedGlassOpacity)),
          in: .rect(cornerRadius: cornerRadius)
        )
    } else {
      modifier(LiquidGlassCardFallback(accent: accent, cornerRadius: cornerRadius))
    }
  }

  /// Semantic alias for .liquidGlassTintedCard — use for info/warning banner contexts.
  /// - macOS 26+: .glassEffect(.regular.tint(accent), in: .rect(cornerRadius:))
  /// - macOS 14–25: MenuBarTokens.tintFill fill + tintStroke hairline border
  public func liquidGlassInfoBanner(
    accent: Color, cornerRadius: CGFloat = LiquidGlass.cardCornerRadius
  ) -> some View {
    liquidGlassTintedCard(accent: accent, cornerRadius: cornerRadius)
  }

  /// Ink capsule for live audio (the recording pill). Dark in every appearance; lime lives here.
  func liquidGlassInkCapsule() -> some View {
    modifier(
      InkGlassModifier(shape: Capsule(style: .continuous), shadowRadius: 12, shadowOffset: 4))
  }

  /// Ink card for live audio (live-text card, popover recording card). Its shadow uses the pill
  /// card shadow tokens, so the pill panel margin (`RecordingPillPanelGeometry`) still contains it.
  func liquidGlassInkCard(cornerRadius: CGFloat = LiquidGlass.pillCardRadius) -> some View {
    modifier(
      InkGlassModifier(
        shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
        shadowRadius: LiquidGlass.pillCardShadowRadius * 0.7,
        shadowOffset: LiquidGlass.pillCardShadowOffset))
  }

  /// A glass shape that groups a row of controls (tab bars). `cornerRadius: nil` = capsule.
  /// - macOS 26+: .glassEffect(.regular) in the shape
  /// - macOS 14–25: section-card fill + hairline
  func liquidGlassControlGroup(cornerRadius: CGFloat? = nil) -> some View {
    modifier(ControlGroupModifier(cornerRadius: cornerRadius))
  }

  /// For HotkeyBadge keycap tokens.
  /// - macOS 26+: .glassEffect(.clear, in: .rect(cornerRadius: 6))
  /// - macOS 14–25: MenuBarTokens.keycapFill/keycapStroke RoundedRectangle
  @ViewBuilder
  public func liquidGlassKeycap() -> some View {
    if #available(macOS 26.0, *) {
      self
        .glassEffect(.clear, in: .rect(cornerRadius: 6))
    } else {
      modifier(KeycapFallbackModifier())
    }
  }

  /// Hover row background with glassEffectID morphing between adjacent rows.
  /// - macOS 26+: .glassEffect(.interactive, ...) + .glassEffectID when hovered; .clear otherwise
  /// - macOS 14–25: tintFill RoundedRectangle when hovered; .clear otherwise
  ///
  /// Requires a @Namespace scoped to the parent list view so morphing works across adjacent rows.
  public func glassRowBackground(
    id _: AnyHashable,
    namespace _: Namespace.ID,
    isHovered: Bool,
    accentColor: Color
  ) -> some View {
    // Calm, static hover highlight on ALL macOS versions. The macOS 26 interactive Liquid
    // Glass morph (.glassEffect(.interactive) + .glassEffectID) read as a gimmicky warping
    // blob that chased the cursor and morphed between rows on a dense utility list, and it
    // stacked glass-on-glass inside the already-glassy popover (against DESIGN.md). A neutral
    // wash is the restrained, native row highlight we want. id/namespace/accentColor stay in the
    // signature for call-site stability.
    modifier(RowBackgroundFallback(isHovered: isHovered, accentColor: accentColor))
  }
}

// MARK: - Keycap fallback (macOS 14–25, internal)

private struct KeycapFallbackModifier: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme

  func body(content: Content) -> some View {
    content
      .background(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .fill(MenuBarTokens.keycapFill(colorScheme: colorScheme))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .strokeBorder(MenuBarTokens.keycapStroke(colorScheme: colorScheme), lineWidth: 0.8)
      )
  }
}

// MARK: - Row background (all macOS versions, internal)

/// Hovered mode row: the neutral list-selection wash of a native menu — no per-mode colour, so the
/// list stays one calm surface. `accentColor` is accepted for call-site stability and ignored.
private struct RowBackgroundFallback: ViewModifier {
  var isHovered: Bool
  var accentColor: Color
  @Environment(\.colorScheme) private var colorScheme

  func body(content: Content) -> some View {
    content
      .background(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(isHovered ? MenuBarTokens.hoverFill(colorScheme: colorScheme) : Color.clear)
      )
  }
}
