import SwiftUI

struct WelcomeStepView: View {
  @Bindable var appState: AppState
  @Binding var customize: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      shortcut
      VStack(alignment: .leading, spacing: 8) {
        Text("dein name (optional)").font(.system(size: 13, weight: .semibold))
        TextField("vor- und nachname", text: $appState.appSettings.userDisplayName)
          .textFieldStyle(.roundedBorder)
          .controlSize(.large)
          .accessibilityLabel("dein name, optional")
        Text(
          "hilft rede, deinen namen richtig zu schreiben. er bleibt lokal gespeichert. "
            + "im online-modus wird er mit der anfrage an OpenAI gesendet."
        )
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Divider()
      Toggle(isOn: $customize) {
        VStack(alignment: .leading, spacing: 4) {
          Text("modi, tastenkürzel und extras anpassen").font(.system(size: 13, weight: .medium))
          Text("nach dem probediktat oder später in den einstellungen.")
            .font(.system(size: 12)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      .toggleStyle(.switch)
      .controlSize(.small)
    }
  }

  @ViewBuilder private var shortcut: some View {
    if let mode = appState.mainMenuModeConfigs.first(where: { $0.slot == .transcription && $0.isEnabled }),
       appState.hotkeyConfig(for: mode.id).isConfigured {
      OnboardingCard {
        HStack(spacing: 16) {
          HotkeyBadge(label: appState.hotkeyLabel(for: mode.id), enabled: true)
          Text(appState.appSettings.hotkeyMode == .hold
               ? "zum diktieren gedrückt halten. zum einfügen loslassen."
               : "zum starten drücken. zum einfügen erneut drücken.")
            .font(.system(size: 13, weight: .medium))
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }
}
