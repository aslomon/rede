import SwiftUI

/// Popover tab "gedächtnis": status pills for verlauf, memory and Apple Mail, and the two buttons
/// that open the `gedächtnis & privatsphäre` hub. Every switch, list and clear action lives in the
/// hub window — this tab only says what is on. It reads no private content: counts and states only.
struct MemoryQuickView: View {
  @Bindable var appState: AppState

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      SettingsSection(
        HubWindow.memoryTitle, icon: "brain",
        caption: "was rede speichert und protokolliert — alles lokal auf diesem Mac."
      ) {
        VStack(spacing: 6) {
          QuickStatusRow(icon: "clock.arrow.circlepath", title: "verlauf") { archivePill }
          QuickStatusRow(icon: "brain", title: "memory") {
            RedeStatusPill(
              state: appState.isUnifiedMemoryEnabled && appState.isArchiveEnabled ? .ready : .muted,
              label: appState.unifiedMemoryStatusLabel)
          }
          QuickStatusRow(icon: "envelope", title: "Apple Mail") { mailPill }
        }

        if appState.improvementSuggestions.count > 0 {
          Button {
            open(.logs)
          } label: {
            Label(
              appState.improvementSuggestions.count == 1
                ? "1 lern-vorschlag ansehen" : "\(appState.improvementSuggestions.count) lern-vorschläge ansehen",
              systemImage: "wand.and.stars")
          }
          .buttonStyle(PopoverActionButtonStyle(.secondary))
        }

        HStack(spacing: 8) {
          Button {
            open(nil)
          } label: {
            Label("\(HubWindow.memoryTitle) öffnen", systemImage: "macwindow")
          }
          .buttonStyle(PopoverActionButtonStyle(.secondary))
          .accessibilityLabel("\(HubWindow.memoryTitle) öffnen")

          Button {
            open(.history)
          } label: {
            Label("verlauf öffnen", systemImage: "clock.arrow.circlepath")
          }
          .buttonStyle(PopoverActionButtonStyle(.secondary))
        }
      }
    }
    .padding(16)
  }

  private func open(_ facet: MemoryHubFacet?) {
    NotificationCenter.default.post(name: .openArchiveWindow, object: facet)
  }

  private var archivePill: RedeStatusPill {
    guard appState.isArchiveEnabled else { return RedeStatusPill(state: .muted, label: "aus") }
    let count = appState.archiveStore.entries.count
    if count == 0 { return RedeStatusPill(state: .ready, label: "an") }
    return RedeStatusPill(state: .ready, label: count == 1 ? "1 eintrag" : "\(count) einträge")
  }

  private var mailPill: RedeStatusPill {
    let connector = appState.appSettings.appleMailConnectorEnabled
    let history = appState.appSettings.mailThreadMemoryEnabled
    guard connector || history else { return RedeStatusPill(state: .muted, label: "aus") }
    return RedeStatusPill(state: .ready, label: history ? "verbunden · verlauf an" : "verbunden")
  }
}
