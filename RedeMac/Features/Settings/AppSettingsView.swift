import AppKit
import SwiftUI

// MARK: - App settings (Tab 4: app)

/// Tab "app": maintenance of the app itself. No dictation behaviour lives here any more —
/// recording, hotkeys and sounds are the first card of the modi tab (`DictationBehaviorSection`).
struct AppSettingsView: View {
  @Bindable var appState: AppState

  @Environment(\.colorScheme) private var colorScheme

  @State private var launchAtLoginService = LaunchAtLoginService()
  @State private var currentInstallLocation = RedeInstallLocationService.currentInstallLocation
  @State private var installActionErrorText: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      // Section order (DESIGN.md D2 renewal):
      // (1) Bedienungshilfen — blocking prerequisite
      // (2) Installation & Start — blocking prerequisite
      // (3) Einrichtung
      // (4) Updates
      // (5) Über & Lizenzen
      // (6) Sauber Entfernen — destructive, always trails
      AccessibilityPermissionSection(appState: appState)
        .settingsGroupBackground()
        .id(SettingsAnchor.accessibility)

      installationAndStartSection
        .settingsGroupBackground()

      setupSection
        .settingsGroupBackground()

      if UpdateService.isAvailable {
        UpdatesSettingsSection(appState: appState)
          .settingsGroupBackground()
      }

      LicensesSection()
        .settingsGroupBackground()

      CleanupSection(appState: appState)
        .settingsGroupBackground()
    }
    .padding(16)
    .onAppear {
      launchAtLoginService.refresh()
      appState.updateService.refresh()
      refreshInstallState()
    }
  }

  // MARK: - Installation & Start (install location + login start, consolidated)

  private var installationAndStartSection: some View {
    // Plain section (SectionLabel + content), matching the other System sections.
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        SectionLabel(text: "installation & start", icon: "arrow.down.app")
        RedeStatusPill(
          state: currentInstallLocation == .applications ? .ready : .warning,
          label: currentInstallLocation == .applications ? "sitzt" : "prüfen"
        )
        Spacer()
      }

      Text(installationHeadline)
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(.primary)

      Text(installationDetail)
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

      Text(RedeInstallLocationService.bundleURL.path)
        .font(.system(size: 10.5, design: .monospaced))
        .foregroundStyle(.secondary)
        .textSelection(.enabled)

      if !RedeInstallLocationService.otherInstalledBundleURLs.isEmpty {
        Text("weitere rede-kopien auf diesem Mac können doppelte login-items auslösen.")
          .font(.system(size: 10.5))
          .foregroundStyle(.orange)
          .fixedSize(horizontal: false, vertical: true)
      }

      installActionButtons

      if let installActionErrorText {
        Text(installActionErrorText)
          .font(.system(size: 10.5))
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
      }

      // Status → action → optional details: the long rationale lives behind the disclosure
      // (DESIGN.md: kein dauerhafter Erklärungstext).
      InfoDisclosure("warum /Applications?") {
        Text(
          "für direktes einfügen und stabile hotkeys: rede einmal nach /Applications legen, "
            + "danach mikrofon und bedienungshilfen erlauben. so bleiben anmeldestart, updates "
            + "und TCC-freigaben an einer einzigen app-kopie hängen."
        )
      }

      launchAtLoginRow
    }
  }

  private var installActionButtons: some View {
    HStack(spacing: 8) {
      if RedeInstallLocationService.shouldOfferMoveToApplications {
        Button {
          moveToApplications()
        } label: {
          Label("nach /Applications bewegen", systemImage: "arrow.down.app.fill")
        }
        .buttonStyle(PopoverActionButtonStyle(.warning))
      }

      Button {
        revealInFinder(urls: [RedeInstallLocationService.bundleURL])
      } label: {
        Label("im Finder zeigen", systemImage: "finder")
      }
      .buttonStyle(PopoverActionButtonStyle(.secondary))

      if !RedeInstallLocationService.otherInstalledBundleURLs.isEmpty {
        Button {
          revealInFinder(urls: RedeInstallLocationService.otherInstalledBundleURLs)
        } label: {
          Label("weitere kopien zeigen", systemImage: "square.stack.3d.up")
        }
        .buttonStyle(PopoverActionButtonStyle(.warning))
      }
    }
  }

  private var launchAtLoginRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      Toggle(
        isOn: Binding(
          get: { launchAtLoginService.isEnabled },
          set: { launchAtLoginService.setEnabled($0) }
        )
      ) {
        Label("rede automatisch starten", systemImage: "power")
          .labelStyle(QuietToggleLabelStyle())
      }
      .toggleStyle(.switch)
      .controlSize(.small)

      Text(launchAtLoginService.errorText ?? launchAtLoginService.helperText)
        .font(.system(size: 10.5))
        .foregroundStyle(
          launchAtLoginService.errorText == nil
            ? AnyShapeStyle(.secondary)
            : AnyShapeStyle(.red)
        )
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Einrichtung

  private var setupSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionLabel(text: "einrichtung", icon: "sparkles")

      Text("die geführte ersteinrichtung jederzeit erneut durchlaufen.")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

      Button {
        NotificationCenter.default.post(name: .openOnboardingWindow, object: nil)
      } label: {
        Label("einrichtung erneut starten", systemImage: "arrow.counterclockwise")
      }
      .buttonStyle(PopoverActionButtonStyle(.secondary))
    }
  }

  // MARK: - Helpers

  private var installationHeadline: String {
    switch currentInstallLocation {
    case .applications:
      return "rede liegt am richtigen ort."
    case .userApplications:
      return "rede liegt noch in ~/Applications."
    case .outsideApplications:
      return "rede liegt noch nicht in /Applications."
    case .unknown:
      return "der installationsort konnte nicht sicher erkannt werden."
    }
  }

  private var installationDetail: String {
    switch currentInstallLocation {
    case .applications:
      if RedeInstallLocationService.otherInstalledBundleURLs.isEmpty {
        return "für stabile login-items und updates nur diese kopie weiterverwenden."
      }
      return "diese kopie ist korrekt. zusätzliche kopien solltest du später entfernen."
    case .userApplications:
      return "für stabile hotkeys und login-items sollte rede nur aus /Applications laufen."
    case .outsideApplications:
      return
        "verschiebe rede einmal nach /Applications, damit anmeldestart und hotkeys sauber bleiben."
    case .unknown:
      return "öffne rede möglichst direkt aus /Applications."
    }
  }

  private func refreshInstallState() {
    currentInstallLocation = RedeInstallLocationService.currentInstallLocation
    installActionErrorText = nil
  }

  private func moveToApplications() {
    installActionErrorText = nil

    do {
      try RedeInstallLocationService.moveToApplicationsAndRelaunch()
    } catch {
      installActionErrorText = error.localizedDescription
    }
  }

  private func revealInFinder(urls: [URL]) {
    guard !urls.isEmpty else { return }
    NSWorkspace.shared.activateFileViewerSelecting(urls)
  }
}
