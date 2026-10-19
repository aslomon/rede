import XCTest

@testable import Rede

/// Stale opt-ins stored as `true` must be inert under secure-local: no live session, no routing
/// plan, and a closed gate for every client the composition root hands out. AppState is built with
/// every settings value injected and pre-migrated, so the test neither reads nor writes the real
/// settings file.
@MainActor
final class SecureLocalIntegrationTests: XCTestCase {
  private func makeState(secureLocal: Bool, hasKey: Bool = true, localOptIns: Bool = false) -> AppState {
    var settings = AppSettings()
    settings.secureLocalModeEnabled = secureLocal
    settings.liveTranscriptionEnabled = true
    settings.purposeRoutingEnabled = true
    settings.selectedLocalASR = localOptIns ? .appleSpeech : nil
    settings.localLiveEnabled = localOptIns
    settings.didMigrateToModeConfigs = true
    settings.modesSchemaVersion = 4
    settings.hasAutoSelectedFastLocalModel = true
    settings.hadAccessibilityGrant = true
    return AppState(
      appSettings: settings, transcriptionSettings: TranscriptionSettings(),
      textImprovementSettings: TextImprovementSettings(),
      dampfAblassenSettings: DampfAblassenSettings(), emojiTextSettings: EmojiTextSettings(),
      prewarmEnginesAtLaunch: false, credentialPresence: { _ in hasKey })
  }

  private func automaticMode() -> ModeConfig {
    var mode = ModeConfig.default(for: .textImprover)
    mode.rewrite.purposeRouting = .automatic
    return mode
  }

  func testSecureLocalClosesTheGateAndBlocksLiveAndRoutingDespiteStoredTrue() {
    let state = makeState(secureLocal: true)

    XCTAssertFalse(state.remoteGate.allowsRemote())
    XCTAssertEqual(state.liveAvailability(backend: .remote), .unavailable(.secureLocal))
    XCTAssertNil(state.workflowRemoteContext(backend: .remote).live)
    XCTAssertFalse(state.workflowRemoteContext(backend: .remote).isRemoteAllowed())
    XCTAssertNil(
      state.purposeRoutingPlan(
        for: automaticMode(), targetIsSecureField: false, appName: "Mail",
        selection: nil, automaticContext: nil))
  }

  func testTurningSecureLocalOnClosesTheGateImmediately() {
    let state = makeState(secureLocal: false)
    let check = state.workflowRemoteContext(backend: .remote).isRemoteAllowed
    XCTAssertTrue(check())

    state.appSettings.secureLocalModeEnabled = true

    XCTAssertFalse(check(), "clients created earlier must see the new policy on their next attempt")
  }

  func testOnlineModeWithKeyBuildsAnAutomatikPlanButNeverForSecureFields() {
    let state = makeState(secureLocal: false)

    XCTAssertNotNil(
      state.purposeRoutingPlan(
        for: automaticMode(), targetIsSecureField: false, appName: "Mail",
        selection: nil, automaticContext: nil))
    XCTAssertNil(
      state.purposeRoutingPlan(
        for: automaticMode(), targetIsSecureField: true, appName: "Passwörter",
        selection: nil, automaticContext: nil))
  }

  func testNoKeyMeansNoRoutingPlan() {
    let state = makeState(secureLocal: false, hasKey: false)
    XCTAssertNil(
      state.purposeRoutingPlan(
        for: automaticMode(), targetIsSecureField: false, appName: "Mail",
        selection: nil, automaticContext: nil))
  }

  func testStoredEffortIsResolvedPerModelBeforeItReachesTheProvider() {
    let state = makeState(secureLocal: false)
    var luna = ModeConfig.default(for: .textImprover)
    XCTAssertEqual(state.resolvedReasoningEffort(for: luna), RewriteReasoningEffort.none)

    luna.rewrite.reasoningEffort = .xhigh
    XCTAssertEqual(state.resolvedReasoningEffort(for: luna), .xhigh)

    var legacy = luna
    legacy.rewrite.modelID = "gpt-5.4"
    XCTAssertNil(state.resolvedReasoningEffort(for: legacy), "legacy models never get an effort")
  }

  func testOnlineNeverWiresStoredLocalASROrLocalLiveEvenWhenCallerRequestsLocalBackend() {
    let state = makeState(secureLocal: false, hasKey: false, localOptIns: true)
    for backend in [TranscriptionBackend.remote, .local] {
      var context = WorkflowRemoteContext()
      state.configureLocalASR(&context, backend: backend)

      XCTAssertNil(context.selectedLocalASR, "global Online must reject local wiring for \(backend)")
      XCTAssertNil(context.live, "global Online must not construct local live for \(backend)")
    }
    XCTAssertEqual(state.appSettings.selectedLocalASR, .appleSpeech)
    XCTAssertTrue(state.appSettings.localLiveEnabled, "stored local opt-ins must survive Online")
  }

  func testLocalWiresStoredASRSelectionAndKeepsEveryRemoteContentGateClosed() {
    let state = makeState(secureLocal: true, localOptIns: true)
    let context = state.workflowRemoteContext(backend: .local)

    XCTAssertEqual(context.selectedLocalASR, .appleSpeech)
    XCTAssertFalse(context.isRemoteAllowed())
    XCTAssertNil(state.purposeRoutingPlan(for: automaticMode(), targetIsSecureField: false,
      appName: "Synthetic Editor", selection: nil, automaticContext: nil))
    XCTAssertTrue(state.appSettings.liveTranscriptionEnabled, "stored OpenAI live opt-in must survive Local")
  }

  func testEveryRewriteFactoryFollowsGlobalProviderDespiteConflictingStoredModeBackend() {
    for secureLocal in [false, true] {
      let state = makeState(secureLocal: secureLocal, hasKey: false, localOptIns: true)
      for slot in [WorkflowType.textImprover, .dampfAblassen, .emojiText] {
        var mode = ModeConfig.default(for: slot)
        mode.rewrite.rewriteBackend = secureLocal ? .openai : .local
        let provider = state.rewriteProvider(for: mode)

        XCTAssertEqual(state.rewriteTranscriptionBackend, secureLocal ? .local : .remote, slot.rawValue)
        XCTAssertEqual(state.resolvedRewriteBackend(for: mode), secureLocal ? .local : .openai, slot.rawValue)
        XCTAssertEqual(provider is LlamaCppRewriteProvider, secureLocal, slot.rawValue)
        XCTAssertEqual(provider is OpenAIRewriteProvider, !secureLocal, slot.rawValue)
      }
    }
  }

  func testEverySlotIncludingLegacyDictationUsesTheGlobalTranscriptionRoute() {
    for secureLocal in [false, true] {
      let state = makeState(secureLocal: secureLocal, localOptIns: true)
      for slot in WorkflowType.allCases {
        let config = ModeConfig.default(for: slot)
        XCTAssertEqual(state.resolvedTranscriptionBackend(for: config),
          secureLocal ? .local : .remote, slot.rawValue)
      }
    }
  }
}
