import SwiftUI

/// Step: the models. Online and local processing are exclusive, so the step shows only the path
/// selected in the previous step. The local path reuses the engine rows of `lokale spracherkennung`
/// (Whisper, Apple Speech, Moonshine) so a newcomer can finish with Apple Speech and no Whisper —
/// the gate (`canAdvance(.models)`) and the recap read the same engine-aware readiness as the app.
/// Whisper loading is only offered while Whisper is the chosen engine.
struct ModelsStepView: View {
  @Bindable var appState: AppState

  var body: some View {
    VStack(alignment: .leading, spacing: OnboardingChrome.contentSpacing) {
      if appState.appSettings.secureLocalModeEnabled {
        LocalASRSettingsSection(appState: appState, whisperSetup: WhisperSetup(appState: appState))
        localRewriteCard
      } else {
        onlineModelsCard
      }
    }
    // Reads state only: no network, no download. Preparation stays an explicit tap.
    .task(id: appState.appSettings.secureLocalModeEnabled) {
      guard appState.appSettings.secureLocalModeEnabled else { return }
      await appState.localASRManager.refresh(
        language: LocalASRSettingsModel.asrLanguage(appState.transcriptionSettings.language))
    }
  }

  // MARK: - Whisper (transcription)

  private var onlineModelsCard: some View {
    OnboardingCard {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 6) {
          SectionLabel(text: "online-modelle", icon: "key.fill")
          Spacer()
          RedeStatusPill(
            state: appState.hasOpenAIKey ? .online : .warning,
            label: appState.hasOpenAIKey ? "OpenAI bereit" : "OpenAI fehlt"
          )
        }

        Text(
          appState.hasOpenAIKey
            ? "OpenAI verarbeitet diktat und text über die API."
            : "trage zuerst deinen OpenAI API-Key ein, damit online-transkription und umschreiben funktionieren."
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  // MARK: - Local rewrite model — optional

  private var localRewriteCard: some View {
    OnboardingCard {
      VStack(alignment: .leading, spacing: 8) {
        SectionLabel(text: "sprachmodell", icon: "text.bubble")
        InfoDisclosure("wofür") {
          Text(
            "schreibt E-Mails, Prompts und Beiträge und übersetzt ins Englische. für Diktat optional."
          )
        }

        LocalLLMModelPicker(appState: appState)
      }
    }
  }
}

/// Controls for the selected Whisper engine. Keep the download next to the choice it affects.
struct WhisperSetup: View {
  @Bindable var appState: AppState
  @State private var transcriptionRecheckToken = 0

  private var localModelOptions: [LocalTranscriptionModel] {
    _ = transcriptionRecheckToken
    return LocalTranscriptionService.modelOptions()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      modelPicker
      HStack(spacing: 10) {
        if appState.selectedLocalModelIsInstalled {
          Label("einsatzbereit", systemImage: "checkmark.circle.fill")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
        } else {
          downloadControls
        }
        Button("prüfen") { transcriptionRecheckToken += 1 }
          .buttonStyle(PopoverActionButtonStyle(.quiet))
          .disabled(appState.isDownloadingLocalModel)
      }
      if let errorText = appState.localModelDownloadErrorText {
        Text(errorText)
          .font(.system(size: 11))
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.leading, 35)
    .padding(.bottom, 8)
  }

  private var modelPicker: some View {
    HStack(spacing: 8) {
      Text("modell")
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
      Picker(
        "",
        selection: Binding(
          get: { appState.selectedLocalModelName },
          // Same call as `nutzen` in the hub and the quick tab, so every surface stores the same.
          set: {
            appState.appSettings = LocalASRSettingsModel.choosingWhisperModel(
              $0, in: appState.appSettings)
          }
        )
      ) {
        ForEach(localModelOptions) { model in
          Text("\(model.displayName) · \(model.installStateLabel)").tag(model.id)
        }
      }
      .labelsHidden()
      .controlSize(.small)
      .accessibilityLabel("Whisper-Modell")
      .disabled(appState.isDownloadingLocalModel)
    }
  }

  @ViewBuilder
  private var downloadControls: some View {
    if let progress = appState.localModelDownloadProgress {
      VStack(alignment: .leading, spacing: 4) {
        ProgressView(value: progress)
        Text(appState.localModelDownloadStatusText ?? "modell wird geladen …")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
      }
    } else {
      Button(appState.localModelDownloadButtonTitle) {
        appState.installSelectedLocalModel()
      }
      .controlSize(.small)
      .buttonStyle(PopoverActionButtonStyle(.primary))
      .disabled(appState.selectedLocalModelIsInstalled || appState.isDownloadingLocalModel)
    }
  }
}
