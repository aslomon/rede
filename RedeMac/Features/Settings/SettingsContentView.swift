import AppKit
import SwiftUI

/// Scroll anchors a deep link can jump to inside a settings tab (`AppState.openSettings(tab:anchor:)`).
enum SettingsAnchor: Hashable {
  case accessibility
}

struct SettingsContentView: View {
  @Bindable var appState: AppState

  var body: some View {
    VStack(spacing: 0) {
      // Five destination tabs as icon+label pills (RedeTabBar — DESIGN.md tab pattern), ⌘1–⌘5.
      RedeTabBar(
        selection: $appState.settingsTabSelection,
        items: [
          RedeTabItem(tag: 0, label: "modi", icon: "rectangle.stack"),
          RedeTabItem(tag: 1, label: "modelle", icon: "shippingbox"),
          RedeTabItem(tag: 2, label: "wörter", icon: "character.book.closed"),
          RedeTabItem(tag: 3, label: "gedächtnis", icon: "brain"),
          RedeTabItem(tag: 4, label: "app", icon: "gearshape"),
        ]
      )
      .accessibilityLabel("einstellungen")
      .padding(.horizontal, 14)
      .padding(.top, 8)
      .padding(.bottom, 8)

      ScrollViewReader { proxy in
        // One ScrollView per tab, identified by the tab: a switch never inherits another tab's
        // scroll offset (DESIGN.md D2 renewal). Deep links jump with `scrollTo` afterwards.
        ScrollView {
          VStack(spacing: 0) {
            switch appState.settingsTabSelection {
            case 0:
              // Setup nudge is only shown on the Modi tab (DESIGN.md: setupNudgeBanner tab 0 only)
              if !appState.isConfigured {
                setupNudgeBanner
                  .padding(.horizontal, 16)
                  .padding(.top, 12)
              }
              PromptsSettingsView(appState: appState, selectTab: selectTab)
            case 1:
              ModelsQuickView(appState: appState)
            case 2:
              VocabularySettingsView(appState: appState)
            case 3:
              MemoryQuickView(appState: appState)
            default:
              AppSettingsView(appState: appState)
            }
          }
        }
        .id(appState.settingsTabSelection)
        .task(id: appState.settingsScrollTarget) {
          guard let target = appState.settingsScrollTarget else { return }
          // The destination tab was just built; let it lay out before scrolling.
          try? await Task.sleep(for: .milliseconds(80))
          withRedeAnimation { proxy.scrollTo(target, anchor: .top) }
          appState.settingsScrollTarget = nil
        }
      }
    }
    .onAppear {
      appState.refreshAccessibilityPermission()
      if !(0...4).contains(appState.settingsTabSelection) {
        appState.settingsTabSelection = defaultTabSelection
      }
    }
  }

  /// Programmatic tab switch handed to child tabs so their empty-state CTAs can jump the user to
  /// the tab that unblocks a feature (e.g. "zu modelle" from the modi tab).
  private func selectTab(_ index: Int) {
    appState.settingsTabSelection = index
  }

  /// Always land on Modi (tab 0), the primary tab — the others are one tap away in the
  /// always-visible tab bar.
  private var defaultTabSelection: Int { 0 }

  /// Empty-state nudge: while rede is unconfigured, point the user at the guided wizard.
  private var setupNudgeBanner: some View {
    HStack {
      Label("erstes diktat", systemImage: "waveform")
        .font(.system(size: 13, weight: .medium))
      Spacer()
      Button("einrichten") {
        NotificationCenter.default.post(name: .openOnboardingWindow, object: nil)
      }
      .buttonStyle(PopoverActionButtonStyle(.primary))
      .accessibilityLabel("diktat einrichten")
    }
  }
}

// MARK: - Section Label (quiet style)

/// The app-wide section heading: optional concept icon + lowercase label in the rede voice (the
/// same lowercase as every other line of copy, like the iPhone app — no shouting caps). The icon
/// comes from the rede icon language (one SF Symbol per concept, DESIGN.md) and stays quiet — same
/// secondary colour as the label, never louder than the text.
struct SectionLabel: View {
  let text: String
  var icon: String? = nil

  var body: some View {
    HStack(spacing: 6) {
      if let icon {
        Image(systemName: icon)
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(.secondary)
          .frame(width: 14)
          .accessibilityHidden(true)
      }
      Text(text)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }
}
// MARK: - Flow Layout (for term tags)

struct FlowLayout: Layout {
  var spacing: CGFloat = 6

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let result = arrangeSubviews(proposal: proposal, subviews: subviews)
    return result.size
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let result = arrangeSubviews(proposal: proposal, subviews: subviews)
    for (index, position) in result.positions.enumerated() {
      subviews[index].place(
        at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
        proposal: .unspecified)
    }
  }

  private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (
    positions: [CGPoint], size: CGSize
  ) {
    let maxWidth = proposal.width ?? .infinity
    var positions: [CGPoint] = []
    var columnOrigin: CGFloat = 0
    var rowOrigin: CGFloat = 0
    var rowHeight: CGFloat = 0
    var maxX: CGFloat = 0

    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if columnOrigin + size.width > maxWidth && columnOrigin > 0 {
        columnOrigin = 0
        rowOrigin += rowHeight + spacing
        rowHeight = 0
      }
      positions.append(CGPoint(x: columnOrigin, y: rowOrigin))
      rowHeight = max(rowHeight, size.height)
      columnOrigin += size.width + spacing
      maxX = max(maxX, columnOrigin)
    }

    return (positions, CGSize(width: maxX, height: rowOrigin + rowHeight))
  }
}
