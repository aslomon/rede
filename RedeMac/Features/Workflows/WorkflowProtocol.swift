import Foundation

// MARK: - Workflow Types

enum WorkflowType: String, CaseIterable, Identifiable, Codable {
  case transcription
  case localTranscription
  case textImprover
  case dampfAblassen
  case emojiText
  case englishTranslation

  var id: String { rawValue }

  static var mainMenuCases: [WorkflowType] {
    allCases.filter { $0 != .localTranscription }
  }

  var displayName: String {
    switch self {
    case .transcription: return "rede"
    case .localTranscription: return "rede"
    case .textImprover: return "rede+"
    case .dampfAblassen: return "rede $%&!"
    case .emojiText: return "rede :)"
    case .englishTranslation: return "Englisch"
    }
  }

  var icon: String {
    if self == .localTranscription { return "lock.shield" }
    return ModeTemplate.allCases.first { $0.slot == self }?.icon ?? "mic"
  }

  var subtitle: String {
    switch self {
    case .transcription: return "sprache rein. text raus."
    case .localTranscription: return "sprache rein. text raus."
    case .textImprover: return "geschrieben sprechen."
    case .dampfAblassen: return "frust rein. entspannt raus."
    case .emojiText: return "text rein. emojis dazu."
    case .englishTranslation: return "übersetzt dein diktat ins Englische."
    }
  }

  var hotkeyLabel: String {
    switch self {
    case .transcription: return "fn + Shift"
    case .localTranscription: return "fn + Shift + Ctrl"
    case .textImprover: return "fn + Control"
    case .dampfAblassen: return "fn + Option"
    case .emojiText: return "fn + Cmd"
    case .englishTranslation: return "nicht gesetzt"
    }
  }

  var accentColor: String {
    switch self {
    case .transcription: return "blue"
    case .localTranscription: return "green"
    case .textImprover: return "purple"
    case .dampfAblassen: return "orange"
    case .emojiText: return "cyan"
    case .englishTranslation: return "purple"
    }
  }
}

// MARK: - Workflow State

enum WorkflowPhase: Equatable {
  case idle
  case running(String)
  case variantChoice([RewriteVariant])
  case done(String)
  case error(String)

  var isActive: Bool {
    switch self {
    case .idle: return false
    default: return true
    }
  }

  var blocksNewWorkflowStart: Bool {
    switch self {
    case .running, .variantChoice: return true
    case .idle, .done, .error: return false
    }
  }
}

struct RewriteVariant: Codable, Identifiable, Sendable, Equatable {
  let id: UUID
  let title: String
  let text: String

  init(id: UUID = UUID(), title: String, text: String) {
    self.id = id
    self.title = title
    self.text = text
  }
}

struct PendingRewriteVariants: Identifiable, Sendable, Equatable {
  let id: UUID
  let mode: WorkflowType
  let rawTranscript: String
  let variants: [RewriteVariant]
  let backend: TranscriptionBackend
  let durationSec: Double
  let date: Date

  init(
    id: UUID = UUID(),
    mode: WorkflowType,
    rawTranscript: String,
    variants: [RewriteVariant],
    backend: TranscriptionBackend,
    durationSec: Double,
    date: Date = Date()
  ) {
    self.id = id
    self.mode = mode
    self.rawTranscript = rawTranscript
    self.variants = variants
    self.backend = backend
    self.durationSec = durationSec
    self.date = date
  }
}

enum WorkflowLaunchSource: Equatable {
  case manual
  case hotkeyBackground

  var presentsWorkflowPage: Bool {
    switch self {
    case .manual:
      return true
    case .hotkeyBackground:
      return false
    }
  }
}

typealias WorkflowOutputHandler = @MainActor (String) -> Void
typealias WorkflowPhaseChangeHandler = @MainActor (WorkflowPhase) -> Void

/// Emitted once per rewrite run with the fallback note (B6): `nil` when the chosen model ran, or a
/// short German hint when the provider fell back to a different model. Only rewrite workflows fire.
typealias WorkflowRewriteFallbackHandler = @MainActor (String?) -> Void

// MARK: - Archive run record (Phase 4)

/// A single completed run, emitted right before `onOutput`. Text-only — never audio.
/// Optional style correction affects only the final text.
struct ArchiveRunRecord: Sendable {
  let mode: WorkflowType
  let modeID: ModeConfig.ID?
  let modeName: String?
  let rawTranscript: String
  let finalText: String
  let backend: TranscriptionBackend
  let durationSec: Double
  let date: Date

  init(
    mode: WorkflowType,
    modeID: ModeConfig.ID? = nil,
    modeName: String? = nil,
    rawTranscript: String,
    finalText: String,
    backend: TranscriptionBackend,
    durationSec: Double,
    date: Date = Date()
  ) {
    self.mode = mode
    self.modeID = modeID
    self.modeName = modeName
    self.rawTranscript = rawTranscript
    self.finalText = finalText
    self.backend = backend
    self.durationSec = durationSec
    self.date = date
  }

  func withModeMetadata(id: ModeConfig.ID?, name: String?) -> ArchiveRunRecord {
    ArchiveRunRecord(
      mode: mode,
      modeID: id,
      modeName: name,
      rawTranscript: rawTranscript,
      finalText: finalText,
      backend: backend,
      durationSec: durationSec,
      date: date
    )
  }
}

/// Invoked once per completed run, right before `onOutput`. Wired unconditionally: the handler
/// keeps the RAM-only recents buffer (always) and gates DISK archiving on the archive setting —
/// archive disabled == zero disk I/O.
typealias WorkflowRunHandler = @MainActor (ArchiveRunRecord) -> Void
typealias WorkflowVariantChoiceHandler = @MainActor (PendingRewriteVariants) -> Void

// MARK: - Workflow Protocol

@MainActor
protocol Workflow: AnyObject, Observable {
  var type: WorkflowType { get }
  var phase: WorkflowPhase { get set }
  var isRecording: Bool { get }
  /// Live microphone level (0...1) while recording. Drives the menu-bar waveform and the
  /// floating recording pill. All concrete workflows already expose this via their recorder.
  var audioLevel: Float { get }
  /// True when the just-finished run's recording hit the safety cap (`AudioRecorder.maxRecordingDuration`)
  /// and was auto-stopped — the tail was not captured. Lets the result view note the truncation
  /// honestly. Stays true through `.done` (the recorder resets it on the next `start()`).
  var didTruncateAtMaxDuration: Bool { get }
  var onOutput: WorkflowOutputHandler? { get set }
  var onPhaseChange: WorkflowPhaseChangeHandler? { get set }
  /// Emitted with raw+final+mode right before `onOutput`. Wired unconditionally; the handler
  /// decides RAM buffer (always) vs disk archive (only while archiving is enabled).
  var onRun: WorkflowRunHandler? { get set }
  /// Live transcript while speaking (display only, never typed anywhere). Nil unless live
  /// transcription is active for this run; the default keeps every other workflow unchanged.
  var liveTranscript: LiveTranscriptSnapshot? { get }
  /// What the live part of the pill is doing (connecting, streaming, failed). Nil when not live.
  var liveDisplayState: LiveDisplayState? { get }

  func start()
  func stop()
  func reset()
}

extension Workflow {
  var liveTranscript: LiveTranscriptSnapshot? { nil }
  var liveDisplayState: LiveDisplayState? { nil }

  func fail(_ message: String) {
    reset()
    phase = .error(message)
  }
}

// MARK: - App Settings

struct AppSettings: Codable, Sendable {
  /// Default cap (minutes) for a single dictation. Generous so 10-minute dictations just work; the
  /// cap only guards against a forgotten/runaway recording, not a feature limit. Even at this length
  /// the 16 kHz mono AAC stays well under whisper-1's 25 MB online cap.
  static let defaultMaxDictationMinutes = 30

  var hotkeyMode: HotkeyMode = .hold
  var hotkeys: [String: HotkeyConfig] = [:]
  var hasSeenOnboarding: Bool = false
  /// Stable local identity used as writing perspective in rewrite prompts and as a vocabulary hint.
  var userDisplayName: String = ""
  /// Set true only when the user clicks "Fertig" in the first-run onboarding wizard. Distinct from
  /// `hasSeenOnboarding`: gates the launch auto-open so closing the window early (without "Fertig")
  /// keeps it re-opening next launch until the wizard is actually completed.
  var hasCompletedOnboarding: Bool = false
  var secureLocalModeEnabled: Bool = true
  var selectedLocalTranscriptionModelName: String = LocalTranscriptionService
    .recommendedFastModelName
  var hasAutoSelectedFastLocalModel: Bool = false
  var selectedLocalASR: LocalASRSelection? = nil
  var localLiveEnabled: Bool = false
  var appleMailConnectorEnabled = false
  var mailThreadMemoryEnabled = false
  var mailReferenceFetchEnabled = false
  /// The selected local rewrite runtime and model. `.local` workflow backends route through this
  /// runtime-neutral selection. New installs prefer the bundled llama.cpp path, with no model
  /// pre-selected until a GGUF is installed.
  var selectedLocalLLM: LocalLLMSelection = LocalLLMSelection()
  /// Legacy Ollama model tag. Kept for settings migration and older UI state; new local runtime
  /// routing uses `selectedLocalLLM`.
  var selectedLocalLLMModelName: String = ""
  /// Per-slot configurable mode settings, keyed by `WorkflowType.rawValue`.
  /// Stored as a String-keyed dictionary so JSONEncoder writes a keyed object (not an array).
  /// Newer settings may also contain user-created mode IDs; legacy slot keys remain valid.
  var modes: [String: ModeConfig] = [:]
  /// Stable display order for `modes`. Missing/empty on legacy installs means "use the curated
  /// default slot order"; dynamic modes append their IDs here.
  var modeOrder: [String] = []
  var didMigrateToModeConfigs: Bool = false
  var modesSchemaVersion: Int = 1
  /// Phase 4a: persist text-only transcription history. Opt-in, default OFF.
  var archiveEnabled: Bool = false
  /// Independent opt-in. Never enables history or any other memory feature.
  var useWritingStyle = false
  /// Phase 4b: inject the confirmed Memory block into rewrite prompts (global master).
  /// Per-mode `RewriteConfig.useMemoryContext` must ALSO be on. Default OFF.
  var memoryContextEnabled: Bool = false
  /// MEM-2 (experimental): after rede pastes, re-read the field later via AX to learn from
  /// the user's manual corrections (before → after). PRIVACY-SENSITIVE → opt-in, default OFF,
  /// on-device only. A superset of the archive opt-in: only effective while `archiveEnabled`.
  var improvementDetectionEnabled: Bool = false
  /// Semantic E-Mail Memory: stores completed email rewrites with local embeddings for later
  /// retrieval. PRIVACY-SENSITIVE -> opt-in, default OFF, only effective while `archiveEnabled`.
  var semanticEmailMemoryEnabled: Bool = false
  var selectedEmbeddingModelName: String = LlamaCppEmbeddingProvider.defaultModelID
  /// Phase 1 (signing): set true once Accessibility trust was ever observed. Drives the
  /// stale-grant hint: if previously granted but now `AXIsProcessTrusted()` is false (e.g.
  /// after a rebuild changed the CDHash), macOS may still show rede enabled while not
  /// recognizing it. Persisted so the hint survives relaunches.
  var hadAccessibilityGrant: Bool = false
  /// On-device dictation dictionary: deterministic literal replacements applied to the cleaned
  /// transcript BEFORE rewrite/paste. Default empty (no-op).
  var dictationDictionary: DictationDictionary = DictationDictionary()
  /// On-device fuzzy correction of the user's KNOWN terms (Eigennamen + confirmed Memory terms):
  /// snaps a CLEAR near-miss spelling (e.g. "Rinert" → "Rinnert") to its canonical form. Default
  /// ON but conservative — it only fires for unambiguous near-misses and never corrupts unrelated
  /// words. Runs AFTER the dictation dictionary. With no terms it is a no-op (zero overhead).
  var fuzzyCorrectionEnabled: Bool = true
  /// Optional audio feedback (earcons) for start / done / error, so eyes-off background-hotkey
  /// dictation gives an audible cue. Default OFF — silent unless the user opts in.
  var soundFeedbackEnabled: Bool = false
  /// Safety cap (minutes) for a single dictation, synced to `AudioRecorder.maxRecordingDuration`.
  /// Default generous (`defaultMaxDictationMinutes`) so long dictations work; only guards runaway
  /// recordings. Clamped to a sane minimum when applied.
  var maxDictationMinutes: Int = AppSettings.defaultMaxDictationMinutes
  /// Opt-in: cut long speech pauses out of the finished recording (via `SilenceTrimmer`) before
  /// transcription — shorter audio = faster/cheaper online uploads. Default OFF (conservative:
  /// over-trimming could clip quiet word edges). On-device only; never sends audio anywhere new.
  var silenceTrimmingEnabled: Bool = false
  /// MEM-2b: keys (`from→to`, lowercased) of mined suggestions the user permanently dismissed, so a
  /// declined "Lern-Vorschlag" doesn't reappear on every relaunch. Persisted; default empty.
  var dismissedImprovementSuggestionKeys: [String] = []
  /// Opt-in live transcript: audio is streamed to OpenAI WHILE you speak and shown in the pill.
  /// Default OFF. Stays stored but inert while `secureLocalModeEnabled` is on.
  var liveTranscriptionEnabled: Bool = false
  /// Existing OpenAI Decisions opt-in.
  var purposeRoutingEnabled: Bool = false
  /// Independent opt-in so enabling local routing cannot grant future OpenAI access.
  var localPurposeRoutingEnabled: Bool = false
  var activePurposeRoutingEnabled: Bool {
    secureLocalModeEnabled ? localPurposeRoutingEnabled : purposeRoutingEnabled
  }
  /// Online Automatik may send bounded text from the focused field. Disclosed and
  /// switchable; it can only narrow what Automatik sends, never turn another privacy setting on.
  var purposeRoutingIncludesFieldText: Bool = true
  /// Model offers the user dismissed (e.g. the "Luna für Rewrite-Modi" hint), so they stay gone.
  var dismissedModelOffers: [String] = []
  /// Runtime-only marker, never encoded: true when this value was decoded from a stored document
  /// rather than created fresh. It lets the one-time mode migration tell an installation that
  /// already existed (keep its historical model defaults) from a brand-new one (recommended model).
  private(set) var wasDecodedFromStorage = false

  init(
    hotkeyMode: HotkeyMode = .hold,
    hotkeys: [String: HotkeyConfig] = [:],
    hasSeenOnboarding: Bool = false,
    userDisplayName: String = "",
    hasCompletedOnboarding: Bool = false,
    secureLocalModeEnabled: Bool = true,
    selectedLocalTranscriptionModelName: String = LocalTranscriptionService
      .recommendedFastModelName,
    hasAutoSelectedFastLocalModel: Bool = false,
    selectedLocalASR: LocalASRSelection? = nil,
    localLiveEnabled: Bool = false,
    selectedLocalLLM: LocalLLMSelection = LocalLLMSelection(),
    selectedLocalLLMModelName: String = "",
    archiveEnabled: Bool = false,
    useWritingStyle: Bool = false,
    memoryContextEnabled: Bool = false,
    improvementDetectionEnabled: Bool = false,
    semanticEmailMemoryEnabled: Bool = false,
    selectedEmbeddingModelName: String = LlamaCppEmbeddingProvider.defaultModelID,
    hadAccessibilityGrant: Bool = false,
    dictationDictionary: DictationDictionary = DictationDictionary(),
    fuzzyCorrectionEnabled: Bool = true,
    soundFeedbackEnabled: Bool = false,
    maxDictationMinutes: Int = AppSettings.defaultMaxDictationMinutes,
    silenceTrimmingEnabled: Bool = false,
    dismissedImprovementSuggestionKeys: [String] = [],
    liveTranscriptionEnabled: Bool = false,
    purposeRoutingEnabled: Bool = false,
    localPurposeRoutingEnabled: Bool = false,
    purposeRoutingIncludesFieldText: Bool = true,
    dismissedModelOffers: [String] = []
  ) {
    self.hotkeyMode = hotkeyMode
    self.hotkeys = hotkeys
    self.hasSeenOnboarding = hasSeenOnboarding
    self.userDisplayName = userDisplayName
    self.hasCompletedOnboarding = hasCompletedOnboarding
    self.secureLocalModeEnabled = secureLocalModeEnabled
    self.selectedLocalTranscriptionModelName = selectedLocalTranscriptionModelName
    self.hasAutoSelectedFastLocalModel = hasAutoSelectedFastLocalModel
    self.selectedLocalASR = selectedLocalASR
    self.localLiveEnabled = localLiveEnabled
    self.selectedLocalLLM = selectedLocalLLM
    self.selectedLocalLLMModelName = selectedLocalLLMModelName
    self.archiveEnabled = archiveEnabled
    self.useWritingStyle = useWritingStyle
    self.memoryContextEnabled = memoryContextEnabled
    self.improvementDetectionEnabled = improvementDetectionEnabled
    self.semanticEmailMemoryEnabled = semanticEmailMemoryEnabled
    self.selectedEmbeddingModelName = selectedEmbeddingModelName
    self.hadAccessibilityGrant = hadAccessibilityGrant
    self.dictationDictionary = dictationDictionary
    self.fuzzyCorrectionEnabled = fuzzyCorrectionEnabled
    self.soundFeedbackEnabled = soundFeedbackEnabled
    self.maxDictationMinutes = maxDictationMinutes
    self.silenceTrimmingEnabled = silenceTrimmingEnabled
    self.dismissedImprovementSuggestionKeys = dismissedImprovementSuggestionKeys
    self.liveTranscriptionEnabled = liveTranscriptionEnabled
    self.purposeRoutingEnabled = purposeRoutingEnabled
    self.localPurposeRoutingEnabled = localPurposeRoutingEnabled
    self.purposeRoutingIncludesFieldText = purposeRoutingIncludesFieldText
    self.dismissedModelOffers = dismissedModelOffers
  }

  enum CodingKeys: String, CodingKey {
    case hotkeyMode
    case hotkeys
    case hasSeenOnboarding
    case userDisplayName
    case hasCompletedOnboarding
    case secureLocalModeEnabled
    case selectedLocalTranscriptionModelName
    case hasAutoSelectedFastLocalModel
    case selectedLocalASR
    case appleMailConnectorEnabled, mailThreadMemoryEnabled, mailReferenceFetchEnabled
    case localLiveEnabled
    case selectedLocalLLM
    case selectedLocalLLMModelName
    case modes
    case modeOrder
    case didMigrateToModeConfigs
    case modesSchemaVersion
    case archiveEnabled, useWritingStyle
    case memoryContextEnabled
    case improvementDetectionEnabled
    case semanticEmailMemoryEnabled
    case selectedEmbeddingModelName
    case hadAccessibilityGrant
    case dictationDictionary
    case fuzzyCorrectionEnabled
    case soundFeedbackEnabled
    case maxDictationMinutes
    case silenceTrimmingEnabled
    case dismissedImprovementSuggestionKeys
    case liveTranscriptionEnabled
    case purposeRoutingEnabled
    case localPurposeRoutingEnabled
    case purposeRoutingIncludesFieldText
    case dismissedModelOffers
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    wasDecodedFromStorage = true
    appleMailConnectorEnabled = try container.decodeIfPresent(Bool.self, forKey: .appleMailConnectorEnabled) ?? false
    mailThreadMemoryEnabled = try container.decodeIfPresent(Bool.self, forKey: .mailThreadMemoryEnabled) ?? false
    mailReferenceFetchEnabled = try container.decodeIfPresent(Bool.self, forKey: .mailReferenceFetchEnabled) ?? false
    selectedLocalASR = try container.decodeIfPresent(LocalASRSelection.self, forKey: .selectedLocalASR)
    localLiveEnabled = try container.decodeIfPresent(Bool.self, forKey: .localLiveEnabled) ?? false
    hotkeyMode = try container.decodeIfPresent(HotkeyMode.self, forKey: .hotkeyMode) ?? .hold
    hotkeys = try container.decodeIfPresent([String: HotkeyConfig].self, forKey: .hotkeys) ?? [:]
    hasSeenOnboarding =
      try container.decodeIfPresent(Bool.self, forKey: .hasSeenOnboarding) ?? false
    userDisplayName =
      try container.decodeIfPresent(String.self, forKey: .userDisplayName) ?? ""
    hasCompletedOnboarding =
      try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
    secureLocalModeEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .secureLocalModeEnabled) ?? true
    selectedLocalTranscriptionModelName =
      try container.decodeIfPresent(
        String.self,
        forKey: .selectedLocalTranscriptionModelName
      ) ?? LocalTranscriptionService.recommendedFastModelName
    hasAutoSelectedFastLocalModel =
      try container.decodeIfPresent(
        Bool.self,
        forKey: .hasAutoSelectedFastLocalModel
      ) ?? false
    selectedLocalLLMModelName =
      try container.decodeIfPresent(
        String.self,
        forKey: .selectedLocalLLMModelName
      ) ?? ""
    // The stored selection is kept verbatim. Whether llama.cpp still knows the model (curated
    // catalog or an installed Hugging-Face/custom GGUF) is decided by `LocalLLMSelectionValidator`
    // in AppState, where the installed set is known — dropping non-catalog ids here discarded
    // installed Hugging-Face selections on every launch.
    selectedLocalLLM =
      try container.decodeIfPresent(LocalLLMSelection.self, forKey: .selectedLocalLLM)
      ?? LocalLLMSelection()
    modes = try container.decodeIfPresent([String: ModeConfig].self, forKey: .modes) ?? [:]
    modeOrder = try container.decodeIfPresent([String].self, forKey: .modeOrder) ?? []
    didMigrateToModeConfigs =
      try container.decodeIfPresent(Bool.self, forKey: .didMigrateToModeConfigs) ?? false
    modesSchemaVersion =
      try container.decodeIfPresent(Int.self, forKey: .modesSchemaVersion) ?? 1
    archiveEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .archiveEnabled) ?? false
    useWritingStyle = (try? container.decode(Bool.self, forKey: .useWritingStyle)) ?? false
    memoryContextEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .memoryContextEnabled) ?? false
    improvementDetectionEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .improvementDetectionEnabled) ?? false
    semanticEmailMemoryEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .semanticEmailMemoryEnabled) ?? false
    let decodedEmbeddingModel =
      try container.decodeIfPresent(String.self, forKey: .selectedEmbeddingModelName)
      ?? LlamaCppEmbeddingProvider.defaultModelID
    // Ollama has been removed: an old Ollama embedding tag (e.g. "nomic-embed-text") is not a
    // llama.cpp embedding model, so fall back to the default GGUF embedding model.
    selectedEmbeddingModelName =
      LlamaCppModelCatalog.embeddingModels.contains { $0.id == decodedEmbeddingModel }
      ? decodedEmbeddingModel : LlamaCppEmbeddingProvider.defaultModelID
    hadAccessibilityGrant =
      try container.decodeIfPresent(Bool.self, forKey: .hadAccessibilityGrant) ?? false
    dictationDictionary =
      try container.decodeIfPresent(DictationDictionary.self, forKey: .dictationDictionary)
      ?? DictationDictionary()
    // Missing key (older settings.json) → default ON. The corrector is conservative and a no-op
    // without terms, so defaulting ON for existing users is safe and matches the property default.
    fuzzyCorrectionEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .fuzzyCorrectionEnabled) ?? true
    soundFeedbackEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .soundFeedbackEnabled) ?? false
    // Missing key (older settings.json) → generous default so existing installs immediately gain
    // long-dictation support without re-configuring.
    maxDictationMinutes =
      try container.decodeIfPresent(Int.self, forKey: .maxDictationMinutes)
      ?? AppSettings.defaultMaxDictationMinutes
    silenceTrimmingEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .silenceTrimmingEnabled) ?? false
    dismissedImprovementSuggestionKeys =
      try container.decodeIfPresent([String].self, forKey: .dismissedImprovementSuggestionKeys)
      ?? []
    // Missing keys (settings written before live/Automatik existed) decode to the opt-in-off
    // defaults, so an upgrade can never enable a network feature.
    liveTranscriptionEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .liveTranscriptionEnabled) ?? false
    purposeRoutingEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .purposeRoutingEnabled) ?? false
    localPurposeRoutingEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .localPurposeRoutingEnabled) ?? false
    purposeRoutingIncludesFieldText =
      try container.decodeIfPresent(Bool.self, forKey: .purposeRoutingIncludesFieldText) ?? true
    dismissedModelOffers =
      try container.decodeIfPresent([String].self, forKey: .dismissedModelOffers) ?? []
  }
}

enum TranscriptionBackend: String, Codable, Sendable {
  case remote
  case local
}

// MARK: - Workflow Settings

struct TranscriptionSettings: Codable, Sendable {
  var language: String = "de"
}

struct DampfAblassenSettings: Codable, Sendable {
  var systemPrompt: String =
    "Du erhältst ein emotional gesprochenes Transkript. Erkenne zuerst das eigentliche Ziel, Anliegen und den wahren Frust der Person. Formuliere daraus eine klare, respektvolle und wirksame Nachricht, mit der die Person ihr Ziel eher erreicht. Bewahre relevante Fakten, konkrete Probleme, Grenzen, Erwartungen und die nötige Dringlichkeit. Entferne Beleidigungen, Drohungen, Sarkasmus, Unterstellungen und unnötige Eskalation. Wenn mehrere Vorwürfe genannt werden, verdichte sie auf die entscheidenden Kernpunkte. Der Ton soll ruhig, menschlich, bestimmt und lösungsorientiert sein. Gib NUR die fertige Nachricht zurück."
  var customName: String = ""
}

struct EmojiTextSettings: Codable, Sendable {
  var emojiDensity: EmojiDensity = .mittel
  var customName: String = ""

  enum EmojiDensity: String, Codable, Sendable, CaseIterable, Identifiable {
    case wenig
    case mittel
    case viel

    var id: String { rawValue }

    var displayName: String {
      switch self {
      case .wenig: return "wenig"
      case .mittel: return "mittel"
      case .viel: return "viel"
      }
    }
  }
}

struct TextImprovementSettings: Codable, Sendable {
  var systemPrompt: String = ""
  var customTerms: [String] = []
  var context: String = ""
  var tone: TextTone = .neutral
  var customName: String = ""

  enum TextTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case formal
    case neutral
    case casual

    var id: String { rawValue }

    var displayName: String {
      switch self {
      case .formal: return "formell"
      case .neutral: return "neutral"
      case .casual: return "locker"
      }
    }
  }
}
