import Foundation

/// The ONE global processing choice (`AppSettings.secureLocalModeEnabled`) as the settings UI sees
/// it. Online: transcription, live text and rewriting all run through OpenAI. Local: local models
/// only. There is no mixed state, so every provider-specific control belongs to exactly one path and
/// is HIDDEN on the other — not disabled, not dimmed.
///
/// Hiding edits nothing: what the user stored for the hidden path (Apple Speech / Moonshine, local
/// live, OpenAI live, Automatik, model ids) stays untouched in `AppSettings` and applies again once
/// that path is chosen. Pure; the views only render it and hold no provider logic of their own.
enum ProcessingPath: Equatable {
  case online
  case local

  init(settings: AppSettings) {
    self = settings.secureLocalModeEnabled ? .local : .online
  }

  // MARK: - Modelle tab

  /// Every card the models surfaces can show. `ModelsHubView` renders them exhaustively; the popover
  /// `ModelsQuickView` shows one status row per card.
  enum ModelsCard: Hashable, CaseIterable {
    case processing
    /// OpenAI live text + Automatik.
    case onlineExtras
    case openAIKey
    case modelOffer
    /// Engine choice (Whisper / Apple Speech / Moonshine) + local live text.
    case localSpeech
    case whisper
    case localLanguageModel
  }

  /// The cards of this path, top to bottom. `.processing` is the provider switch itself.
  var modelsCards: [ModelsCard] {
    switch self {
    case .online: return [.processing, .onlineExtras, .openAIKey, .modelOffer]
    case .local: return [.processing, .localSpeech, .whisper, .localLanguageModel]
    }
  }

  // MARK: - Mode cards

  /// "zweck automatisch erkennen" sends dictated text to OpenAI, so it is an online-only choice.
  /// The mode's stored value stays stored while the switch is hidden.
  var showsAutomatikModeToggle: Bool { self == .online }

  // MARK: - Selector

  /// The switch is locked while a dictation records, transcribes, rewrites or waits for a version
  /// choice — the same phases that reject a second start. Finished (`done` / `error`) and idle runs
  /// leave it free, so the next idle choice just keeps every stored preference.
  static func selectorIsLocked(during phase: WorkflowPhase) -> Bool {
    phase.blocksNewWorkflowStart
  }

  static let selectorLockedHint = "wechsel möglich, sobald dein diktat fertig ist."

  // MARK: - Copy

  /// Data-flow caption under the „verarbeitung“ picker.
  func caption(in settings: AppSettings) -> String {
    switch self {
    case .online:
      return
        "transkription, live-text (wenn an) und umschreiben laufen über die OpenAI-API mit "
        + "deinem eigenen key. audio und text gehen online."
    case .local:
      return LocalASRSettingsCopy.secureLocalProcessing(
        usesWhisper: settings.selectedLocalASR == nil)
    }
  }

  /// One calm line when the OTHER path holds choices the user may look for. nil when nothing is
  /// stored there, so a fresh install shows no extra line.
  func storedChoicesNote(in settings: AppSettings) -> String? {
    switch self {
    case .online:
      guard settings.selectedLocalASR != nil || settings.localLiveEnabled else { return nil }
      return "gespeicherte lokale einstellungen (spracherkennung, live-text lokal) gelten nur bei "
        + "„lokal · sicher“."
    case .local:
      guard settings.liveTranscriptionEnabled || settings.purposeRoutingEnabled else { return nil }
      return "gespeicherte online-extras (live-text, automatik) gelten nur bei „online · OpenAI“."
    }
  }

  /// How the local dictation engine reads inside a sentence: Whisper, or "lokale spracherkennung"
  /// when Apple Speech / Moonshine is chosen.
  static func localSpeechName(in settings: AppSettings) -> String {
    settings.selectedLocalASR == nil ? "Whisper" : "lokale spracherkennung"
  }

  /// The „global: …“ line of a mode card. Names the engine that really runs; online says
  /// OpenAI, never a transcription model (the API default is not the UI's to name).
  func routeSummary(in settings: AppSettings) -> String {
    switch self {
    case .online: return "global: OpenAI-Transkription + OpenAI-Modell"
    case .local: return "global: \(Self.localSpeechName(in: settings)) + llama.cpp"
    }
  }

  /// The „datenfluss“ disclosure of a mode card.
  func routeDisclosure(in settings: AppSettings) -> String {
    switch self {
    case .online:
      return
        "globale verarbeitung steht auf online: transkription, live-text (wenn an) und umformung "
        + "laufen über die OpenAI-API."
    case .local:
      return
        "globale verarbeitung steht auf lokal: diktat läuft über "
        + "\(Self.localSpeechName(in: settings)) auf diesem Mac, umformung über llama.cpp."
    }
  }
}
