import SwiftUI

/// Popover tab "modelle": the provider choice and one status row per card of the active path, then
/// the button that opens the models hub. Heavy management (loading, using, removing, the OpenAI key)
/// lives in the hub window — a transient popover is the wrong place for it.
///
/// Path-exclusive like the hub: `ProcessingPath.modelsCards` decides the rows, the other path's rows
/// are absent. Local model state is read (and adopted) only while the local path is chosen, so an
/// online session never touches the local choices stored for later.
struct ModelsQuickView: View {
  @Bindable var appState: AppState

  private var path: ProcessingPath { ProcessingPath(settings: appState.appSettings) }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      ProcessingPathCard(appState: appState)

      SettingsSection("modelle", icon: "shippingbox") {
        VStack(spacing: 6) {
          ForEach(path.modelsCards.filter { $0 != .processing && $0 != .modelOffer }, id: \.self) { card in
            row(for: card)
          }
        }
        Button {
          NotificationCenter.default.post(name: .openLocalModelsWindow, object: nil)
        } label: {
          Label("\(HubWindow.modelsTitle) öffnen", systemImage: "macwindow")
        }
        .buttonStyle(PopoverActionButtonStyle(.secondary))
        .accessibilityLabel("\(HubWindow.modelsTitle) öffnen")
      }
    }
    .padding(16)
    .redeAnimation(.easeInOut(duration: 0.2), value: path)
    // Local model state is read (and adopted) only while the local path is chosen.
    .task(id: path) {
      guard path == .local else { return }
      await appState.localModelManager.refresh()
      // Downloaded models should be selected/usable without a manual pick.
      appState.adoptInstalledLocalModelsIfNeeded()
    }
    // Reads state only: no network, no download. Preparation stays an explicit tap in the hub.
    .task(id: path) {
      guard path == .local else { return }
      await appState.localASRManager.refresh(
        language: LocalASRSettingsModel.asrLanguage(appState.transcriptionSettings.language))
    }
  }

  @ViewBuilder
  private func row(for card: ProcessingPath.ModelsCard) -> some View {
    switch card {
    case .processing:
      EmptyView()
    case .onlineExtras:
      QuickStatusRow(icon: "cloud", title: "online-extras") {
        ModelsStatusPills.onlineExtras(appState)
      }
    case .localAutomatik:
      QuickStatusRow(icon: "wand.and.stars.inverse", title: "automatik · lokal") {
        ModelsStatusPills.localAutomatik(enabled: appState.appSettings.localPurposeRoutingEnabled)
      }
    case .openAIKey:
      QuickStatusRow(icon: "key.fill", title: "OpenAI API Key") {
        ModelsStatusPills.openAIKey(appState)
      }
    case .modelOffer:
      EmptyView()  // an offer, not a state: it appears in the hub only while it is open
    case .localSpeech:
      let model = LocalASRSettingsSection.makeModel(appState)
      QuickStatusRow(icon: "waveform.and.mic", title: "lokale spracherkennung") {
        LocalASRStatusPill(pill: model.headerPill)
      }
    case .whisper:
      QuickStatusRow(icon: "waveform", title: "Whisper") {
        ModelsStatusPills.whisper(appState)
      }
    case .localLanguageModel:
      QuickStatusRow(icon: "text.bubble", title: "sprachmodell") {
        ModelsStatusPills.languageModel(appState)
      }
    }
  }
}
