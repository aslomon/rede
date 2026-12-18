import SwiftUI

struct MainPageView: View {
  @Bindable var appState: AppState
  @Namespace private var rowNamespace
  @State private var showSetup = false

  var body: some View {
    VStack(spacing: 0) {
      header
      WorkflowActivityStatus(
        appState: appState,
        lockNote: ProcessingPath.selectorIsLocked(during: appState.currentPhase)
          ? ProcessingPath.selectorLockedHint : nil,
        inset: MenuBarTokens.pageGutter)
      ScrollView {
        VStack(spacing: 0) {
          if !appState.isConfigured { setup }
          workflowList
          if appState.isConfigured { setup }
          RecentDictationsSection(appState: appState)
        }
      }
      .defaultScrollAnchor(.top)
    }
  }

  private var header: some View {
    HStack(spacing: 12) {
      Wordmark(size: 23)
      Spacer(minLength: 8)
      ProcessingPathPicker(appState: appState, style: .compact)
      Button { appState.openSettings() } label: {
        Image(systemName: "gearshape")
          .font(.system(size: 16, weight: .medium))
          .overlay(alignment: .topTrailing) {
            if appState.updateService.availableUpdateVersion != nil {
              Circle().fill(.blue).frame(width: 6, height: 6)
            }
          }
      }
      .buttonStyle(PopoverIconButtonStyle(.quiet))
      .accessibilityLabel("einstellungen")
      .help(appState.updateService.availableUpdateVersion == nil ? "einstellungen" : "update verfügbar")
    }
    .padding(.horizontal, MenuBarTokens.pageGutter)
    .padding(.top, 14)
    .padding(.bottom, 12)
  }

  private var workflowList: some View {
    GlassEffectContainerView(spacing: 0, axis: .vertical) {
      ForEach(appState.mainMenuModeConfigs) { config in
        let available = appState.isWorkflowAvailable(config)
        WorkflowRowView(
          config: config, name: appState.displayName(for: config),
          available: available, configured: appState.isConfigured,
          hotkey: appState.hotkeyLabel(for: config.id),
          detail: appState.workflowSubtitle(for: config),
          namespace: rowNamespace
        ) {
          if !config.isEnabled {
            appState.openSettings(tab: 0)
          } else if available {
            appState.startModeFromPopover(config.id)
          } else if !appState.isConfigured {
            beginSetup()
          } else {
            NotificationCenter.default.post(name: .openLocalModelsWindow, object: nil)
          }
        }
      }
    }
    .padding(.bottom, 6)
  }

  @ViewBuilder private var setup: some View {
    let issues = appState.mainPageReadinessIssues
    let needsInstall = RedeInstallLocationService.shouldOfferMoveToApplications
    let needsAccess = !appState.accessibilityPermissionGranted
    let count = (needsAccess ? 1 : 0) + (needsInstall ? 1 : 0) + (issues.isEmpty ? 0 : 1)
    if count > 0 || !appState.isConfigured {
      VStack(spacing: 10) {
        if appState.isConfigured { Divider() }
        HStack(spacing: 8) {
          if count > 0 {
            Button {
              withRedeAnimation(.easeOut(duration: 0.15)) { showSetup.toggle() }
            } label: {
              Label(setupTitle(count), systemImage: showSetup ? "chevron.down" : "chevron.right")
                .font(.system(size: 12, weight: .medium))
                .frame(minHeight: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showSetup ? "geöffnet" : "geschlossen")
          }
          Spacer()
          if !appState.isConfigured {
            Button("diktat einrichten", action: beginSetup)
              .buttonStyle(PopoverActionButtonStyle(.primary))
          } else if !issues.isEmpty {
            Button("modelle öffnen") {
              NotificationCenter.default.post(name: .openLocalModelsWindow, object: nil)
            }
            .buttonStyle(PopoverActionButtonStyle(.secondary))
          }
        }
        if showSetup { setupDetails(issues, needsInstall: needsInstall, needsAccess: needsAccess) }
        if !appState.isConfigured { Divider() }
      }
      .padding(.horizontal, MenuBarTokens.pageGutter)
      .padding(.vertical, 6)
    }
  }

  private func setupTitle(_ count: Int) -> String {
    if !appState.mainPageReadinessIssues.isEmpty && appState.isConfigured {
      return appState.appSettings.secureLocalModeEnabled ? "modell fehlt" : "OpenAI-Key fehlt"
    }
    if count == 1 {
      if !appState.accessibilityPermissionGranted { return "direktes einfügen freigeben" }
      if RedeInstallLocationService.shouldOfferMoveToApplications { return "installation prüfen" }
    }
    return "\(count) hinweise zur einrichtung"
  }

  @ViewBuilder
  private func setupDetails(_ issues: [MainPageReadinessIssue], needsInstall: Bool, needsAccess: Bool) -> some View {
    if !issues.isEmpty {
      setupRow("waveform", issues.map(\.message).joined(separator: "\n"), "modelle") {
        NotificationCenter.default.post(name: .openLocalModelsWindow, object: nil)
      }
    }
    if needsAccess {
      setupRow("hand.raised", "für direktes einfügen braucht rede zugriff auf die bedienungshilfen.", "öffnen") {
        appState.requestAccessibilityPermission()
      }
    }
    if needsInstall {
      setupRow("folder", "für updates und den anmeldestart gehört rede in den programme-ordner.", "prüfen") {
        appState.openSettings(tab: 4)
      }
    }
  }

  private func setupRow(_ icon: String, _ detail: String, _ label: String, action: @escaping () -> Void) -> some View {
    HStack(spacing: 10) {
      Image(systemName: icon).frame(width: 18).accessibilityHidden(true)
      Text(detail).font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      Button(label, action: action).buttonStyle(PopoverActionButtonStyle(.secondary))
    }
    .padding(.vertical, 3)
  }

  private func beginSetup() {
    NotificationCenter.default.post(name: .openOnboardingWindow, object: nil)
  }
}
