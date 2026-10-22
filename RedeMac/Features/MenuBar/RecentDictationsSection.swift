import SwiftUI

// MARK: - Recent dictations on the popover main page
//
// A calm, quieter-than-the-workflow-rows section under the workflow list. Renders NOTHING when
// there is no data, so the popover stays pixel-identical for fresh users. Rows sit on the flat
// `.tokenCard` surface (content language, not floating glass — see DESIGN.md Flächen-Hierarchie).
// Source of truth is `appState.recentDictations` (archive when enabled, RAM session buffer when
// not); this view never records, persists, or copies anything except via `ArchiveClipboard`.

struct RecentDictationsSection: View {
  let appState: AppState

  var body: some View {
    let recents = appState.recentDictations
    if recents.isEmpty {
      EmptyView()
    } else {
      content(recents)
    }
  }

  @ViewBuilder
  private func content(_ recents: [RecentDictation]) -> some View {
    VStack(spacing: 0) {
      header
        .padding(.horizontal, MenuBarTokens.pageGutter)
        .padding(.top, 10)
        .padding(.bottom, 6)

      // One flat card with hairline separators instead of one box per entry: the list reads as a
      // single quiet object, clearly secondary to the mode rows above it.
      VStack(spacing: 0) {
        ForEach(Array(recents.enumerated()), id: \.element.id) { index, entry in
          if index > 0 {
            Divider()
              .padding(.leading, 26)
          }
          RecentDictationRow(entry: entry, modeName: spokenModeName(for: entry))
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
      .tokenCard(cornerRadius: 10)
      .padding(.horizontal, 16)

      if !appState.isArchiveEnabled {
        archiveOffCaption
          .padding(.horizontal, MenuBarTokens.pageGutter)
          .padding(.top, 6)
      }
    }
    .padding(.bottom, 4)
  }

  // MARK: Header

  private var header: some View {
    HStack {
      SectionLabel(text: "letzte diktate", icon: "clock.arrow.circlepath")

      Spacer()

      if appState.isArchiveEnabled {
        if appState.archiveStore.entries.count > RecentDictationsBuffer.cap {
          Button("alle anzeigen") {
            NotificationCenter.default.post(name: .openArchiveWindow, object: MemoryHubFacet.history)
          }
          // Deliberately text-only (like the footer "beenden") — a section header cue, not a CTA.
          .buttonStyle(FooterTextButtonStyle())
          .help("verlauf öffnen")
          .accessibilityLabel("alle diktate im verlauf anzeigen")
        }
      } else {
        RedeStatusPill(state: .muted, label: "nur diese sitzung")
      }
    }
  }

  // MARK: Archive-off honesty caption

  private var archiveOffCaption: some View {
    HStack(spacing: 6) {
      Text("beim beenden weg.")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)

      Button("verlauf einschalten") {
        NotificationCenter.default.post(name: .openArchiveWindow, object: MemoryHubFacet.history)
      }
      .buttonStyle(PopoverActionButtonStyle(.quiet))

      Spacer(minLength: 0)
    }
  }

  private func spokenModeName(for entry: RecentDictation) -> String {
    let stored = entry.modeName?.trimmingCharacters(in: .whitespacesAndNewlines)
    if let stored, !stored.isEmpty { return stored }
    return appState.displayName(for: entry.mode)
  }
}

// MARK: - Single recent-dictation row

/// One recent dictation inside the section's shared card. The WHOLE row is a single `.plain` copy
/// Button. Hover tints the row and lifts the glyph to `.primary`; a copy shows the shared
/// `QuickCopyGlyph` checkmark and a green "kopiert" for 1.5 s, then re-arms on re-tap.
private struct RecentDictationRow: View {
  let entry: RecentDictation
  let modeName: String

  @Environment(\.colorScheme) private var colorScheme
  @State private var copied = false
  @State private var isHovered = false
  @State private var resetTask: Task<Void, Never>?

  var body: some View {
    Button {
      ArchiveClipboard.copyConcealed(entry.finalText)
      confirmCopy()
    } label: {
      HStack(spacing: 8) {
        Circle()
          .fill(entry.mode.accentColorValue)
          .frame(width: 6, height: 6)

        Text(entry.finalText)
          .font(.system(size: 11))
          .foregroundStyle(.primary)
          .lineLimit(1)
          .truncationMode(.tail)
          .frame(maxWidth: .infinity, alignment: .leading)

        Text(copied ? "kopiert" : RelativeTime.short(entry.date))
          .font(.system(size: 10))
          .foregroundStyle(
            copied ? AnyShapeStyle(Color.green) : AnyShapeStyle(HierarchicalShapeStyle.tertiary)
          )
          .fixedSize()

        QuickCopyGlyph(copied: copied)
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(
            isHovered
              ? AnyShapeStyle(HierarchicalShapeStyle.primary)
              : AnyShapeStyle(HierarchicalShapeStyle.tertiary))
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(hoverTint)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      withRedeAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
    }
    .help(entry.finalText)
    .accessibilityLabel("diktat, \(modeName), \(RelativeTime.short(entry.date))")
    .accessibilityHint("kopiert den text in die zwischenablage")
  }

  /// Subtle one-step brighten on top of the card surface while hovered; the section clips it to the
  /// card's rounded corners.
  private var hoverTint: some View {
    Rectangle()
      .fill(Color.primary.opacity(isHovered ? (colorScheme == .dark ? 0.06 : 0.04) : 0))
  }

  private func confirmCopy() {
    copied = true
    // Announce for VoiceOver — the visual swap alone is not audible (mirrors ArchiveQuickCopyButton).
    AccessibilityNotification.Announcement("kopiert").post()

    resetTask?.cancel()
    resetTask = Task { @MainActor in
      try? await Task.sleep(nanoseconds: 1_500_000_000)
      guard !Task.isCancelled else { return }
      copied = false
    }
  }
}
