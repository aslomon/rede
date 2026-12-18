import SwiftUI

struct LocalPurposeRoutingSection: View {
  @Bindable var appState: AppState

  var body: some View {
    let routing = PurposeRoutingSettingsModel(settings: appState.appSettings, hasAPIKey: false)
    SettingsSection(
      "automatik · lokal", icon: "wand.and.stars.inverse",
      trailing: { ModelsStatusPills.localAutomatik(enabled: routing.isEnabled) },
      content: {
        PurposeRoutingToggle(
          title: "zweck nach dem diktat lokal erkennen",
          isEnabled: Binding(
            get: { routing.isEnabled }, set: { appState.appSettings = routing.settingEnabled($0) }))

        if routing.isEnabled {
          Text(availabilityCopy)
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }

        InfoDisclosure("wie entscheidet rede?") {
          Text(
            "rede erkennt E-Mails, KI-Prompts, Social-Media-Beiträge und Übersetzungswünsche ins Englische. "
              + "dabei kann die art der ziel-app helfen. diktat und erkennung bleiben auf diesem Mac. "
              + "bei unklarem zweck schreibt dein eingestelltes sprachmodell wie gewohnt um."
          )
        }
      })
  }

  private var availabilityCopy: String {
    let engine = LocalPurposeRouter.isAppleIntelligenceAvailable
      ? "Apple Intelligence ist bereit."
      : "rede erkennt auf diesem Mac eindeutige formulierungen mit lokalen regeln."
    return engine + " schalte die automatik für deine gewünschten modi ein."
  }
}
