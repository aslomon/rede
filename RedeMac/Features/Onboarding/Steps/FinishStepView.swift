import SwiftUI

/// Final step: a recap of what got configured. The primary "fertig" and secondary "zu den
/// einstellungen" buttons live in the shared footer (change 4). This step owns only the recap.
struct FinishStepView: View {
  @Bindable var appState: AppState
  /// Invoked by the footer's "zu den einstellungen": finishes onboarding, closes the wizard, opens
  /// the popover settings. Wired by the wizard root so this step stays free of window plumbing.
  let onOpenSettings: () -> Void

  @State private var launchAtLoginService = LaunchAtLoginService()

  private var micGranted: Bool { MicrophonePermissionService.currentStatus.isGranted }

  var body: some View {
    VStack(alignment: .leading, spacing: OnboardingChrome.contentSpacing) {
      OnboardingCard {
        VStack(alignment: .leading, spacing: 10) {
          OnboardingRecapRow(
            title: "mikrofon",
            detail: micGranted ? "erlaubt" : "noch nicht erteilt — kannst du später nachholen.",
            isPositive: micGranted)
          OnboardingRecapRow(
            title: "bedienungshilfen",
            detail: appState.accessibilityPermissionGranted
              ? "erkannt — direktes einfügen ist frei." : "noch nicht erkannt.",
            isPositive: appState.accessibilityPermissionGranted)
          OnboardingRecapRow(
            title: "verarbeitung",
            detail: processingDetail,
            isPositive: processingReady)
          OnboardingRecapRow(
            title: "transkription",
            detail: transcriptionDetail,
            isPositive: transcriptionReady)
          // One row per enabled mode, from the same readiness as the popover banner.
          ForEach(appState.modeReadinessRows) { row in
            OnboardingRecapRow(title: row.name, detail: row.detail, isPositive: row.isReady)
          }
          OnboardingRecapRow(
            title: "hotkeys",
            detail: hotkeysDetail,
            isPositive: true)
          OnboardingRecapRow(
            title: "extras",
            detail: extrasDetail,
            isPositive: launchAtLoginService.isEnabled
              || appState.appSettings.soundFeedbackEnabled
              || appState.isUnifiedMemoryEnabled)
        }
      }

      // discoverCard collapsed behind InfoDisclosure (change 12)
      InfoDisclosure("was du später entdecken kannst") {
        discoverContent
      }
    }
    .onAppear { launchAtLoginService.refresh() }
  }

  // MARK: - Discover content (behind InfoDisclosure, change 12)

  /// Surfaces the optional, on-device extras a first-run user wouldn't otherwise discover.
  private var discoverContent: some View {
    VStack(alignment: .leading, spacing: 8) {
      discoverRow(
        "clock.arrow.circlepath",
        "verlauf & diktier-statistik — opt-in, liegt lokal auf deinem Mac.")
      discoverRow(
        "wand.and.stars",
        "lernt aus deinen korrekturen und schlägt feste wörterbuch-wörter vor.")
      discoverRow(
        "character.cursor.ibeam",
        "eigene begriffe und ersetzungen für namen, marken und fachwörter — im tab wörter.")
    }
  }

  private func discoverRow(_ icon: String, _ text: String) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: icon)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.blue)
        .frame(width: 16)
        .accessibilityHidden(true)
      Text(text)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Recap derivations

  private var isLocal: Bool { appState.appSettings.secureLocalModeEnabled }

  private var processingReady: Bool {
    isLocal ? appState.localTranscriptionReady : appState.hasOpenAIKey
  }

  private var processingDetail: String {
    if isLocal { return "lokal · sicher — inhalte bleiben auf diesem Mac." }
    return appState.hasOpenAIKey
      ? "online · OpenAI — API-Key hinterlegt." : "online gewählt, aber noch kein API-Key."
  }

  /// Online names no transcription model: the API default is not the UI's to claim.
  private var transcriptionReady: Bool {
    isLocal ? appState.localTranscriptionReady : appState.hasOpenAIKey
  }

  private var transcriptionDetail: String {
    if !isLocal { return "OpenAI-Transkription." }
    return appState.localTranscriptionReady
      ? appState.localTranscriptionSubtitle : "lokale spracherkennung fehlt noch."
  }

  private var hotkeysDetail: String {
    let trigger = appState.appSettings.hotkeyMode == .hold ? "halten" : "umschalten"
    return "pro modus ein hotkey — im \(trigger)-modus."
  }

  private var extrasDetail: String {
    var active: [String] = []
    if launchAtLoginService.isEnabled { active.append("autostart") }
    if appState.appSettings.soundFeedbackEnabled { active.append("töne") }
    if appState.isUnifiedMemoryEnabled { active.append("verlauf & memory") }
    guard !active.isEmpty else { return "keine extras eingeschaltet — geht jederzeit in den einstellungen." }
    return active.joined(separator: " · ")
  }
}
