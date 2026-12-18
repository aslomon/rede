import SwiftUI

/// Facet `übersicht`: the consent summary. One row each for verlauf, memory, Apple Mail, feldtext
/// and the two protokolle — state, where the content goes on the ACTIVE path, and a jump to the
/// place that controls it. Read-only: every switch lives in its own facet.
struct MemoryOverviewFacet: View {
  @Bindable var appState: AppState
  @Bindable var navigation: MemoryHubNavigation

  private var path: ProcessingPath { ProcessingPath(settings: appState.appSettings) }

  private var fieldText: FieldTextSummary {
    FieldTextSummary(
      modes: appState.mainMenuModeConfigs,
      accessibilityGranted: appState.accessibilityPermissionGranted)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(
        "alles hier liegt lokal auf diesem Mac. unter „\(pathName)“ geht davon einiges in anfragen "
          + "an \(path == .online ? "OpenAI" : "dein lokales sprachmodell") — jede zeile sagt, was."
      )
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)

      VStack(spacing: 6) {
        QuickStatusRow(
          icon: "clock.arrow.circlepath", title: "verlauf",
          detail: MemoryPrivacyCopy.archiveFlow(path),
          jump: (label: "öffnen", perform: { navigation.facet = .history })
        ) { archivePill }

        QuickStatusRow(
          icon: "textformat", title: "schreibstil",
          detail: MemoryPrivacyCopy.writingStyleFlow(path),
          jump: (label: "öffnen", perform: { navigation.facet = .memory })
        ) {
          RedeStatusPill(state: .muted, label: MemoryPrivacyCopy.writingStyleLabel(appState.appSettings))
        }

        QuickStatusRow(
          icon: "brain", title: "memory",
          detail: MemoryPrivacyCopy.memoryFlow(path),
          jump: (label: "öffnen", perform: { navigation.facet = .memory })
        ) {
          RedeStatusPill(
            state: appState.isUnifiedMemoryEnabled && appState.isArchiveEnabled ? .ready : .muted,
            label: appState.unifiedMemoryStatusLabel)
        }

        QuickStatusRow(
          icon: "envelope", title: "Apple Mail",
          detail: MemoryPrivacyCopy.mailFlow(path),
          jump: (label: "öffnen", perform: { navigation.facet = .memory })
        ) {
          RedeStatusPill(appState.mailMemorySummaryPill)
        }

        fieldTextRow

        QuickStatusRow(
          icon: "list.bullet.rectangle", title: "protokolle",
          detail: "app-protokoll und lern-protokoll bleiben lokal; rede baut sie in keine anfrage ein.",
          jump: (label: "öffnen", perform: { navigation.facet = .logs })
        ) {
          RedeStatusPill(state: .muted, label: logsLabel)
        }
      }
    }
  }

  private var pathName: String { path == .online ? "online · OpenAI" : "lokal · sicher" }

  private var archivePill: RedeStatusPill {
    guard appState.isArchiveEnabled else { return RedeStatusPill(state: .muted, label: "aus") }
    let count = appState.archiveStore.entries.count
    return RedeStatusPill(
      state: .ready, label: count == 0 ? "an" : (count == 1 ? "1 eintrag" : "\(count) einträge"))
  }

  private var fieldTextRow: some View {
    let summary = fieldText
    return QuickStatusRow(
      icon: "text.cursor", title: "feldtext",
      detail: summary.detail(for: path)
    ) {
      RedeStatusPill(state: summary.pillState, label: summary.label)
    }
  }

  private var logsLabel: String {
    let app = appState.pasteContexts.count
    let learn = appState.improvementObservations.count
    return "\(app) · \(learn)"
  }
}

private extension FieldTextSummary {
  var pillState: RedeStatusPill.State {
    switch self {
    case .off: return .muted
    case .permissionMissing: return .warning
    case .enabled: return .ready
    }
  }
}
