import Foundation

extension AppState {
  var mailMemoryStore: MailMemoryStore { mailContextServices.store }
  var mailConnector: MailConnector { mailContextServices.connector }

  var mailMemorySummaryPill: MailMemorySettingsModel.Pill {
    MailMemorySettingsModel(
      connectorEnabled: appSettings.appleMailConnectorEnabled,
      automation: mailAutomationState,
      threadMemoryEnabled: appSettings.mailThreadMemoryEnabled,
      store: nil
    ).summaryPill
  }

  func setAppleMailConnectorEnabled(_ enabled: Bool) async {
    appSettings.appleMailConnectorEnabled = enabled
    guard enabled else { mailAutomationState = .notEnabled; return }
    let result = await mailConnector.requestAutomationPermission()
    guard appSettings.appleMailConnectorEnabled, !Task.isCancelled else { return }
    mailAutomationState = result
  }

  func checkMailAutomation() async {
    guard appSettings.appleMailConnectorEnabled else { mailAutomationState = .notEnabled; return }
    let result = await mailConnector.checkAutomation()
    guard appSettings.appleMailConnectorEnabled, !Task.isCancelled else { return }
    mailAutomationState = result
  }

  func synchronizeMailFlags() {
    mailContextServices.flags.update(connector: appSettings.appleMailConnectorEnabled,
      memory: appSettings.mailThreadMemoryEnabled, references: appSettings.mailReferenceFetchEnabled)
    if !appSettings.appleMailConnectorEnabled {
      mailAutomationState = .notEnabled
    } else if mailAutomationState == .notEnabled {
      mailAutomationState = .unknown
    }
  }
}
