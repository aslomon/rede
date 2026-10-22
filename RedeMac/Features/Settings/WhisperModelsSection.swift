import SwiftUI

/// Whisper (WhisperKit) transcription models inside the models hub, shown under the local path only.
/// Every model is a `ModelManagementRow`, so Whisper rows load, use, re-load and delete exactly like
/// the language-model rows. Disk-truth state comes from `LocalTranscriptionService`; mutations route
/// through `AppState`. `nutzen` goes through `LocalASRSettingsModel.choosingWhisperModel`, the same
/// call as every other surface, so hub, quick view and wizard store identical settings. Everything
/// stays on the device.
struct WhisperModelsSection: View {
  @Bindable var appState: AppState

  /// Bumped by the header action to force a fresh disk read of the installed models.
  @State private var recheckToken = 0

  /// All catalog + installed Whisper models. Each recompute re-reads the disk so install/delete
  /// reflect live; the token makes the explicit re-check re-run it.
  private var models: [LocalTranscriptionModel] {
    _ = recheckToken
    return LocalTranscriptionService.modelOptions()
  }

  /// Whisper is the ACTIVE local engine only while no Apple Speech / Moonshine engine is chosen.
  private var usesWhisper: Bool { appState.appSettings.selectedLocalASR == nil }

  private static let sourceLine = "quelle argmaxinc/whisperkit-coreml"

  var body: some View {
    SettingsSection(
      "lokale transkription (Whisper)",
      icon: "waveform",
      action: appState.isDownloadingLocalModel
        ? nil : (label: "prüfen", perform: { recheckToken += 1 }),
      caption: usesWhisper ? nil : LocalASRSettingsCopy.whisperInactiveCaption,
      trailing: { ModelsStatusPills.whisper(appState) }
    ) {
      ForEach(models) { model in
        row(model)
      }

      if appState.isDownloadingLocalModel {
        downloadProgress
      } else if appState.localModelPreparing {
        preparingRow
      }

      if let error = appState.localModelDownloadErrorText {
        Text(error)
          .font(.system(size: 10.5))
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private func row(_ model: LocalTranscriptionModel) -> some View {
    let isActive = usesWhisper && appState.selectedLocalModelName == model.id
    let size = model.sizeLabel ?? "—"
    return ModelManagementRow(
      title: model.displayName,
      marker: isActive ? .active : (model.isInstalled ? .installed : .available),
      stateText: model.isInstalled ? "geladen · \(size)" : "nicht geladen · \(size)",
      facts: Self.sourceLine,
      use: model.isInstalled && !isActive
        ? {
          appState.appSettings = LocalASRSettingsModel.choosingWhisperModel(
            model.id, in: appState.appSettings)
        } : nil,
      load: model.isInstalled ? nil : { appState.installLocalModel(named: model.id) },
      // Whisper keeps its existing „neu laden“: it removes the files and loads them fresh.
      recheck: model.isInstalled ? { appState.reinstallLocalTranscriptionModel(model.id) } : nil,
      recheckLabel: "neu laden (entfernt und lädt frisch)",
      deletion: model.isInstalled
        ? ModelManagementRow.Deletion(
          displayName: model.displayName, freedSizeText: model.sizeLabel,
          perform: { appState.deleteLocalTranscriptionModel(model.id) }) : nil,
      actionsDisabled: appState.isDownloadingLocalModel
    )
  }

  private var downloadProgress: some View {
    VStack(alignment: .leading, spacing: 4) {
      ProgressView(value: appState.localModelDownloadProgress ?? 0)
      Text(appState.localModelDownloadStatusText ?? "modell wird geladen …")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
    }
  }

  /// Shown while a model loads into memory — large models take minutes on first use, so this makes
  /// the wait explicit instead of letting a slow first dictation read as a hang.
  private var preparingRow: some View {
    HStack(spacing: 8) {
      ProgressView().controlSize(.small)
      Text("modell wird vorbereitet … große modelle brauchen beim ersten mal einige minuten.")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
