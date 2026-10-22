import SwiftUI

/// Facet `protokolle`: the two on-device text/metadata logs — `app-protokoll` (where you dictated)
/// and `lern-protokoll` (your corrections). Both render their clear action with scope copy, and
/// both stay visible while their switch is off, so "hidden" never reads as "deleted".
struct MemoryLogsFacet: View {
  @Bindable var appState: AppState

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      PasteContextSection(appState: appState)
      Divider().opacity(0.4)
      ImprovementSection(appState: appState)
    }
  }
}
