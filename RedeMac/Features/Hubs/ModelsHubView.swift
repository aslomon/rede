import SwiftUI

/// Hub window `modelle`: everything that powers rede, for the ACTIVE processing path only.
/// Online shows online-extras, the OpenAI key and the model offer; local shows local speech
/// recognition (Apple Speech, Moonshine, Whisper) and the language models, plus `dieser Mac`.
/// `ProcessingPath.modelsCards` is the single card list per path — the cards of the other path are
/// hidden, never dimmed, and a local chooser never appears under online. The embedding model is
/// auxiliary Memory behaviour and is managed in the `gedächtnis & privatsphäre` hub instead.
///
/// Local model state is read only while the local path is chosen. This view adds no adoption call:
/// `adoptInstalledLocalModelsIfNeeded()` stays where it was (the popover quick tab, the mode card
/// picker, app start). Hosted by `LocalModelsWindowController`.
struct ModelsHubView: View {
  @Bindable var appState: AppState
  @Bindable var manager: LocalModelManager

  private var path: ProcessingPath { ProcessingPath(settings: appState.appSettings) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        HubHeader(title: HubWindow.modelsTitle, subtitle: subtitle) {
          if path == .local {
            Button {
              Task { await manager.refresh() }
            } label: {
              Label("aktualisieren", systemImage: "arrow.clockwise")
            }
            .buttonStyle(PopoverActionButtonStyle(.secondary))
            .disabled(manager.isRefreshing)
          }
        }

        ForEach(path.modelsCards, id: \.self) { card in
          cardView(card)
        }

        if path == .local {
          thisMacCard
          if let error = manager.lastError { errorBanner(error) }
          footerHint
        }
      }
      // Top inset clears the floating traffic lights (full-size-content title bar).
      .padding(.horizontal, 16)
      .padding(.top, 38)
      .padding(.bottom, 16)
    }
    // A path switch is a different page: it never inherits the other path's scroll offset.
    .id(path == .local)
    // rede voice: SF Rounded for the whole window, matching the popover/onboarding roots.
    .fontDesign(.rounded)
    .tint(RedeBrand.violet)
    .redeAnimation(.easeInOut(duration: 0.2), value: path)
    // Local state is read only under the local path, so an online session never touches it.
    .task(id: path) {
      guard path == .local else { return }
      await manager.refresh()
    }
    // Reads state only: no network, no download. Preparation stays an explicit tap on its row.
    .task(id: path) {
      guard path == .local else { return }
      await appState.localASRManager.refresh(
        language: LocalASRSettingsModel.asrLanguage(appState.transcriptionSettings.language))
    }
  }

  private var subtitle: String {
    switch path {
    case .online:
      return "verarbeitung, OpenAI-zugang und online-extras."
    case .local:
      return "spracherkennung und sprachmodelle auf diesem Mac — laden, nutzen, entfernen."
    }
  }

  @ViewBuilder
  private func cardView(_ card: ProcessingPath.ModelsCard) -> some View {
    switch card {
    case .processing: ProcessingPathCard(appState: appState)
    case .onlineExtras: OnlineExtrasSection(appState: appState)
    case .openAIKey:
      OpenAIKeySection(appState: appState, showsStatusPill: true)
        .settingsGroupBackground()
    case .modelOffer: RecommendedModelOfferBanner(appState: appState)
    case .localSpeech: LocalASRSettingsSection(appState: appState)
    case .whisper: WhisperModelsSection(appState: appState)
    case .localLanguageModel: LocalLanguageModelsSection(appState: appState, manager: manager)
    }
  }

  // MARK: - dieser Mac

  /// Hardware facts first-class: the per-model fit lines are based on them.
  private var thisMacCard: some View {
    SettingsSection("dieser Mac", icon: "laptopcomputer") {
      HStack(spacing: 18) {
        stat("cpu", "chip", manager.system.chipName)
        stat("memorychip", "arbeitsspeicher", manager.system.formattedRAM)
        stat("internaldrive", "frei auf disk", manager.system.formattedFreeDisk)
      }
      .accessibilityElement(children: .combine)
    }
  }

  private func stat(_ symbol: String, _ caption: String, _ value: String) -> some View {
    HStack(spacing: 8) {
      Image(systemName: symbol)
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 1) {
        Text(caption).font(.system(size: 10.5)).foregroundStyle(.secondary)
        Text(value).font(.system(size: 12, weight: .semibold))
      }
    }
  }

  private func errorBanner(_ message: String) -> some View {
    Text(message)
      .font(.system(size: 11))
      .foregroundStyle(.red)
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .tintBanner(.red, cornerRadius: 8)
  }

  private var footerHint: some View {
    Text(
      "modelle werden einmalig von Hugging Face geladen und laufen danach lokal über llama.cpp. "
        + "beim laden ist das internet nötig, dein text wird dabei nicht übertragen."
    )
    .font(.system(size: 10.5))
    .foregroundStyle(.secondary)
    .fixedSize(horizontal: false, vertical: true)
  }
}
