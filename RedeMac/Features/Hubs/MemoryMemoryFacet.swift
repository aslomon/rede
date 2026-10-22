import SwiftUI

/// Facet `gedächtnis`: the Memory master (moved from the vocabulary tab), the Apple Mail cards
/// (moved verbatim — `MailConnectorSettingsController.userSet` stays the only writer of the
/// connector consent), the learning switch and the embedding model. Opening the facet only reads
/// local model state; it never asks Mail and never starts a download.
struct MemoryMemoryFacet: View {
  @Bindable var appState: AppState
  @Bindable var navigation: MemoryHubNavigation

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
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
