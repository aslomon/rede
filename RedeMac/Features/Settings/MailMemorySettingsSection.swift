import AppKit
import SwiftUI

/// Vokabular tab → "apple mail" · "mail-verlauf" · "zuletzt gelesen". Additive: it sits under the
/// Memory card and shares nothing with it. Its two switches are independent of each other and of
/// the archive/Memory master; turning either on never turns another privacy switch on.
///
/// Logic lives in `MailMemorySettingsModel` (what the rows say), `MailConnectorSettingsController`
/// (the two Apple Mail gestures) and `MailMemoryManagementModel` (store access). This view
/// renders them and holds the structure.
struct MailMemorySettingsSection: View {
  @Bindable var appState: AppState
  @State private var connector: MailConnectorSettingsController
  @State private var management: MailMemoryManagementModel

  init(appState: AppState) {
    self.appState = appState
    _connector = State(
      initialValue: MailConnectorSettingsController(
        setEnabled: { await appState.setAppleMailConnectorEnabled($0) },
        checkAccess: { await appState.checkMailAutomation() }))
    _management = State(initialValue: MailMemoryManagementModel(store: appState.mailMemoryStore))
  }

  private var historyEnabled: Bool { appState.appSettings.mailThreadMemoryEnabled }

  private var model: MailMemorySettingsModel {
    MailMemorySettingsModel(
      connectorEnabled: connector.displayedEnabled(
        stored: appState.appSettings.appleMailConnectorEnabled),
      automation: appState.mailAutomationState,
      isConnectorPending: connector.isPending,
      isChecking: connector.isChecking,
      threadMemoryEnabled: historyEnabled,
      store: management.displayedState)
  }

  var body: some View {
    let model = model
    VStack(alignment: .leading, spacing: 20) {
      appleMailSection(model)
      historySection(model)
      MailMemoryCoverageSection(
        context: appState.lastContextCoverage, mail: appState.lastMailCoverage)
    }
    // Background state only while the history switch is on; off, the store is never asked.
    .task(id: historyEnabled) {
      await management.syncOrdinary(enabled: historyEnabled)
    }
  }

  // MARK: - Apple Mail

  private func appleMailSection(_ model: MailMemorySettingsModel) -> some View {
    SettingsSection(
      "Apple Mail", icon: "envelope",
      trailing: { pill(model.connectorPill) },
      content: {
        Toggle("Apple Mail verbinden", isOn: connectorBinding)
          .toggleStyle(.switch)
          .controlSize(.small)
          .disabled(!model.canToggleConnector)

        Text(model.connectorDetail)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)

        HStack(spacing: 8) {
          Button {
            Task { await connector.check() }
          } label: {
            Label("zugriff prüfen", systemImage: "arrow.clockwise")
          }
          .buttonStyle(PopoverActionButtonStyle(.secondary))
          .disabled(!model.canCheck)

          if model.offersSystemSettings {
            Button {
              Self.openAutomationSettings()
            } label: {
              Label("systemeinstellungen", systemImage: "arrow.up.forward.app")
            }
            .buttonStyle(PopoverActionButtonStyle(.secondary))
          }

          if connector.isPending || connector.isChecking {
            ProgressView().controlSize(.small)
          }
        }

        InfoDisclosure("was liest rede in Apple Mail?") {
          paragraphs(MailMemoryCopy.connectorDisclosure)
        }
      })
  }

  /// The ONLY place the connector switch is forwarded: the setter's task. Hydration (`.task`,
  /// `onAppear`, `onChange`) never calls it, so opening this tab can never raise the prompt.
  private var connectorBinding: Binding<Bool> {
    Binding(
      get: {
        connector.displayedEnabled(stored: appState.appSettings.appleMailConnectorEnabled)
      },
      set: { value in
        Task { @MainActor in await connector.userSet(value) }
      })
  }

  private static func openAutomationSettings() {
    guard
      let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    else { return }
    NSWorkspace.shared.open(url)
  }

  // MARK: - Mail history

  private func historySection(_ model: MailMemorySettingsModel) -> some View {
    SettingsSection(
      "mail-verlauf", icon: "tray.full", caption: MailMemoryCopy.retentionCaption,
      trailing: { pill(model.capturePill) },
      content: {
        Toggle(
          "geöffnete threads dauerhaft speichern",
          isOn: $appState.appSettings.mailThreadMemoryEnabled
        )
        .toggleStyle(.switch)
        .controlSize(.small)

        Text(model.captureDetail)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)

        InfoDisclosure("was wird gespeichert, was gesendet?") {
          paragraphs(MailMemoryCopy.historyDisclosure)
        }

        manageButton

        if management.isExpanded {
          MailMemoryManageView(model: management)
        }
      })
  }

  /// An explicit gesture: the expansion is the only way the store is opened for management.
  private var manageButton: some View {
    Button {
      if management.isExpanded {
        management.collapse()
      } else {
        Task { await management.expand() }
      }
    } label: {
      Label(
        management.isExpanded ? "verwaltung schließen" : "gespeicherte mails verwalten",
        systemImage: "list.bullet")
    }
    .buttonStyle(PopoverActionButtonStyle(.secondary))
  }

  // MARK: - Pieces

  private func pill(_ pill: MailMemorySettingsModel.Pill) -> some View {
    RedeStatusPill(pill)
  }

  private func paragraphs(_ lines: [String]) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      ForEach(lines, id: \.self) { Text($0) }
    }
  }
}

extension RedeStatusPill {
  init(_ status: MailMemorySettingsModel.Pill) {
    self.init(state: status.tone.pillState, label: status.label)
  }
}

extension MailMemorySettingsModel.Tone {
  fileprivate var pillState: RedeStatusPill.State {
    switch self {
    case .ready: return .ready
    case .warning: return .warning
    case .muted: return .muted
    case .working: return .download
    }
  }
}
