import XCTest

@testable import Rede

/// State tables and edit guards for the "lokale spracherkennung" card. Pure: no manager, no disk,
/// no microphone — readiness and progress are injected.
final class LocalASRSettingsModelTests: XCTestCase {
  private let moonshine = LocalASRCatalog.moonshineGermanSmall
  private let apple = LocalASRCatalog.appleSpeech

  private func ready(trusted: Bool = true) -> LocalASRReadiness {
    LocalASRReadiness(state: .ready, finalTextTrusted: trusted)
  }

  private func model(
    selection: LocalASRSelection? = nil, live: Bool = false, secure: Bool = false,
    readiness: [String: LocalASRReadiness] = [:],
    progress: [String: LocalASRDownloadProgress] = [:],
    language: String = "de", microphone: Bool = true, whisper: String? = nil, os: Int = 26
  ) -> LocalASRSettingsModel {
    var settings = AppSettings()
    settings.selectedLocalASR = selection
    settings.localLiveEnabled = live
    settings.secureLocalModeEnabled = secure
    return LocalASRSettingsModel(
      settings: settings, readiness: readiness, progress: progress, language: language,
      microphoneAuthorized: microphone, installedWhisperName: whisper, osMajorVersion: os)
  }

  // MARK: - Edits

  func testChoosingAnEngineTouchesOnlyTheSelection() {
    var settings = AppSettings()
    settings.selectedLocalTranscriptionModelName = "existing-whisper-id"
    settings.localLiveEnabled = true
    settings.liveTranscriptionEnabled = true
    let updated = LocalASRSettingsModel.selecting(.moonshineGermanSmall, in: settings)
    XCTAssertEqual(updated.selectedLocalASR, .moonshineGermanSmall)
    XCTAssertEqual(updated.selectedLocalTranscriptionModelName, "existing-whisper-id")
    XCTAssertTrue(updated.localLiveEnabled)
    XCTAssertTrue(updated.liveTranscriptionEnabled)
    XCTAssertEqual(updated.secureLocalModeEnabled, settings.secureLocalModeEnabled)
    XCTAssertNil(LocalASRSettingsModel.selecting(nil, in: updated).selectedLocalASR)
  }

  func testNutzenOnAWhisperModelReturnsToTheWhisperPath() {
    var settings = AppSettings()
    settings.selectedLocalASR = .appleSpeech
    let updated = LocalASRSettingsModel.choosingWhisperModel("another-whisper-id", in: settings)
    XCTAssertNil(updated.selectedLocalASR)
    XCTAssertEqual(updated.selectedLocalTranscriptionModelName, "another-whisper-id")
  }

  func testLocalLiveIsOffByDefaultAndTheSwitchTouchesOnlyItself() {
    XCTAssertFalse(AppSettings().localLiveEnabled)
    var settings = AppSettings()
    settings.liveTranscriptionEnabled = false
    settings.selectedLocalASR = .appleSpeech
    let on = LocalASRSettingsModel.settingLocalLive(true, in: settings)
    XCTAssertTrue(on.localLiveEnabled)
    XCTAssertFalse(on.liveTranscriptionEnabled, "the OpenAI live switch is a separate setting")
    XCTAssertEqual(on.selectedLocalASR, .appleSpeech)
  }

  // MARK: - Engine state

  func testStatusFollowsTheBackendReadinessAndNeverGuesses() {
    let states: [(LocalASRReadiness, LocalASREngineStatus)] = [
      (ready(), .ready(finalTextTrusted: true)),
      (ready(trusted: false), .ready(finalTextTrusted: false)),
      (.init(state: .needsDownload), .needsDownload), (.init(state: .notVerified), .notVerified),
    ]
    for (readiness, expected) in states {
      XCTAssertEqual(model(readiness: ["moonshine": readiness]).status(of: moonshine), expected)
    }
    XCTAssertEqual(model().status(of: apple), .checking, "not read yet is not 'unavailable'")
    XCTAssertEqual(model().status(of: moonshine), .checking)
  }

  func testUnavailableSaysWhy() {
    let none = ["apple-speech": LocalASRReadiness(state: .unavailable)]
    XCTAssertEqual(
      model(readiness: none, os: 15).status(of: apple), .unavailable(.macOSTooOld(required: 26)))
    XCTAssertEqual(
      model(readiness: none, os: 26).status(of: apple), .unavailable(.notSupportedHere))
    let english = ["moonshine": LocalASRReadiness(state: .unavailable)]
    XCTAssertEqual(
      model(readiness: english, language: "en-US").status(of: moonshine),
      .unavailable(.languageNotSupported))
    XCTAssertEqual(
      model(readiness: english, language: "de-DE").status(of: moonshine),
      .unavailable(.notSupportedHere))
  }

  func testPreparationProgressIsDeterminateOnlyWhenBytesAreKnown() {
    let half = LocalASRDownloadProgress(
      fraction: 0.5, receivedBytes: 60_900_000, totalBytes: 121_800_823)
    let busy = model(
      readiness: ["moonshine": .init(state: .needsDownload)], progress: ["moonshine": half])
    guard case .preparing(let work) = busy.status(of: moonshine) else {
      return XCTFail("preparing")
    }
    XCTAssertEqual(work.fraction, 0.5)
    XCTAssertEqual(busy.progressLine(work, model: moonshine), "61 von 122 MB")
    XCTAssertEqual(busy.status(of: moonshine).pill.label, "lädt 50 %")

    let unsized = LocalASRDownloadProgress(fraction: 0, receivedBytes: 0, totalBytes: 0)
    let appleBusy = model(
      readiness: ["apple-speech": .init(state: .needsDownload)], progress: ["apple-speech": unsized]
    )
    guard case .preparing(let appleWork) = appleBusy.status(of: apple) else {
      return XCTFail("preparing")
    }
    XCTAssertNil(appleWork.fraction)
    XCTAssertTrue(appleBusy.progressLine(appleWork, model: apple).contains("macOS lädt"))
  }

  func testVerifyOnlyRunsNeverClaimADownload() {
    let start = LocalASRDownloadProgress(fraction: 0, receivedBytes: 0, totalBytes: 121_800_823)
    let verifying = model(
      readiness: ["moonshine": .init(state: .notVerified)], progress: ["moonshine": start])
    guard case .preparing(let work) = verifying.status(of: moonshine) else {
      return XCTFail("preparing")
    }
    XCTAssertFalse(work.isDownloading)
    XCTAssertNil(work.fraction)
    XCTAssertEqual(verifying.progressLine(work, model: moonshine), "wird geprüft …")
  }

  func testOnlyBackendReadyIsCalledBereit() {
    let states: [LocalASRReadiness.State?] = [
      nil, .ready, .needsDownload, .notVerified, .unavailable,
    ]
    for state in states {
      let readiness = state.map { ["apple-speech": LocalASRReadiness(state: $0)] } ?? [:]
      let label = model(selection: .appleSpeech, readiness: readiness).headerPill.label
      XCTAssertEqual(label == "bereit", state == .ready, "\(String(describing: state)): \(label)")
    }
  }

  // MARK: - Rows

  func testRowActionsFollowTheState() {
    func action(_ state: LocalASRReadiness.State, _ model: LocalASRModelDescriptor)
      -> LocalASRSettingsModel.PrimaryAction?
    {
      self.model(readiness: [model.id: .init(state: state)]).primaryAction(for: model)
    }
    XCTAssertEqual(action(.needsDownload, moonshine), .download)
    XCTAssertEqual(action(.needsDownload, apple), .prepare)
    XCTAssertEqual(action(.notVerified, moonshine), .verify)
    XCTAssertEqual(action(.notVerified, apple), .verify)
    XCTAssertNil(action(.ready, moonshine))
    XCTAssertNil(action(.unavailable, apple))
    let busy = model(progress: ["moonshine": .init(fraction: 0, receivedBytes: 0, totalBytes: 1)])
    XCTAssertEqual(busy.primaryAction(for: moonshine), .cancel)
  }

  func testOnlyADownloadedEngineCanBeRemovedAndNeverWhilePreparing() {
    let both = model(readiness: ["moonshine": ready(), "apple-speech": ready()])
    XCTAssertTrue(both.canRemove(moonshine))
    XCTAssertFalse(both.canRemove(apple), "Apple's OS-managed assets have no removal")
    let missing = model(readiness: ["moonshine": .init(state: .needsDownload)])
    XCTAssertFalse(missing.canRemove(moonshine))
    let busy = model(
      readiness: ["moonshine": ready()],
      progress: ["moonshine": .init(fraction: 0.2, receivedBytes: 1, totalBytes: 5)])
    XCTAssertFalse(busy.canRemove(moonshine))
  }

  func testEnginesThatCannotRunHereAreNotOffered() {
    let unavailable = model(readiness: ["apple-speech": .init(state: .unavailable)])
    XCTAssertFalse(unavailable.canSelect(apple))
    XCTAssertFalse(model().canSelect(apple), "not checked yet")
    XCTAssertTrue(
      model(readiness: ["moonshine": .init(state: .needsDownload)]).canSelect(moonshine))
    XCTAssertFalse(
      model(selection: .moonshineGermanSmall, readiness: ["moonshine": ready()])
        .canSelect(moonshine), "already chosen")
  }

  func testMoonshineFactsMatchTheCatalog() {
    XCTAssertEqual(moonshine.downloadBytes, 121_800_823)
    XCTAssertEqual(LocalASRSettingsCopy.megabytes(moonshine.downloadBytes), "122 MB")
    XCTAssertTrue(
      moonshine.attribution.contains(LocalASRCatalog.moonshineSDKVersion))
    let subtitle = model().subtitle(for: moonshine)
    XCTAssertTrue(
      subtitle.contains("122 MB") && subtitle.contains("MIT")
        && subtitle.contains("v\(LocalASRCatalog.moonshineSDKVersion)"))
    XCTAssertTrue(model().subtitle(for: apple).contains("von macOS verwaltet"))
  }

  // MARK: - Local live

  func testWhisperCannotGoLive() {
    let whisper = model(selection: nil, live: true, whisper: "Whisper Small")
    XCTAssertEqual(whisper.liveStatus, .noEngineSelected)
    XCTAssertEqual(whisper.liveTone, .attention)
    XCTAssertTrue(whisper.liveLine.contains("Whisper kann nicht live"))
  }

  func testLiveStatusMirrorsTheBackendResolverEvenWhileTheSwitchIsOff() {
    let table: [(LocalASRReadiness, Bool, LocalASRLiveStatus)] = [
      (ready(), true, .ready(finalTextTrusted: true)),
      (ready(trusted: false), true, .ready(finalTextTrusted: false)),
      (ready(), false, .blocked(.noMicrophone)),
      (.init(state: .needsDownload), true, .blocked(.engineNotInstalled)),
      (.init(state: .notVerified), true, .blocked(.notVerified)),
      (.init(state: .unavailable), true, .blocked(.unsupported)),
    ]
    for live in [false, true] {
      for (readiness, microphone, expected) in table {
        let current = model(
          selection: .moonshineGermanSmall, live: live, readiness: ["moonshine": readiness],
          microphone: microphone)
        XCTAssertEqual(current.liveStatus, expected, "live \(live)")
      }
    }
    XCTAssertEqual(model(selection: .appleSpeech).liveStatus, .checking)
  }

  func testLocalLiveHasNoSecureLocalExclusion() {
    for secure in [false, true] {
      let current = model(
        selection: .appleSpeech, live: true, secure: secure, readiness: ["apple-speech": ready()])
      XCTAssertEqual(current.liveStatus, .ready(finalTextTrusted: true), "secure \(secure)")
    }
  }

  func testUnknownStoredSelectionIsNeverMappedOntoAnotherEngine() {
    let unknown = LocalASRSelection(
      engineID: "moonshine", modelID: "small-streaming-de", version: "9999")
    let current = model(selection: unknown, readiness: ["moonshine": ready()])
    XCTAssertEqual(current.liveStatus, .unknownEngine)
    XCTAssertEqual(current.headerPill.label, "unbekannt")
    XCTAssertFalse(current.descriptors.contains { current.isSelected($0) })
  }

  func testUntrustedFinalMeansLiveIsOnlyADisplay() {
    let current = model(
      selection: .appleSpeech, live: true, readiness: ["apple-speech": ready(trusted: false)])
    XCTAssertTrue(current.liveLine.contains("danach trotzdem noch einmal"))
    XCTAssertNotNil(current.statusLine(for: apple))
    XCTAssertNil(model(readiness: ["apple-speech": ready()]).statusLine(for: apple))
  }

  // MARK: - Fallback and removal wording

  func testSelectedButNotReadyNamesTheWhisperFallbackOnlyWhenInstalled() {
    let missing = ["moonshine": LocalASRReadiness(state: .needsDownload)]
    let withWhisper = model(
      selection: .moonshineGermanSmall, readiness: missing, whisper: "Whisper Small")
    XCTAssertTrue(
      withWhisper.statusLine(for: moonshine)?.contains("stattdessen nutzt rede Whisper") == true)
    let without = model(selection: .moonshineGermanSmall, readiness: missing)
    XCTAssertTrue(
      without.statusLine(for: moonshine)?.contains("kann rede dann nicht transkribieren") == true)
    let unchosen = model(readiness: missing, whisper: "Whisper Small")
    XCTAssertFalse(unchosen.statusLine(for: moonshine)?.contains("Whisper") ?? false)
  }

  func testRemovalCopyAdmitsTheTrashAndNeverPromisesFreedSpace() {
    let chosen = model(selection: .moonshineGermanSmall, readiness: ["moonshine": ready()])
    let text = chosen.removalMessage(for: moonshine)
    XCTAssertTrue(text.contains("papierkorb") && text.contains("122 MB"))
    XCTAssertFalse(text.contains("gibt"), text)
    XCTAssertTrue(text.contains("zurück auf Whisper"))
    XCTAssertFalse(model().removalMessage(for: moonshine).contains("zurück auf Whisper"))
  }
}
