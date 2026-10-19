import XCTest

@testable import Rede

/// The strict provider switch as the settings UI sees it: which cards each path shows, that the
/// controls of the hidden path edit nothing but their own field, that stored choices survive a save
/// and load under either provider, and that the copy of one path never offers the other's controls.
/// Pure: no view, no AppState, no manager, no disk, no network.
final class ProcessingPathTests: XCTestCase {
  private let onlineOnly: Set<ProcessingPath.ModelsCard> = [.onlineExtras, .openAIKey, .modelOffer]
  private let localOnly: Set<ProcessingPath.ModelsCard> = [
    .localSpeech, .whisper, .localLanguageModel,
  ]

  private func plainSettings(secureLocal: Bool) -> AppSettings {
    var settings = AppSettings()
    settings.secureLocalModeEnabled = secureLocal
    return settings
  }

  /// Every stored choice of BOTH paths set to a non-default value.
  private func fullyConfigured(secureLocal: Bool) -> AppSettings {
    var settings = plainSettings(secureLocal: secureLocal)
    settings.selectedLocalASR = .moonshineGermanSmall
    settings.localLiveEnabled = true
    settings.selectedLocalTranscriptionModelName = "whisper-test-model-id"
    settings.selectedLocalLLM = LocalLLMSelection(runtime: .llamaCpp, modelID: "gguf-test-model")
    settings.liveTranscriptionEnabled = true
    settings.purposeRoutingEnabled = true
    settings.purposeRoutingIncludesFieldText = false
    var email = ModeConfig.default(for: .textImprover)
    email.rewrite.purposeRouting = .automatic
    settings.modes = [WorkflowType.textImprover.rawValue: email]
    settings.modeOrder = [WorkflowType.textImprover.rawValue]
    settings.hotkeys = [
      WorkflowType.localTranscription.rawValue: HotkeyRegistry.defaultConfig(
        modeID: WorkflowType.localTranscription.rawValue, slot: .localTranscription)
    ]
    return settings
  }

  private func dictionary(_ settings: AppSettings) throws -> [String: Any] {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(settings)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  /// The top-level stored keys whose value differs between two settings.
  private func changedKeys(_ before: AppSettings, _ after: AppSettings) throws -> Set<String> {
    let left = try dictionary(before)
    let right = try dictionary(after)
    return Set(left.keys).union(right.keys).filter {
      (left[$0] as? NSObject) != (right[$0] as? NSObject)
    }
  }

  // MARK: - Which cards each path shows

  func testOnlineShowsExactlyTheOnlineCards() {
    XCTAssertEqual(
      ProcessingPath.online.modelsCards, [.processing, .onlineExtras, .openAIKey, .modelOffer])
  }

  func testLocalShowsExactlyTheLocalCards() {
    XCTAssertEqual(
      ProcessingPath.local.modelsCards,
      [.processing, .localSpeech, .whisper, .localLanguageModel])
  }

  /// The owner's rule as a partition: no local recognition / live under online, no OpenAI control
  /// under local, and the provider switch itself is the only card both paths share.
  func testEveryCardBelongsToExactlyOnePathExceptTheSwitch() {
    let online = Set(ProcessingPath.online.modelsCards)
    let local = Set(ProcessingPath.local.modelsCards)
    XCTAssertEqual(online.intersection(local), [.processing])
    XCTAssertEqual(online.union(local), Set(ProcessingPath.ModelsCard.allCases))
    XCTAssertTrue(online.isDisjoint(with: localOnly), "local cards under online")
    XCTAssertTrue(local.isDisjoint(with: onlineOnly), "OpenAI cards under local")
    XCTAssertFalse(online.contains(.localSpeech), "no local speech / live section under online")
  }

  func testNoCardIsListedTwiceAndTheSwitchComesFirst() {
    for path in [ProcessingPath.online, .local] {
      XCTAssertEqual(Set(path.modelsCards).count, path.modelsCards.count, "\(path)")
      XCTAssertEqual(path.modelsCards.first, .processing, "\(path)")
    }
  }

  func testThePathFollowsTheGlobalSwitchOnly() {
    XCTAssertEqual(ProcessingPath(settings: plainSettings(secureLocal: false)), .online)
    XCTAssertEqual(ProcessingPath(settings: plainSettings(secureLocal: true)), .local)
    for secureLocal in [false, true] {
      var configured = fullyConfigured(secureLocal: secureLocal)
      let expected: ProcessingPath = secureLocal ? .local : .online
      XCTAssertEqual(ProcessingPath(settings: configured), expected)
      configured.selectedLocalASR = nil
      configured.localLiveEnabled = false
      configured.liveTranscriptionEnabled = false
      XCTAssertEqual(ProcessingPath(settings: configured), expected, "stored choices never decide")
    }
  }

  func testAutomatikModeToggleIsOnlineOnly() {
    XCTAssertTrue(ProcessingPath.online.showsAutomatikModeToggle)
    XCTAssertFalse(ProcessingPath.local.showsAutomatikModeToggle)
  }

  // MARK: - Selector lock

  func testTheSelectorIsLockedExactlyWhileASecondStartWouldBeRejected() {
    let phases: [WorkflowPhase] = [
      .idle, .running("aufnahme"), .variantChoice([]), .done("text"), .error("fehler"),
    ]
    for phase in phases {
      XCTAssertEqual(
        ProcessingPath.selectorIsLocked(during: phase), phase.blocksNewWorkflowStart, "\(phase)")
    }
    XCTAssertFalse(ProcessingPath.selectorIsLocked(during: .idle))
    XCTAssertFalse(ProcessingPath.selectorIsLocked(during: .done("text")))
    XCTAssertTrue(ProcessingPath.selectorIsLocked(during: .running("aufnahme")))
    XCTAssertTrue(ProcessingPath.selectorIsLocked(during: .variantChoice([])))
  }

  // MARK: - Choice preservation

  /// Saving and loading under EITHER provider keeps the choices of the other path intact: nothing
  /// in the document model normalises a stored value away because it is inert right now.
  func testStoredChoicesOfBothPathsSurviveSaveAndLoadUnderEitherProvider() throws {
    for secureLocal in [false, true] {
      let original = fullyConfigured(secureLocal: secureLocal)
      let decoded = try JSONDecoder().decode(
        AppSettings.self, from: try JSONEncoder().encode(original))
      XCTAssertEqual(decoded.secureLocalModeEnabled, secureLocal)
      XCTAssertEqual(decoded.selectedLocalASR, .moonshineGermanSmall)
      XCTAssertTrue(decoded.localLiveEnabled)
      XCTAssertEqual(decoded.selectedLocalTranscriptionModelName, "whisper-test-model-id")
      XCTAssertEqual(decoded.selectedLocalLLM.modelID, "gguf-test-model")
      XCTAssertTrue(decoded.liveTranscriptionEnabled)
      XCTAssertTrue(decoded.purposeRoutingEnabled)
      XCTAssertFalse(decoded.purposeRoutingIncludesFieldText)
      XCTAssertEqual(
        decoded.modes[WorkflowType.textImprover.rawValue]?.rewrite.purposeRouting, .automatic)
      XCTAssertEqual(decoded.modeOrder, original.modeOrder)
      XCTAssertEqual(decoded.hotkeys, original.hotkeys)
      XCTAssertEqual(try changedKeys(original, decoded), [])
    }
  }

  /// A hidden control can still be edited through its model (tests, restores, future surfaces): each
  /// edit writes its own field and never the provider.
  func testEveryProviderSpecificEditTouchesOnlyItsOwnFields() throws {
    for secureLocal in [false, true] {
      var base = plainSettings(secureLocal: secureLocal)
      base.selectedLocalASR = .appleSpeech

      let engine = LocalASRSettingsModel.selecting(.moonshineGermanSmall, in: base)
      XCTAssertEqual(try changedKeys(base, engine), ["selectedLocalASR"])

      let whisper = LocalASRSettingsModel.choosingWhisperModel("another-whisper", in: base)
      XCTAssertEqual(
        try changedKeys(base, whisper), ["selectedLocalASR", "selectedLocalTranscriptionModelName"])

      let localLive = LocalASRSettingsModel.settingLocalLive(true, in: base)
      XCTAssertEqual(try changedKeys(base, localLive), ["localLiveEnabled"])

      let openAILive = LiveSettingsModel(
        settings: base, hasAPIKey: true, microphoneAuthorized: true
      ).setting(true)
      XCTAssertEqual(try changedKeys(base, openAILive), ["liveTranscriptionEnabled"])

      let routing = PurposeRoutingSettingsModel(settings: base, hasAPIKey: true)
      XCTAssertEqual(
        try changedKeys(base, routing.settingEnabled(true)), ["purposeRoutingEnabled"])
      XCTAssertEqual(
        try changedKeys(base, routing.settingFieldText(false)), ["purposeRoutingIncludesFieldText"])

      for edited in [engine, whisper, localLive, openAILive, routing.settingEnabled(true)] {
        XCTAssertEqual(edited.secureLocalModeEnabled, secureLocal)
      }
    }
  }

  // MARK: - Copy

  func testTheNoteNamesStoredChoicesOfTheOtherPathOnlyWhenSomethingIsStored() {
    // Fresh settings: nothing stored for the other path, so no extra line anywhere.
    XCTAssertNil(ProcessingPath.online.storedChoicesNote(in: plainSettings(secureLocal: false)))
    XCTAssertNil(ProcessingPath.local.storedChoicesNote(in: plainSettings(secureLocal: true)))

    var online = plainSettings(secureLocal: false)
    online.selectedLocalASR = .appleSpeech
    XCTAssertTrue(
      ProcessingPath.online.storedChoicesNote(in: online)?.contains("lokal · sicher") ?? false)
    online.selectedLocalASR = nil
    XCTAssertNil(ProcessingPath.online.storedChoicesNote(in: online))
    online.localLiveEnabled = true
    XCTAssertNotNil(ProcessingPath.online.storedChoicesNote(in: online))

    var local = plainSettings(secureLocal: true)
    local.liveTranscriptionEnabled = true
    XCTAssertTrue(
      ProcessingPath.local.storedChoicesNote(in: local)?.contains("online · OpenAI") ?? false)
    local.liveTranscriptionEnabled = false
    XCTAssertNil(ProcessingPath.local.storedChoicesNote(in: local))
    local.purposeRoutingEnabled = true
    XCTAssertNotNil(ProcessingPath.local.storedChoicesNote(in: local))
  }

  func testChoicesThatApplyToTheCurrentPathAreNeverReportedAsStoredElsewhere() {
    // Local choices under local and OpenAI choices under online are in use, not parked.
    var local = plainSettings(secureLocal: true)
    local.selectedLocalASR = .moonshineGermanSmall
    local.localLiveEnabled = true
    XCTAssertNil(ProcessingPath.local.storedChoicesNote(in: local))

    var online = plainSettings(secureLocal: false)
    online.liveTranscriptionEnabled = true
    online.purposeRoutingEnabled = true
    XCTAssertNil(ProcessingPath.online.storedChoicesNote(in: online))
  }

  /// Everything the processing card and the mode cards say about the ACTIVE path.
  private func activePathLines(_ path: ProcessingPath, _ settings: AppSettings) -> [String] {
    [
      path.caption(in: settings), path.routeSummary(in: settings),
      path.routeDisclosure(in: settings),
    ]
  }

  /// Online copy says OpenAI. It names no local engine and no transcription model either: the API
  /// default (`gpt-transcribe`, `whisper-1` only as a compatibility fallback) is not the UI's to claim.
  func testOnlineCopyNamesOpenAIButNoLocalEngineOrTranscriptionModel() {
    let words = ["lokal", "llama", "moonshine", "apple speech", "gguf", "whisper"]
    for configured in [fullyConfigured(secureLocal: false), plainSettings(secureLocal: false)] {
      for line in activePathLines(.online, configured) {
        for word in words {
          XCTAssertFalse(line.lowercased().contains(word), "\(word) in: \(line)")
        }
      }
    }
  }

  func testLocalCopyNeverOffersOpenAI() {
    for configured in [fullyConfigured(secureLocal: true), plainSettings(secureLocal: true)] {
      for line in activePathLines(.local, configured) {
        XCTAssertFalse(line.lowercased().contains("openai"), "OpenAI in: \(line)")
      }
    }
  }

  func testOnlineCaptionStatesWhatGoesToOpenAI() {
    let caption = ProcessingPath.online.caption(in: plainSettings(secureLocal: false))
    for topic in ["transkription", "live-text", "umschreiben", "OpenAI", "online"] {
      XCTAssertTrue(caption.contains(topic), "\(topic) in: \(caption)")
    }
  }

  func testRouteCopyNamesTheEngineThatRuns() {
    var whisper = plainSettings(secureLocal: true)
    whisper.selectedLocalASR = nil
    XCTAssertEqual(ProcessingPath.localSpeechName(in: whisper), "Whisper")
    XCTAssertEqual(ProcessingPath.local.routeSummary(in: whisper), "global: Whisper + llama.cpp")
    XCTAssertTrue(ProcessingPath.local.routeDisclosure(in: whisper).contains("über Whisper"))

    for engine in [LocalASRSelection.appleSpeech, .moonshineGermanSmall] {
      var chosen = plainSettings(secureLocal: true)
      chosen.selectedLocalASR = engine
      XCTAssertEqual(ProcessingPath.localSpeechName(in: chosen), "lokale spracherkennung")
      XCTAssertEqual(
        ProcessingPath.local.routeSummary(in: chosen), "global: lokale spracherkennung + llama.cpp")
      XCTAssertFalse(ProcessingPath.local.routeDisclosure(in: chosen).contains("Whisper"))
    }
    XCTAssertEqual(
      ProcessingPath.online.routeSummary(in: plainSettings(secureLocal: false)),
      "global: OpenAI-Transkription + OpenAI-Modell")
  }

  func testCopyFollowsTheLowercaseVoiceAndMakesNoForbiddenClaims() {
    let forbidden = [
      "perfekt", "garantiert", "immer richtig", "nicht gespeichert", "beste qualität",
    ]
    var lines = [ProcessingPath.selectorLockedHint]
    for secureLocal in [false, true] {
      for configured in [
        plainSettings(secureLocal: secureLocal), fullyConfigured(secureLocal: secureLocal),
      ] {
        let path = ProcessingPath(settings: configured)
        lines += activePathLines(path, configured)
        lines += path.storedChoicesNote(in: configured).map { [$0] } ?? []
      }
    }
    for line in lines {
      XCTAssertTrue(line.first?.isLowercase ?? false, "copy should start lowercase: \(line)")
      for phrase in forbidden {
        XCTAssertFalse(line.lowercased().contains(phrase), "\(phrase) in: \(line)")
      }
    }
  }
}
