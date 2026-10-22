import SwiftUI

/// Facet `verlauf`: the opt-in store of finished dictations (text only, 90 days) with its switch,
/// the dependency line, the clear action and the day-grouped entries. The statistics sit collapsed
/// on top. Moved here from the old archive window and the popover archive card.
struct MemoryHistoryFacet: View {
  @Bindable var appState: AppState

  private var path: ProcessingPath { ProcessingPath(settings: appState.appSettings) }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      archiveCard
      CollapsibleGroup("statistik") { DictationStatsSection(appState: appState) }
      entryList
    }
  }

  // MARK: - Switch card

  private var archivePill: RedeStatusPill {
    guard appState.isArchiveEnabled else { return RedeStatusPill(state: .muted, label: "aus") }
    let count = appState.archiveStore.entries.count
    if count == 0 { return RedeStatusPill(state: .ready, label: "an") }
    return RedeStatusPill(state: .ready, label: count == 1 ? "1 eintrag" : "\(count) einträge")
  }

  private var archiveCard: some View {
    SettingsSection(
      "verlauf", icon: "clock.arrow.circlepath", trailing: { archivePill }
    ) {
      // Status → action: the switch first, then what turning it off pauses — permanently visible,
      // so the effect is known before the switch is touched.
      Toggle("diktate im verlauf speichern", isOn: $appState.isArchiveEnabled)
        .toggleStyle(.switch)
        .controlSize(.small)

      Text(MemoryPrivacyCopy.archiveOffEffect)
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

      InfoDisclosure("wohin geht das?") {
        VStack(alignment: .leading, spacing: 5) {
          Text(
            "aus für maximale privatsphäre. wenn an, liegen roh- und endtext der letzten 90 tage "
              + "auf diesem Mac — nur text, kein audio."
          )
          Text(MemoryPrivacyCopy.archiveFlow(path))
        }
      }

      HStack {
        Spacer()
        // Disabled (not hidden) when there is nothing to clear, so the card never jumps. An old
        // store stays clearable even while the switch is off.
        DestructiveClearButton("verlauf löschen", message: MemoryPrivacyCopy.clearArchiveMessage) {
          appState.clearArchive()
        }
        .disabled(appState.archiveStore.entries.isEmpty)
      }
    }
  }

  // MARK: - Entries

  @ViewBuilder
  private var entryList: some View {
    let grouped = appState.archiveStore.entriesByDay()
    if grouped.isEmpty {
      EmptyStateCard(
        icon: "clock.arrow.circlepath",
        title: appState.isArchiveEnabled ? "noch keine einträge" : "verlauf ist aus",
        caption: appState.isArchiveEnabled
          ? "neue diktate erscheinen hier nach tag."
          : "es wird nichts gespeichert. schalte den verlauf oben ein, damit diktate hier landen.",
        accent: .secondary
      )
    } else {
      VStack(alignment: .leading, spacing: 12) {
        ForEach(grouped, id: \.day) { group in
          VStack(alignment: .leading, spacing: 6) {
            Text(dayHeader(for: group.day))
              .font(.system(size: 10.5, weight: .semibold))
              .foregroundStyle(.secondary)
              .accessibilityAddTraits(.isHeader)

            VStack(spacing: 6) {
              ForEach(group.entries) { entry in
                ArchiveEntryRow(
                  entry: entry,
                  appState: appState,
                  showActions: true,
                  onDelete: { appState.archiveStore.delete(entry.id) }
                )
              }
            }
          }
        }
      }
    }
  }

  private func dayHeader(for day: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(day) { return "heute" }
    if calendar.isDateInYesterday(day) { return "gestern" }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "de_DE")
    formatter.dateFormat = "EEEE, d. MMMM"
    return formatter.string(from: day)
  }
}
