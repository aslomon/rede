import XCTest

@testable import Rede

@MainActor
final class GlobalProcessingBackendTests: XCTestCase {
  func testReadyAppleSpeechEnablesBothDictationSlotsWithoutWhisper() async {
    let manager = LocalASRManager(service: RoutingASRDouble(state: .ready))
    await manager.refresh(language: "de")
    let state = makeState(local: true, manager: manager)

    XCTAssertTrue(state.localTranscriptionReady)
    for slot in [WorkflowType.transcription, .localTranscription] {
      XCTAssertTrue(state.isWorkflowAvailable(slot))
      XCTAssertEqual(state.workflowSubtitle(for: slot), "lokal: Apple Speech.")
    }
    XCTAssertFalse(state.mainPageReadinessIssues.contains { $0.id == "local-whisper" || $0.id == "local-asr" })
  }

  func testProviderRoundTripPreservesEveryStoredSettingAndLegacyDefaultNameIsDisplayOnly() throws {
    let state = makeState(local: false)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let original = try encoder.encode(state.appSettings)
    var legacy = state.modeConfig(for: .localTranscription)
    legacy.userName = "Diktat (lokal)"
    XCTAssertEqual(state.displayName(for: legacy), "Diktat")
    XCTAssertEqual(legacy.userName, "Diktat (lokal)")
    legacy.userName = "My dictation shortcut"
    XCTAssertEqual(state.displayName(for: legacy), legacy.userName)

    state.appSettings.secureLocalModeEnabled = true
    state.appSettings.secureLocalModeEnabled = false

    XCTAssertEqual(try encoder.encode(state.appSettings), original)
    XCTAssertEqual(state.workflowSubtitle(for: .localTranscription), state.workflowSubtitle(for: .transcription))
  }

  func testOnlineLaunchAndAdoptionDoNotInspectOrChangeStoredLocalChoices() async {
    let service = RoutingASRDouble(state: .notVerified)
    let state = makeState(local: false, manager: LocalASRManager(service: service), prewarm: true)
    let localSelection = state.appSettings.selectedLocalLLM
    state.adoptInstalledLocalModelsIfNeeded()
    for _ in 0..<5 { await Task.yield() }

    XCTAssertEqual(state.appSettings.selectedLocalLLM, localSelection)
    XCTAssertEqual(localSelection.modelID, "stored-local-choice")
    XCTAssertFalse(state.localModelPreparing)
    XCTAssertFalse(state.localRewritePreparing)
    let counts = await service.counts
    XCTAssertEqual(counts.readiness, 0)
    XCTAssertEqual(counts.verify, 0)
    XCTAssertEqual(counts.download, 0)
  }

  func testEnteringLocalRefreshesSelectedEngineAndVerifiesOfflineWithoutChangingSelection() async {
    let service = RoutingASRDouble(state: .notVerified)
    let state = makeState(local: false, manager: LocalASRManager(service: service), prewarm: true)
    state.appSettings.secureLocalModeEnabled = true
    let deadline = ContinuousClock.now + .seconds(1)
    while await service.counts.verify == 0, ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }

    let counts = await service.counts
    XCTAssertGreaterThan(counts.readiness, 0)
    XCTAssertEqual(counts.verify, 1)
    XCTAssertEqual(counts.download, 0)
    XCTAssertEqual(state.appSettings.selectedLocalASR, .appleSpeech)
    XCTAssertEqual(state.appSettings.selectedLocalLLM.modelID, "stored-local-choice")
    XCTAssertTrue(state.appSettings.localLiveEnabled)
  }

  func testFinishingDownloadAfterOwnerSwitchesOnlineNeverSwitchesProviderBack() async {
    let download = HeldRoutingDownload()
    let state = makeState(local: true, downloader: { name, _ in await download.start(name) })
    let modelName = state.selectedLocalModelName
    state.installSelectedLocalModel()
    let deadline = ContinuousClock.now + .seconds(1)
    while !(await download.started), ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }
    let started = await download.started
    XCTAssertTrue(started)
    state.appSettings.secureLocalModeEnabled = false
    await download.finish()
    while state.isDownloadingLocalModel, ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }

    XCTAssertFalse(state.isDownloadingLocalModel)
    XCTAssertFalse(state.appSettings.secureLocalModeEnabled)
    XCTAssertEqual(state.selectedLocalModelName, modelName)
    XCTAssertEqual(state.appSettings.selectedLocalASR, .appleSpeech)
    XCTAssertFalse(state.localModelPreparing)
  }

  private func makeState(
    local: Bool, manager: LocalASRManager? = nil, prewarm: Bool = false,
    downloader: LocalModelDownloader? = nil
  ) -> AppState {
    var settings = AppSettings()
    settings.secureLocalModeEnabled = local
    settings.selectedLocalASR = .appleSpeech
    settings.localLiveEnabled = true
    settings.liveTranscriptionEnabled = true
    settings.purposeRoutingEnabled = true
    settings.selectedLocalLLM = .init(runtime: .llamaCpp, modelID: "stored-local-choice")
    settings.didMigrateToModeConfigs = true
    settings.modesSchemaVersion = 4
    settings.hasAutoSelectedFastLocalModel = true
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("rede-routing-\(UUID())")
    return AppState(appSettings: settings, transcriptionSettings: .init(), textImprovementSettings: .init(),
      dampfAblassenSettings: .init(), emojiTextSettings: .init(),
      localModelManager: .init(store: .init(rootDirectory: root.appendingPathComponent("models"))),
      prewarmEnginesAtLaunch: prewarm, credentialPresence: { _ in true },
      settingsFileURL: root.appendingPathComponent("settings.json"), lifecycleCenter: NotificationCenter(),
      localASRManager: manager, localModelDownloader: downloader ?? { _, _ in
        XCTFail("Unexpected model download")
        throw LocalASRFailure.unsupported
      })
  }
}

private actor HeldRoutingDownload {
  private var continuation: CheckedContinuation<URL, Never>?
  private var modelName = ""
  private(set) var started = false

  func start(_ modelName: String) async -> URL {
    self.modelName = modelName
    started = true
    return await withCheckedContinuation { continuation = $0 }
  }

  func finish() {
    continuation?.resume(returning: URL(fileURLWithPath: "/synthetic/\(modelName)"))
    continuation = nil
  }
}

private actor RoutingASRDouble: LocalASRServicing {
  private var state: LocalASRReadiness.State
  private(set) var counts = (readiness: 0, verify: 0, download: 0)

  init(state: LocalASRReadiness.State) { self.state = state }
  func readiness(_ selection: LocalASRSelection?, language: String) -> LocalASRReadiness {
    counts.readiness += 1
    return .init(state: state)
  }
  func verifyInstalled(_ selection: LocalASRSelection, language: String) {
    counts.verify += 1
    state = .ready
  }
  func prepare(
    _ selection: LocalASRSelection, language: String,
    onProgress: @escaping LocalASRDownloadService.Progress
  ) { counts.download += 1 }
  func remove(_ selection: LocalASRSelection) {}
}
