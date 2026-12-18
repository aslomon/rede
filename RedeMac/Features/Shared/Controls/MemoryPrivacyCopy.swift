import Foundation

/// German copy of the `gedächtnis & privatsphäre` surfaces that depends on the active processing
/// path or on a dependency between switches. Pure: the views render these strings and hold no
/// provider logic. Every sentence says only what the code does — local storage never implies that
/// retrieved context stays local during an online rewrite.
enum MemoryPrivacyCopy {
  // MARK: Memory master

  /// What the one master switch turns on, itemised, including the one-time model download.
  static let masterCaption =
    "ein schalter für: verlauf (text der letzten 90 tage, kein audio), wörter lernen, "
    + "schreibbeispiele aus deinen umschreib-modi (30 tage, höchstens 300) und einmalig das "
    + "embedding-modell (~146 MB, ohne deine inhalte). Apple Mail ist getrennt."

  /// What switching it off does — and what it does not.
  static let masterOffNote =
    "aus beendet lernen und schreibbeispiele. der verlauf und schon gespeicherte einträge bleiben, "
    + "bis du sie löschst."

  // MARK: Dependencies

  /// Permanent line under the verlauf switch: what pausing it pauses.
  static let archiveOffEffect = "aus pausiert lernen, schreibstil, schreibbeispiele und lern-vorschläge."

  /// Under the learning switch while the verlauf is off: the switch turns it on with itself.
  static let learningNeedsArchive = "braucht den verlauf und schaltet ihn mit ein."

  /// The stored learning choice is on but inert because the verlauf is off.
  static let learningPausedNote = "gespeichert an, pausiert: der verlauf ist aus."

  // MARK: Data flow per path

  static func archiveFlow(_ path: ProcessingPath) -> String {
    "liegt als text auf diesem Mac, kein audio. „neu umschreiben“ schickt den gespeicherten text an "
      + (path == .online ? "OpenAI." : "dein lokales sprachmodell.")
  }

  static func writingStyleLabel(_ settings: AppSettings) -> String {
    guard settings.useWritingStyle else { return "aus" }
    return settings.archiveEnabled ? "an" : "pausiert"
  }

  static func writingStyleFlow(_ path: ProcessingPath) -> String {
    switch path {
    case .online:
      return "wenn aktiv, erhält OpenAI den aktuellen text und stilhinweise, keine zusätzlichen beispieltexte. "
        + "bei Diktat kommt eine anfrage hinzu, für die kosten anfallen können."
    case .local:
      return "wenn aktiv, erhält dein lokales sprachmodell stilhinweise zum aktuellen text. "
        + "alles bleibt auf diesem Mac. rede lädt dafür kein modell herunter."
    }
  }

  static func memoryFlow(_ path: ProcessingPath) -> String {
    switch path {
    case .online:
      return "gespeichert wird lokal. ausgewählte begriffe und frühere schreibbeispiele können im "
        + "prompt an OpenAI gehen."
    case .local:
      return "gespeichert wird lokal. begriffe und schreibbeispiele gehen nur an das lokale "
        + "sprachmodell auf diesem Mac."
    }
  }

  static func mailFlow(_ path: ProcessingPath) -> String {
    switch path {
    case .online:
      return "gespeicherte threads fließen nur in e-mail-modi ein und können dort im prompt an "
        + "OpenAI gehen."
    case .local:
      return "gespeicherte threads fließen nur in e-mail-modi ein, an das lokale sprachmodell."
    }
  }

  static func fieldTextFlow(_ path: ProcessingPath) -> String {
    switch path {
    case .online: return "der gelesene text geht mit der anfrage an OpenAI."
    case .local: return "der gelesene text bleibt auf diesem Mac."
    }
  }

  /// Per-mode switch caption (`feldtext einbeziehen`).
  static func fieldTextModeLine(_ path: ProcessingPath) -> String {
    switch path {
    case .online: return "geht an OpenAI"
    case .local: return "bleibt auf diesem Mac"
    }
  }

  // MARK: Consent at the permission

  /// The accessibility right also lets rede read the field text — said at the permission, not only
  /// at the per-mode switch.
  static let accessibilityGranted =
    "direktes einfügen ist freigegeben und lässt rede den feldtext lesen, wenn ein modus "
    + "„feldtext einbeziehen“ nutzt."

  static let accessibilityMissing =
    "direktes einfügen ist noch nicht freigegeben. die freigabe lässt rede auch den feldtext "
    + "lesen, wenn ein modus „feldtext einbeziehen“ nutzt."

  // MARK: Logs and clearing

  static let appLogScope =
    "lokal, nur metadaten: in welchen apps du diktiert hast, mit app-name und fenstertitel — kein "
    + "diktierter text. wird nur mit dem verlauf geführt."

  static let learnLogScope =
    "lokal, wörtlich: eingefügter text und deine korrektur dazu, 30 tage oder 200 einträge. wird "
    + "nur geführt, solange lernen und verlauf an sind."

  static let learnLogOffNote =
    "lernen ist aus — es wird nichts neu protokolliert. schon gespeicherte einträge bleiben bis zum "
    + "ablauf und lassen sich hier löschen."

  static let clearArchiveMessage =
    "alle gespeicherten diktate werden von diesem Mac entfernt. app-protokoll, lern-protokoll, "
    + "gelernte begriffe, schreibbeispiele (E-Mail-Memory) und Mail bleiben unberührt. das lässt "
    + "sich nicht rückgängig machen."

  static let clearAppLogMessage =
    "das app-protokoll (app-name und fenstertitel) wird von diesem Mac entfernt. verlauf, "
    + "lern-protokoll, memory und Mail bleiben unberührt. das lässt sich nicht rückgängig machen."

  static let clearLearnLogMessage =
    "alle erkannten korrekturen (eingefügter text und deine änderung, wörtlich) werden von diesem "
    + "Mac entfernt. verlauf, app-protokoll, memory und Mail bleiben unberührt. das lässt sich nicht "
    + "rückgängig machen."

  static let deleteEntryMessage =
    "dieser eintrag wird aus dem verlauf entfernt. das lässt sich nicht rückgängig machen."
}

/// Effective field-context state for the read-only privacy overview.
enum FieldTextSummary: Equatable {
  case off
  case permissionMissing
  case enabled(count: Int)

  init(modes: [ModeConfig], accessibilityGranted: Bool) {
    let count = modes.filter { mode in
      mode.isEnabled && mode.kind.rewritesText && mode.rewrite.useAutomaticFieldContext
    }.count
    if count == 0 {
      self = .off
    } else {
      self = accessibilityGranted ? .enabled(count: count) : .permissionMissing
    }
  }

  var label: String {
    switch self {
    case .off: return "aus"
    case .permissionMissing: return "freigabe fehlt"
    case .enabled(let count): return count == 1 ? "1 modus" : "\(count) modi"
    }
  }

  func detail(for path: ProcessingPath) -> String {
    let instruction = "pro modus einstellbar (tab modi)."
    switch self {
    case .off: return instruction
    case .permissionMissing:
      return instruction + " dafür fehlt noch die freigabe „bedienungshilfen“ (tab app)."
    case .enabled:
      return instruction + " " + MemoryPrivacyCopy.fieldTextFlow(path)
    }
  }
}
