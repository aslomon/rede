import SwiftUI

/// Facet `gedächtnis`: the Memory master (moved from the vocabulary tab), the Apple Mail cards
/// (moved verbatim — `MailConnectorSettingsController.userSet` stays the only writer of the
/// connector consent), the learning switch and the embedding model. Opening the facet only reads
/// local model state; it never asks Mail and never starts a download.
struct MemoryMemoryFacet: View {
  @Bindable var appState: AppState
  @Bindable var navigation: MemoryHubNavigation

  private var writingStyleSection: some View {
    SettingsSection("schreibstil", icon: "textformat",
      caption: "wenn du das einschaltest, erkennt rede auf diesem Mac typische satzlängen und "
        + "satzmuster aus mindestens drei diktaten oder prompts in deinem verlauf. rede korrigiert "
        + "dein Diktat behutsam und nutzt deinen stil auch beim umschreiben. deine wünsche zu ton "
        + "und form gehen vor.") {
      Toggle("meinen schreibstil nutzen", isOn: $appState.appSettings.useWritingStyle)
        .toggleStyle(.switch)
        .controlSize(.small)
      Text(MemoryPrivacyCopy.writingStyleFlow(ProcessingPath(settings: appState.appSettings)))
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      if !appState.isArchiveEnabled {
        HStack {
          Text("der schreibstil braucht den verlauf. er ist gerade aus.")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
          Button("verlauf öffnen") { navigation.facet = .history }
            .buttonStyle(PopoverActionButtonStyle(.quiet))
        }
      } else if appState.appSettings.useWritingStyle {
        Text(styleStatus)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
      }
    }
  }

  private var styleStatus: String {
    guard appState.rewriteBackendReady(for: .transcription) else {
      return "pausiert, bis dein sprachmodell bereit ist."
    }
    return appState.writingStyle == nil
      ? "rede braucht noch mehr text aus deinem verlauf." : "dein schreibstil ist bereit."
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      writingStyleSection
      MemoryMasterSection(appState: appState, onShowSuggestions: { navigation.facet = .logs })
      MailMemorySettingsSection(appState: appState)
      EmbeddingModelSection(appState: appState, manager: appState.localModelManager)
    }
    .task {
      // The embedding state is local Memory state on both processing paths.
      await appState.localModelManager.refresh()
    }
  }
}
