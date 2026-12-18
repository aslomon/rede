import SwiftUI

/// Header/row status pills of the models surfaces, shared by the popover quick view and the models
/// hub so both always say the same thing. Each pill belongs to exactly one processing path card;
/// nothing here reads local state for an online card or the OpenAI key for a local one.
@MainActor
enum ModelsStatusPills {
  // MARK: Online path

  static func onlineExtras(_ appState: AppState) -> RedeStatusPill {
    let live = LiveSettingsModel(
      settings: appState.appSettings, hasAPIKey: appState.hasOpenAIKey,
      microphoneAuthorized: MicrophonePermissionService.currentStatus.isGranted)
    let routing = PurposeRoutingSettingsModel(
      settings: appState.appSettings, hasAPIKey: appState.hasOpenAIKey)
    let active = live.isEffective || (routing.isEnabled && routing.isReady)
    return RedeStatusPill(state: active ? .online : .muted, label: active ? "an" : "aus")
  }

  static func openAIKey(_ appState: AppState) -> RedeStatusPill {
    RedeStatusPill(
      state: appState.hasOpenAIKey ? .online : .warning,
      label: appState.hasOpenAIKey ? "online bereit" : "OpenAI fehlt")
  }

  // MARK: Local path

  static func localAutomatik(enabled: Bool) -> RedeStatusPill {
    RedeStatusPill(state: enabled ? .local : .muted, label: enabled ? "an" : "aus")
  }

  static func whisper(_ appState: AppState) -> RedeStatusPill {
    let installed = !LocalTranscriptionService.installedModels().isEmpty
    if appState.appSettings.selectedLocalASR == nil {
      return RedeStatusPill(
        state: installed ? .local : .download, label: installed ? "Whisper lokal" : "Whisper laden")
    }
    // Another engine is chosen: Whisper is only the fallback, so it is quiet, not a to-do.
    return RedeStatusPill(state: .muted, label: installed ? "nur rückfall" : "optional")
  }

  static func languageModel(_ appState: AppState) -> RedeStatusPill {
    let manager = appState.localModelManager
    let selection = appState.appSettings.selectedLocalLLM
    if selection.isConfigured, manager.installedLlamaCppModel(for: selection.modelID) != nil {
      return RedeStatusPill(state: .ready, label: "gewählt")
    }
    if manager.llamaCppInstalled.isEmpty {
      return RedeStatusPill(state: .download, label: "laden")
    }
    return RedeStatusPill(state: .warning, label: "auswählen")
  }
}
