import SwiftUI

/// The quick strip under the popover header: the `verarbeitung` selector (same binding and lock as
/// the models hub) and two launchers — `modelle` and `gedächtnis` — each with a status pill. The
/// launchers open the hub windows; nothing else changes here. The selector only edits
/// `secureLocalModeEnabled`, like everywhere else.
struct MainPageQuickStrip: View {
  @Bindable var appState: AppState

  private var path: ProcessingPath { ProcessingPath(settings: appState.appSettings) }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ProcessingPathPicker(appState: appState)

      if ProcessingPath.selectorIsLocked(during: appState.currentPhase) {
        Text(ProcessingPath.selectorLockedHint)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
      }

      HStack(spacing: 8) {
        launcher(
          title: HubWindow.modelsTitle, icon: "shippingbox", pill: modelsPill,
          notification: .openLocalModelsWindow)
        launcher(
          title: "gedächtnis", icon: "brain", pill: memoryPill,
          notification: .openArchiveWindow,
          accessibilityName: HubWindow.memoryTitle)
      }
    }
    .padding(.horizontal, 16)
    .padding(.top, 10)
    .padding(.bottom, 4)
  }

  // MARK: - Pills

  /// Ready only when no enabled mode is missing a model or key — the same source as the readiness
  /// banner and the footer, so a ready signal never sits next to a not-ready one.
  private var modelsPill: RedeStatusPill {
    guard appState.mainPageReadinessIssues.isEmpty else {
      return RedeStatusPill(state: .warning, label: "unvollständig")
    }
    return path == .online
      ? RedeStatusPill(state: .online, label: "online bereit")
      : RedeStatusPill(state: .local, label: "lokal bereit")
  }

  private var memoryPill: RedeStatusPill {
    appState.isUnifiedMemoryEnabled
      ? RedeStatusPill(state: .ready, label: "an")
      : RedeStatusPill(state: .muted, label: "aus")
  }

  // MARK: - Launcher

  private func launcher(
    title: String, icon: String, pill: RedeStatusPill, notification: Notification.Name,
    accessibilityName: String? = nil
  ) -> some View {
    Button {
      NotificationCenter.default.post(name: notification, object: nil)
    } label: {
      HStack(spacing: 6) {
        Image(systemName: icon)
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        Text(title)
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(.primary)
          .lineLimit(1)
        Spacer(minLength: 4)
        pill
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
      .tokenCard(cornerRadius: 8)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(accessibilityName ?? title) öffnen")
  }
}
