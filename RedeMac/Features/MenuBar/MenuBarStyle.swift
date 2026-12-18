import SwiftUI

// MARK: - rede brand palette (single source of truth)

/// The rede brand colors. `violet` is THE one UI accent (primary actions, selection, switches) —
/// readable in both schemes. `lime` is not a UI colour: it is the live-audio signal and appears only
/// on ink while a microphone is open (recording pill, live card, popover recording card). `ink` is
/// the dark substrate of those live surfaces. See DESIGN.md (rede edition).
enum RedeBrand {
  static let violet = Color(red: 0.431, green: 0.337, blue: 0.973)  // #6E56F8
  static let lime = Color(red: 0.800, green: 1.000, blue: 0.102)  // #CCFF1A
  static let ink = Color(red: 0.055, green: 0.043, blue: 0.102)  // #0E0B1A

  /// Foreground on ink surfaces (pill, live card, popover recording card). Fixed, never scheme-aware:
  /// ink is dark in both appearances.
  static let onInkPrimary = Color.white.opacity(0.94)
  static let onInkSecondary = Color.white.opacity(0.62)
  static let onInkTertiary = Color.white.opacity(0.38)

  /// The wordmark accent dot: lime on dark surfaces (where it pops), violet on light (where lime
  /// would wash out). Keeps the mark legible in both menu-bar appearances.
  static func dotColor(_ colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? lime : violet
  }

}

// MARK: - Mode accent color (single source of truth)

extension WorkflowType {
  /// The colour that marks a mode wherever it appears (mode cards, recents, stats chips, pill model).
  /// Deliberately neutral for every mode: violet is the app's ONE accent, status colours keep their
  /// meaning, and modes are told apart by name, glyph and hotkey — never by a rainbow of tints.
  /// (Was blue/green/purple/orange/cyan per mode; this single source flips the whole app.)
  var accentColorValue: Color { .secondary }
}

// MARK: - Color-scheme-aware surface tokens

/// Static helpers that produce fills / strokes that read correctly in both
/// light and dark mode. All opacities are chosen so the tinted fills have
/// at least 3:1 contrast against a `.controlBackgroundColor` surface.
enum MenuBarTokens {
  // MARK: Layout

  /// The one content column of the start page: brand mark, mode tiles, section labels and status
  /// text start here, and the gear and the keycaps end at the same distance from the right edge.
  /// Surfaces (banners, cards, footer pill) keep the 16 pt screen padding, so their edges sit just
  /// outside this column.
  static let pageGutter: CGFloat = 18

  /// Corner radius of a settings section card (`settingsGroupBackground`).
  static let sectionCornerRadius: CGFloat = 14

  // MARK: Section cards (settings groups)

  /// Fill of the ONE settings section card: the grouped-list sheet of System Settings — near-white in
  /// light mode, a faint light veil in dark mode. Neutral, no tint, no shadow.
  static func sectionFill(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? Color.white.opacity(0.050) : Color.white.opacity(0.66)
  }

  static func sectionStroke(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.060)
  }

  // MARK: Card fills

  /// Neutral row fill. Light mode is a faint grey so rows stay visible inside the near-white section
  /// cards; dark mode uses `windowBackgroundColor` at a fixed alpha so the row is always legible over
  /// the popover surface.
  static func cardFill(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark
      ? Color(nsColor: .windowBackgroundColor).opacity(0.55)
      : Color.black.opacity(0.035)
  }

  static func cardStroke(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark
      ? Color(nsColor: .separatorColor).opacity(0.55)
      : Color(nsColor: .separatorColor).opacity(0.40)
  }

  // MARK: Accent tint fills (for banners and icon tiles)

  /// Tinted fill for accent-colored cards / icon tiles.
  static func tintFill(_ accent: Color, colorScheme: ColorScheme) -> Color {
    colorScheme == .dark
      ? accent.opacity(0.18)
      : accent.opacity(0.10)
  }

  /// Tinted stroke for accent-colored cards / icon tiles.
  static func tintStroke(_ accent: Color, colorScheme: ColorScheme) -> Color {
    colorScheme == .dark
      ? accent.opacity(0.30)
      : accent.opacity(0.18)
  }

  /// Neutral tile behind a mode or concept icon: monochrome, so the list reads by name and hotkey
  /// instead of by a rainbow of tiles.
  static func iconTileFill(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)
  }

  // MARK: Neutral control fills (buttons, tab bar, hover)

  /// Resting fill of neutral controls (secondary buttons, icon buttons).
  static func controlFill(colorScheme: ColorScheme, hovered: Bool = false) -> Color {
    if colorScheme == .dark {
      return Color.white.opacity(hovered ? 0.15 : 0.095)
    }
    return Color.white.opacity(hovered ? 1.0 : 0.82)
  }

  static func controlStroke(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
  }

  /// Hover wash of a quiet control or a list row.
  static func hoverFill(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.045)
  }

  // MARK: Header band

  /// Transparent so the header sits on the popover's normal background (`.redeSurface`)
  /// instead of a distinct opaque band — it now reads as one continuous, popup-wide surface with
  /// the content. The root surface already provides the dark-mode backstop; the `Divider` below the
  /// header keeps the visual separation.
  static func headerBand(colorScheme _: ColorScheme) -> Color {
    .clear
  }

  // MARK: Keycap tokens (for HotkeyBadge)
  //
  // Centralises the 8 inline color literals that were previously scattered across
  // HotkeyBadge's four private computed vars. LiquidGlass.liquidGlassKeycap() uses
  // these on the macOS 14–25 fallback path.

  /// Keycap background fill — replaces `keyBackgroundColor` in HotkeyBadge.
  static func keycapFill(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark
      ? Color.white.opacity(0.12)
      : Color.white.opacity(0.85)
  }

  /// Keycap border stroke — replaces `keyStrokeColor` in HotkeyBadge.
  static func keycapStroke(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark
      ? Color.white.opacity(0.20)
      : Color.black.opacity(0.14)
  }

  /// Keycap label foreground — replaces `keyTextColor` in HotkeyBadge.
  static func keycapText(colorScheme: ColorScheme) -> Color {
    colorScheme == .dark
      ? Color.white.opacity(0.84)
      : Color.black.opacity(0.72)
  }
}
