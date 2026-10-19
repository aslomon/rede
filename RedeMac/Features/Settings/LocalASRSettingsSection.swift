import SwiftUI

/// Modelle tab → "lokale spracherkennung": which engine transcribes locally (Whisper as before,
/// Apple Speech, Moonshine) plus the local live switch. Shown under BOTH processing paths because
/// the "rede Lokal" mode and local live run on the local backend even while the global switch is
/// online. This view only binds `AppState` and `LocalASRManager` to `LocalASRSettingsContent`.
///
/// Nothing here downloads on its own: choosing an engine stores a preference, and the manager only
/// prepares (downloads) an engine after an explicit "laden" / "vorbereiten" tap. "prüfen" calls the
/// offline-only `verifyInstalled`.
struct LocalASRSettingsSection: View {
  @Bindable var appState: AppState
  /// Opens the "lokale modelle" window. nil where the Whisper card below already links to it.
  let onManageModels: (() -> Void)?

  var body: some View {
    let manager = appState.localASRManager
    let model = LocalASRSettingsModel(
      settings: appState.appSettings, readiness: manager.readiness, progress: manager.progress,
      language: appState.transcriptionSettings.language,
      microphoneAuthorized: MicrophonePermissionService.currentStatus.isGranted,
      installedWhisperName: appState.selectedLocalModelIsInstalled
        ? appState.selectedLocalModelDisplayName : nil)
    LocalASRSettingsContent(
      model: model,
      // A running preparation clears the manager's error itself; hide a stale one meanwhile.
      lastError: model.isPreparingAny ? nil : manager.lastError,
      lastFallback: manager.lastFallback,
      onSelect: {
        appState.appSettings = LocalASRSettingsModel.selecting($0, in: appState.appSettings)
      },
      onPrimary: { descriptor, action in
        perform(action, on: descriptor, language: model.asrLanguage)
      },
      onRemove: { remove($0) },
      onLive: {
        appState.appSettings = LocalASRSettingsModel.settingLocalLive($0, in: appState.appSettings)
      },
      onDismissFallback: { manager.recordFallback(nil) },
      onManageModels: onManageModels)
  }

  private func perform(
    _ action: LocalASRSettingsModel.PrimaryAction, on descriptor: LocalASRModelDescriptor,
    language: String
  ) {
    let manager = appState.localASRManager
    switch action {
    case .download, .prepare:
      // The only calls that may fetch files, and only after an explicit "laden" / "vorbereiten" tap.
      manager.prepare(descriptor.selection, language: language)
    case .verify:
      // "prüfen" promises to load nothing, so it takes the offline-only check of files on disk.
      manager.verifyInstalled(descriptor.selection, language: language)
    case .cancel:
      manager.cancelPreparation(descriptor.selection)
    }
  }

  /// The manager only trashes downloaded files. Removing the engine in use returns the choice to
  /// Whisper (the confirmation says so); the stored Whisper id is never touched.
  private func remove(_ descriptor: LocalASRModelDescriptor) {
    let manager = appState.localASRManager
    let selection = descriptor.selection
    Task { @MainActor in
      await manager.remove(selection)
      if manager.lastError == nil, appState.appSettings.selectedLocalASR == selection {
        appState.appSettings = LocalASRSettingsModel.selecting(nil, in: appState.appSettings)
      }
    }
  }
}
