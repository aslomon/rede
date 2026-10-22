import SwiftUI

/// Hub window `gedächtnis & privatsphäre`: everything rede remembers or logs, with its switches,
/// where the content goes on the active path, and its clear actions — in one place instead of four.
/// Facets (`RedeTabBar`): übersicht · verlauf · gedächtnis · protokolle. Each facet is its own
/// `ScrollView` identified by the facet, so switching never inherits another facet's scroll offset.
/// Hosted by `ArchiveWindowController`; `.openArchiveWindow` can deep-link to a facet.
struct MemoryPrivacyHubView: View {
  @Bindable var appState: AppState
  @Bindable var navigation: MemoryHubNavigation

  var body: some View {
    VStack(spacing: 0) {
      // Header and facet bar stay fixed above the scrolling facet.
      VStack(alignment: .leading, spacing: 12) {
        HubHeader(title: HubWindow.memoryTitle, subtitle: subtitle)
        RedeTabBar(
          selection: $navigation.facet,
          items: MemoryHubFacet.allCases.map { facet in
            RedeTabItem(
              tag: facet, label: facet.label, icon: facet.icon,
              badge: facet == .logs ? appState.improvementSuggestions.count : nil)
          }
        )
        .accessibilityLabel(HubWindow.memoryTitle)
      }
      // Top inset clears the floating traffic lights (full-size-content title bar).
      .padding(.horizontal, 16)
      .padding(.top, 38)
      .padding(.bottom, 10)

      ScrollView {
        facetContent
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 16)
          .padding(.top, 6)
          .padding(.bottom, 16)
      }
      .id(navigation.facet)
    }
    // rede voice: SF Rounded for the whole window, matching the popover/onboarding roots.
    .fontDesign(.rounded)
    .tint(RedeBrand.violet)
  }

  private var subtitle: String {
    "was rede speichert und protokolliert — lokal auf diesem Mac, mit allen schaltern und löschaktionen."
  }

  @ViewBuilder
  private var facetContent: some View {
    switch navigation.facet {
    case .overview: MemoryOverviewFacet(appState: appState, navigation: navigation)
    case .history: MemoryHistoryFacet(appState: appState)
    case .memory: MemoryMemoryFacet(appState: appState, navigation: navigation)
    case .logs: MemoryLogsFacet(appState: appState)
    }
  }
}
