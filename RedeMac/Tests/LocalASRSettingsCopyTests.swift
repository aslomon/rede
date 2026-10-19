import XCTest

@testable import Rede

/// Guards for the German copy of the "lokale spracherkennung" card: no quality or perfection
/// claims, the brand's lowercase voice, honest vocabulary and accuracy notes, no cloud wording
/// outside the explicit "nothing goes to OpenAI" statements.
final class LocalASRSettingsCopyTests: XCTestCase {
  private let forbidden = [
    "beste qualität", "beste erkennung", "bestens", "perfekt", "garantiert", "immer richtig",
    "immer genau", "nicht gespeichert",
  ]
  /// Proper names keep their spelling at a sentence start (DESIGN.md lowercase voice).
  private let properNouns = ["Apple", "Moonshine", "Whisper", "macOS", "OpenAI"]

  private let failures: [LocalASRFailure] = [
    .unsupported, .assetsMissing, .notVerified, .integrity, .invalidAudio, .noSpeech, .engineFailed,
    .overflow, .timeout, .cancelled, .downloadStatus(503),
  ]

  /// Every line a model can show, over the states that change the wording.
  private var modelLines: [String] {
    var lines: [String] = []
    let readiness: [LocalASRReadiness?] = [
      nil, .init(state: .ready, finalTextTrusted: true), .init(state: .ready),
      .init(state: .needsDownload), .init(state: .notVerified), .init(state: .unavailable),
    ]
    let selections: [LocalASRSelection?] = [nil, .appleSpeech, .moonshineGermanSmall]
    for selection in selections {
      for known in readiness {
        for (language, os, whisper, microphone, live) in [
          ("de", 26, Optional("Whisper Small"), true, true), ("en", 15, nil, false, false),
        ] {
          let map = known.map { ["apple-speech": $0, "moonshine": $0] } ?? [:]
          var settings = AppSettings()
          settings.selectedLocalASR = selection
          settings.localLiveEnabled = live
          let model = LocalASRSettingsModel(
            settings: settings, readiness: map, progress: [:], language: language,
            microphoneAuthorized: microphone, installedWhisperName: whisper, osMajorVersion: os)
          lines += [model.liveLine, model.headerPill.label, model.whisperSubtitle]
          for descriptor in model.descriptors {
            lines += [model.title(for: descriptor), model.subtitle(for: descriptor)]
            lines += [model.removalMessage(for: descriptor)]
            lines += model.statusLine(for: descriptor).map { [$0] } ?? []
          }
        }
      }
    }
    return lines
  }

  private var staticLines: [String] {
    typealias Copy = LocalASRSettingsCopy
    var lines = [Copy.caption, Copy.liveFallback, Copy.whisperTitle, Copy.whisperMissing]
    lines += [Copy.whisperInactiveCaption, Copy.whisperInactiveEmpty, Copy.dismissHint]
    lines += [Copy.moreModels, Copy.secureLocalProcessing(usesWhisper: true)]
    lines += [Copy.secureLocalProcessing(usesWhisper: false)]
    lines += Copy.engineDisclosure + Copy.liveDisclosure
    for failure in failures {
      lines += [failure.copy(in: .preparing), failure.copy(in: .fallback), failure.fallbackCopy]
    }
    return lines
  }

  func testNoCopyClaimsQualityPerfectionOrStorageGuarantees() {
    for text in staticLines + modelLines {
      for phrase in forbidden {
        XCTAssertFalse(text.lowercased().contains(phrase), "\(phrase) in: \(text)")
      }
    }
  }

  func testCopyFollowsTheLowercaseVoice() {
    for text in staticLines + modelLines {
      let first = text.first
      XCTAssertTrue(
        first?.isLowercase == true || properNouns.contains { text.hasPrefix($0) },
        "copy should start lowercase: \(text)")
    }
  }

  func testStatusAndLiveLinesNeverMentionTheCloud() {
    for text in modelLines {
      for word in ["openai", "cloud", "server"] {
        XCTAssertFalse(text.lowercased().contains(word), "\(word) in: \(text)")
      }
    }
  }

  func testAccuracyAndVocabularyNotesStayHonest() {
    let live = LocalASRSettingsCopy.liveDisclosure.joined(separator: " ")
    XCTAssertTrue(live.contains("nicht fehlerfrei"))
    XCTAssertTrue(live.contains("namen und e-mail-adressen"))
    XCTAssertTrue(live.contains("Moonshine unterstützt sie nicht"))
    XCTAssertTrue(live.contains("nicht dokumentiert"))
    XCTAssertTrue(
      live.contains("vokabular-korrektur von rede läuft danach trotzdem"),
      "the engines' missing hints must not read as 'vocabulary is useless'")
    XCTAssertTrue(live.contains("hilft bei manchen namen, nicht bei allen"), "no name promise")
    XCTAssertTrue(
      live.contains("nicht, dass jedes wort stimmt"), "final-text trust is not accuracy")
    XCTAssertTrue(live.contains("vollständig beendet"))
    XCTAssertTrue(live.contains("schickt nie etwas an OpenAI"))
  }

  /// The vocabulary note says hints are unsupported/undocumented. If a backend engine ever starts
  /// accepting them, this fails so the copy gets revisited instead of silently going stale.
  func testVocabularyNoteMatchesTheBackendCapabilities() {
    for descriptor in LocalASRCatalog.models {
      let capabilities = LocalASRCatalog.capabilities(for: descriptor.selection)
      XCTAssertEqual(capabilities?.acceptsVocabularyHints, false, descriptor.id)
      XCTAssertEqual(capabilities?.streamsPartialText, true, descriptor.id)
    }
  }

  func testTheOrdinaryFileFallbackStaysVisibleCopy() {
    XCTAssertTrue(LocalASRSettingsCopy.liveFallback.contains("danach lokal wie gewohnt"))
  }

  func testDataFlowCopyNamesTheExplicitDownloadAndOsManagedAssets() {
    let flow = LocalASRSettingsCopy.engineDisclosure.joined(separator: " ")
    XCTAssertTrue(flow.contains("ohne OpenAI und ohne cloud-rückfall"))
    XCTAssertTrue(flow.contains("startet erst, wenn du"))
    XCTAssertTrue(flow.contains("papierkorb"))
    XCTAssertTrue(flow.contains("rede kann sie nicht entfernen"))
  }

  /// "nur die update-prüfung läuft weiter" left out the model downloads the user starts.
  func testSecureLocalCaptionNamesUpdateCheckAndUserStartedDownloads() {
    for usesWhisper in [true, false] {
      let text = LocalASRSettingsCopy.secureLocalProcessing(usesWhisper: usesWhisper)
      XCTAssertTrue(text.contains("keine inhalte gehen an online-dienste"), text)
      XCTAssertTrue(text.contains("update-prüfung"), text)
      XCTAssertTrue(text.contains("modell-downloads, die du anstößt"), text)
      XCTAssertTrue(text.contains("beide ohne inhalte"), text)
      XCTAssertFalse(text.contains("läuft weiter"), text)
      XCTAssertEqual(text.contains("Whisper"), usesWhisper, text)
      XCTAssertEqual(text.contains("lokale spracherkennung"), !usesWhisper, text)
    }
  }

  /// The window behind the link has no Apple Speech / Moonshine rows, so it is not "alle modelle".
  func testMoreModelsLinkDoesNotPromiseEveryModel() {
    XCTAssertEqual(LocalASRSettingsCopy.moreModels, "weitere modelle")
    XCTAssertFalse(LocalASRSettingsCopy.moreModels.contains("alle"))
  }

  func testEveryBackendFailureHasCopyInBothContexts() {
    for failure in failures {
      XCTAssertFalse(failure.copy(in: .preparing).isEmpty)
      XCTAssertFalse(failure.copy(in: .fallback).isEmpty)
    }
    XCTAssertTrue(LocalASRFailure.engineFailed.copy(in: .preparing).contains("verbindung"))
    XCTAssertTrue(LocalASRFailure.downloadStatus(503).copy(in: .preparing).contains("503"))
  }
}
