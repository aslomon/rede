import AppKit
import SwiftUI

// MARK: - Brand mark

/// Small rede brand mark (the menu-bar bars), tinted to the foreground colour. Loaded from the
/// bundled `menubar_icon` resource via NSImage (it is not in an asset catalog, so `Image("…")` can't
/// find it). Used in the popover AND window headers for a consistent brand anchor.
struct BrandMark: View {
  var size: CGFloat = 15

  var body: some View {
    Image(nsImage: NSImage(named: "menubar_icon") ?? NSImage())
      .resizable()
      .renderingMode(.template)
      .aspectRatio(contentMode: .fit)
      .frame(width: size, height: size)
      .foregroundStyle(.primary)
      .accessibilityHidden(true)
  }
}

/// The rede wordmark: lowercase "rede" in SF Rounded bold + an oversized brand accent dot —
/// "rede." IS the name. The dot is a drawn circle (bigger and bolder than a typographic period),
/// lime on dark surfaces and violet on light (lime washes out on white) — see RedeBrand.dotColor.
struct Wordmark: View {
  var size: CGFloat = 16
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: size * 0.07) {
      Text("rede")
        .font(.system(size: size, weight: .bold, design: .rounded))
        .foregroundStyle(.primary)
      Circle()
        .fill(RedeBrand.dotColor(colorScheme))
        .frame(width: size * 0.30, height: size * 0.30)
        // Sit the dot on the text baseline (a period rests there too).
        .alignmentGuide(.firstTextBaseline) { dimension in dimension[.bottom] }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("rede")
  }
}

// MARK: - Root router

struct MenuBarView: View {
  @Bindable var appState: AppState

  let presentation: PopoverPresentation

  private static let pageAnimation = Animation.easeInOut(duration: 0.16)

  var body: some View {
    PopoverViewport(
      availableHeight: presentation.heightLimit,
      preferredHeight: appState.page == .settings ? PopoverPresentation.settingsHeight : nil
    ) {
      ZStack(alignment: .top) {
        pageContent(for: appState.page)
          .id(appState.page)
          .redeTransition(.opacity)
      }
      .id(presentation.openingCount)
      .clipped()
      .redeAnimation(Self.pageAnimation, value: appState.page)
    } footer: {
      AppFooter(appState: appState)
    }
    // The native material matches the NSPopover-drawn arrow. See PopoverBackdrop.
    .popoverSurface()
    .fontDesign(.rounded)
    .tint(RedeBrand.violet)
  }

  @ViewBuilder
  private func pageContent(for page: PopoverPage) -> some View {
    switch page {
    case .main:
      MainPageView(appState: appState)
    case .settings:
      SettingsPageView(appState: appState)
    case .workflow:
      WorkflowPageView(appState: appState)
    }
  }

}

// MARK: - Shared footer (used on all pages)

/// Quiet footer: status left, optional update hint and a text-only quit affordance right.
/// The update button is the popover's secondary entry into the updater (primary lives in
/// Einstellungen → System → Updates); it appears only while a gentle update reminder waits.
private struct AppFooter: View {
  @Bindable var appState: AppState

  /// Stateless on purpose: it only reads the observable service, so a fresh one per render is fine.
  private var updates: UpdateSettingsModel {
    UpdateSettingsModel(
      service: appState.updateService, isBusy: { appState.updateService.isBusy() })
  }

  /// „läuft“ only while nothing is missing — no model, no key, no accessibility right. Otherwise
  /// one calm „eingeschränkt“, so a ready signal never sits next to a not-ready banner.
  private var footerStatusPill: RedeStatusPill {
    let isComplete =
      appState.mainPageReadinessIssues.isEmpty && appState.accessibilityPermissionGranted
    return isComplete
      ? RedeStatusPill(state: .ready, label: "läuft")
      : RedeStatusPill(state: .warning, label: "eingeschränkt")
  }

  var body: some View {
    HStack(spacing: 8) {
      if appState.isConfigured {
        if appState.page == .main {
          Text(appState.appSettings.hotkeyMode == .hold ? "tasten zum diktieren halten" : "erneut drücken zum stoppen")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        } else {
          footerStatusPill
        }
      }

      Spacer()

      // `.available` opens the update UI; `.staged` installs (a check is a no-op there).
      if let hint = updates.footerHint {
        Button(hint.label) {
          updates.performFooterHint()
        }
        .buttonStyle(PopoverActionButtonStyle(.primary))
        .disabled(!hint.isEnabled)
        .help(hint.help)
      }

      Button {
        NSApplication.shared.terminate(nil)
      } label: {
        Text("beenden")
          .frame(minWidth: 24, minHeight: 24)
      }
      .buttonStyle(FooterTextButtonStyle())
      .fixedSize()
      .layoutPriority(1)
      .accessibilityLabel("rede beenden")
      .keyboardShortcut("q", modifiers: .command)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }
}

/// Text-only tertiary affordance for deliberately quiet actions (footer "beenden",
/// "alle anzeigen" in the recents section) — the sanctioned exception to the fill/stroke rule.
struct FooterTextButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 10.5, weight: .medium))
      .foregroundStyle(.tertiary)
      .padding(.horizontal, 2)
      .padding(.vertical, 4)
      .contentShape(Rectangle())
      .opacity(isEnabled ? (configuration.isPressed ? 0.55 : 1) : 0.4)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }
}

// MARK: - Subtle Button Style

struct SubtleButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.5 : 1.0)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }
}
