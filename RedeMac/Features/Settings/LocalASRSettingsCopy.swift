import Foundation

/// How loud a status is. The view maps it to a pill state, icon and tint.
enum LocalASRTone: Equatable {
  case ready, download, attention, neutral, local
}

/// Static German copy of the "lokale spracherkennung" card, as plain strings so tests can scan
/// every line for forbidden claims. No line promises accuracy: the engines produce German live text
/// but still get names and e-mail addresses wrong, and they take vocabulary hints unreliably (the
/// app's own vocabulary correction still runs afterwards and helps with some names, not all).
/// The card only exists under the local processing path, so no line explains when it applies.
enum LocalASRSettingsCopy {
  static let caption = "das audio bleibt auf deinem Mac."

  /// Always visible under the live switch: the ordinary local file pass is the safety net.
  static let liveFallback =
    "klappt live nicht, transkribiert rede die aufnahme danach lokal wie gewohnt."

  static let engineDisclosureLabel = "was wird geladen?"
  static let engineDisclosure: [String] = [
    "die erkennung läuft auf deinem Mac, auch live — ohne OpenAI und ohne cloud-rückfall. nur das "
      + "laden der modelldateien braucht internet und startet erst, wenn du „laden“ oder "
      + "„vorbereiten“ tippst.",
    "Moonshine kommt von download.moonshine.ai und wird per prüfsumme kontrolliert. „entfernen“ legt "
      + "die dateien in den papierkorb. die Apple-sprachdaten lädt und verwaltet macOS — rede kann "
      + "sie nicht entfernen.",
  ]

  static let liveDisclosureLabel = "was heißt live-text lokal?"
  static let liveDisclosure: [String] = [
    "beide engines liefern deutschen text schon beim sprechen, aber nicht fehlerfrei: namen und "
      + "e-mail-adressen kommen manchmal falsch an. prüfe wichtige angaben vor dem senden.",
    "vokabular-hinweise nehmen die engines selbst nicht verlässlich an: Moonshine unterstützt sie "
      + "nicht, bei Apple Speech sind sie nicht dokumentiert. die vokabular-korrektur von rede läuft "
      + "danach trotzdem und hilft bei manchen namen, nicht bei allen.",
    "endet live sauber, übernimmt rede diesen text und spart die zweite transkription. „sauber“ "
      + "heißt nur: vollständig beendet — nicht, dass jedes wort stimmt. sonst transkribiert rede "
      + "die aufnahme danach lokal.",
    "der OpenAI-live-text gehört zu „online · OpenAI“ und erscheint hier nicht. sein gespeicherter "
      + "wert bleibt erhalten. live-text lokal schickt nie etwas an OpenAI.",
  ]

  /// The link on the Whisper card goes to the `modelle` hub window (Whisper, text models,
  /// embedding). It does not list Apple Speech or Moonshine, so it must not say "alle".
  static let moreModels = "weitere modelle"

  /// Data-flow note under "verarbeitung" in "lokal · sicher". Content stays on the Mac; the only
  /// network traffic is the update check and model downloads the user triggers, neither with content.
  static func secureLocalProcessing(usesWhisper: Bool) -> String {
    let engine = usesWhisper ? "Whisper" : "lokale spracherkennung"
    return "alles bleibt auf deinem Mac: \(engine) + lokales llama.cpp-Modell. keine inhalte gehen "
      + "an online-dienste. internet brauchen nur die update-prüfung und modell-downloads, die du "
      + "anstößt — beide ohne inhalte."
  }

  static let whisperTitle = "Whisper (bisher)"
  static let whisperMissing = "kein Whisper-Modell geladen"
  static let whisperInactiveCaption =
    "gerade nicht aktiv — oben ist eine andere engine gewählt. Whisper springt nur ein, wenn sie "
    + "ausfällt."
  static let whisperInactiveEmpty =
    "optional: ohne Whisper-Modell gibt es keinen rückfall, falls die gewählte engine ausfällt."
  static let dismissHint = "hinweis schließen"

  /// Megabytes as the Finder counts them (1 MB = 1,000,000 bytes), no decimals: 121,800,823 → "122 MB".
  static func megabytes(_ bytes: Int64) -> String {
    "\(Int((Double(bytes) / 1_000_000).rounded())) MB"
  }
}

// MARK: - Failures

enum LocalASRFailureContext { case preparing, fallback }

extension LocalASRFailure {
  /// One factual sentence per backend failure. `engineFailed` also covers network errors during
  /// preparation (the manager folds every non-ASR error into it), so that context says so.
  func copy(in context: LocalASRFailureContext) -> String {
    switch self {
    case .unsupported: return "wird auf diesem Mac nicht unterstützt."
    case .assetsMissing: return "die modelldateien fehlen noch — lade sie zuerst."
    case .notVerified: return "noch nicht geprüft — tippe auf „prüfen“."
    case .integrity: return "die dateien haben die prüfung nicht bestanden."
    case .invalidAudio: return "die aufnahme ließ sich nicht lesen."
    case .noSpeech: return "es wurde keine sprache erkannt."
    case .engineFailed:
      return context == .preparing
        ? "laden, prüfen oder entfernen hat nicht geklappt — prüfe deine verbindung und versuch es "
          + "erneut."
        : "die engine hat einen fehler gemeldet."
    case .overflow: return "die engine kam mit der audiomenge nicht mit."
    case .timeout: return "die engine hat zu lange gebraucht."
    case .cancelled: return "abgebrochen."
    case .downloadStatus(let code): return "der download-server antwortete mit status \(code)."
    }
  }

  /// Calm, never red: the dictation still went through on Whisper.
  var fallbackCopy: String {
    "zuletzt hat Whisper übernommen — grund: \(copy(in: .fallback))"
  }
}

// MARK: - Status pills

extension LocalASREngineStatus {
  var pill: (tone: LocalASRTone, label: String) {
    switch self {
    case .checking: return (.neutral, "prüfe …")
    case .ready: return (.ready, "bereit")
    case .needsDownload: return (.download, "laden nötig")
    case .notVerified: return (.attention, "nicht geprüft")
    case .unavailable: return (.attention, "nicht verfügbar")
    case .preparing(let work):
      if !work.isDownloading { return (.download, "prüft …") }
      guard let fraction = work.fraction else { return (.download, "bereitet vor …") }
      return fraction >= 1 ? (.download, "prüft …") : (.download, "lädt \(Int(fraction * 100)) %")
    }
  }
}

extension LocalASRSettingsModel {
  var headerPill: (tone: LocalASRTone, label: String) {
    switch headerStatus {
    case .whisper(let installed):
      return installed ? (.local, "Whisper lokal") : (.download, "Whisper laden")
    case .engine(let status): return status.pill
    case .unknownEngine: return (.attention, "unbekannt")
    }
  }

  // MARK: - Rows

  func title(for model: LocalASRModelDescriptor) -> String {
    if model.selection == .appleSpeech { return "Apple Speech" }
    if model.selection == .moonshineGermanSmall { return "Moonshine · Deutsch" }
    return model.displayName
  }

  /// The name as it reads inside a sentence ("Moonshine ist noch nicht geladen").
  func shortName(for model: LocalASRModelDescriptor) -> String {
    model.selection == .moonshineGermanSmall ? "Moonshine" : title(for: model)
  }

  func subtitle(for model: LocalASRModelDescriptor) -> String {
    if model.kind == .osManaged {
      return "macOS \(model.minimumMacOS) · apple silicon · von macOS verwaltet"
    }
    var parts = [LocalASRSettingsCopy.megabytes(model.downloadBytes), model.license]
    if model.selection == .moonshineGermanSmall {
      parts.insert("klein", at: 0)
      parts.append("v\(LocalASRCatalog.moonshineSDKVersion)")
    }
    return parts.joined(separator: " · ")
  }

  var whisperSubtitle: String {
    installedWhisperName.map { "\($0) · lokal" } ?? LocalASRSettingsCopy.whisperMissing
  }

  /// The one detail line under a row; nil when there is nothing to say (ready, trusted final).
  /// "bereit" only ever comes from the backend's `.ready`, never from OS support alone.
  func statusLine(for model: LocalASRModelDescriptor) -> String? {
    let isApple = model.kind == .osManaged
    let line: String
    switch status(of: model) {
    case .checking: return "prüfe …"
    case .preparing: return nil
    case .ready(let trusted):
      return trusted
        ? nil : "live-text dient hier nur zur anzeige — rede transkribiert danach noch einmal."
    case .needsDownload:
      line =
        isApple
        ? "sprachdaten fehlen — „vorbereiten“ lässt macOS sie laden."
        : "noch nicht geladen — startet erst nach „laden“."
    case .notVerified:
      line =
        (isApple ? "sprachdaten da" : "dateien da") + ", noch nicht geprüft — „prüfen“ lädt nichts."
    case .unavailable(let reason):
      switch reason {
      case .macOSTooOld(let required): line = "braucht macOS \(required) oder neuer."
      case .languageNotSupported:
        line = "nur für Deutsch — die transkriptionssprache steht auf „\(asrLanguage)“."
      case .notSupportedHere: line = "auf diesem Mac nicht verfügbar."
      }
    }
    guard isSelected(model) else { return line }
    let stand =
      installedWhisperName != nil
      ? "stattdessen nutzt rede Whisper."
      : "ohne geladenes Whisper-Modell kann rede dann nicht transkribieren."
    return "\(line) \(stand)"
  }

  func progressLine(_ work: LocalASREngineStatus.Preparation, model: LocalASRModelDescriptor)
    -> String
  {
    if !work.isDownloading { return "wird geprüft …" }
    guard let fraction = work.fraction else {
      return "macOS lädt die sprachdaten … das kann einige minuten dauern."
    }
    if fraction >= 1 { return "wird geprüft …" }
    let received = Int((Double(work.receivedBytes) / 1_000_000).rounded())
    return "\(received) von \(LocalASRSettingsCopy.megabytes(model.downloadBytes))"
  }

  /// The trash really is a trash: the manager moves the files there, so nothing is "freed" yet.
  func removalMessage(for model: LocalASRModelDescriptor) -> String {
    var text =
      "legt die modelldateien (\(LocalASRSettingsCopy.megabytes(model.downloadBytes))) in den "
      + "papierkorb. der speicher wird erst frei, wenn du ihn leerst. du kannst das modell später "
      + "neu laden."
    if isSelected(model) { text += " die auswahl springt dann zurück auf Whisper." }
    return text
  }

  // MARK: - Live

  var liveLine: String {
    let name = selection.flatMap(LocalASRCatalog.model(for:)).map(shortName(for:)) ?? ""
    switch liveStatus {
    case .noEngineSelected:
      return "wähle oben Apple Speech oder Moonshine — Whisper kann nicht live."
    case .unknownEngine:
      return "diese version kennt die gespeicherte engine nicht — wähle oben eine."
    case .checking: return "prüfe die engine …"
    case .preparing: return "die engine wird gerade vorbereitet."
    case .ready(let trusted):
      let base =
        localLiveEnabled
        ? "an — der text erscheint schon beim sprechen in der pille."
        : "bereit — schalte ein, dann erscheint der text schon beim sprechen in der pille."
      return trusted ? base : "\(base) rede transkribiert danach trotzdem noch einmal."
    case .blocked(let reason):
      switch reason {
      case .featureOff: return "live-text lokal ist aus."
      case .remoteBackend: return "gilt nur für lokale transkription."
      case .engineNotInstalled: return "\(name) ist noch nicht geladen — lade die dateien oben."
      case .notVerified: return "\(name) ist noch nicht geprüft — tippe oben auf „prüfen“."
      case .unsupported: return "\(name) ist hier nicht verfügbar."
      case .noMicrophone: return "braucht zugriff aufs mikrofon."
      }
    }
  }

  var liveTone: LocalASRTone {
    switch liveStatus {
    case .ready: return .ready
    case .checking: return .neutral
    case .preparing, .blocked(.engineNotInstalled): return .download
    case .noEngineSelected, .unknownEngine, .blocked: return .attention
    }
  }
}
