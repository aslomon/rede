import XCTest

@testable import Rede

final class MemoryOverviewStatusTests: XCTestCase {
  func testMailSummaryRequiresEnabledConnectorAndGrantedAccess() {
    let states: [(MailAutomationState, MailMemorySettingsModel.Tone, String)] = [
      (.notEnabled, .warning, "nicht geprüft"),
      (.unknown, .warning, "nicht geprüft"),
      (.granted, .ready, "verbunden"),
      (.denied, .warning, "zugriff fehlt"),
      (.mailNotRunning, .muted, "Mail läuft nicht"),
      (.unresponsive, .warning, "Mail antwortet nicht"),
    ]

    for (automation, tone, label) in states {
      for history in [false, true] {
        let summary = MailMemorySettingsModel(
          connectorEnabled: true, automation: automation, threadMemoryEnabled: history, store: nil)
        let expected = history ? "\(label) · verlauf an" : label
        XCTAssertEqual(summary.summaryPill, .init(tone: tone, label: expected))
        var disconnected = summary
        disconnected.connectorEnabled = false
        XCTAssertEqual(disconnected.summaryPill, history
          ? .init(tone: .warning, label: "Mail aus · verlauf an")
          : .init(tone: .muted, label: "aus"))
      }
    }
  }

  func testFieldContextCountsOnlyEnabledRewritesAndRequiresEffectivePermission() {
    var rewrite = ModeConfig.default(for: .textImprover)
    rewrite.rewrite.useAutomaticFieldContext = true
    var disabled = rewrite
    disabled.isEnabled = false
    var plain = ModeConfig.default(for: .transcription)
    plain.rewrite.useAutomaticFieldContext = true
    var noField = rewrite
    noField.rewrite.useAutomaticFieldContext = false

    let inactive = FieldTextSummary(
      modes: [disabled, plain, noField], accessibilityGranted: false)
    XCTAssertEqual(inactive.label, "aus")
    XCTAssertFalse(inactive.detail(for: .online).contains("bedienungshilfen"))

    let denied = FieldTextSummary(
      modes: [rewrite, disabled, plain, noField], accessibilityGranted: false)
    XCTAssertEqual(denied.label, "freigabe fehlt")
    XCTAssertTrue(denied.detail(for: .online).contains("bedienungshilfen"))
    XCTAssertFalse(denied.detail(for: .online).contains("OpenAI"))

    let single = FieldTextSummary(
      modes: [rewrite, disabled, plain, noField], accessibilityGranted: true)
    XCTAssertEqual(single.label, "1 modus")
    XCTAssertTrue(single.detail(for: .online).contains("OpenAI"))
    XCTAssertFalse(single.detail(for: .local).contains("bedienungshilfen"))

    var duplicate = rewrite
    duplicate.modeID = "another-rewrite"
    let multiple = FieldTextSummary(modes: [rewrite, duplicate], accessibilityGranted: true)
    XCTAssertEqual(multiple.label, "2 modi")
  }
}
