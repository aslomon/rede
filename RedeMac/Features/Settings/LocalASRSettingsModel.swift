import Foundation

/// Where one local ASR engine stands. Derived only from the manager's maps: nothing in here
/// decides what rede may download or send, and no case is claimed beyond what the backend reported.
enum LocalASREngineStatus: Equatable {
  struct Preparation: Equatable {
    /// nil = no size is known (Apple's OS-managed assets), so the view shows an indeterminate bar.
    var fraction: Double?
    var receivedBytes: Int64
    var totalBytes: Int64
    /// False when the run only verifies files that are already on disk (nothing is fetched).
    var isDownloading: Bool
  }

  enum Unavailable: Equatable {
    case macOSTooOld(required: Int)
    case languageNotSupported
    case notSupportedHere
  }

  /// No readiness read has landed yet. The manager answers `.unavailable` for an engine it has not
  /// looked at, so "not checked" needs its own case or the card would flash a false "nicht verfügbar".
  case checking
  case ready(finalTextTrusted: Bool)
  case needsDownload
  case notVerified
  case unavailable(Unavailable)
  case preparing(Preparation)
}

/// What the local live switch would do right now. Never hides the switch: it explains the blocker.
enum LocalASRLiveStatus: Equatable {
  /// Whisper (nil selection) cannot stream, so live needs one of the two new engines.
  case noEngineSelected
  /// A stored selection this build does not know. Never mapped onto another engine.
  case unknownEngine
  case checking
  case preparing
  case ready(finalTextTrusted: Bool)
  case blocked(LocalLiveAvailability.Reason)
}

enum LocalASRHeaderStatus: Equatable {
  case whisper(installed: Bool)
  case engine(LocalASREngineStatus)
  case unknownEngine
}

/// Pure presentation + edit logic for the "lokale spracherkennung" card (Modelle tab). No view code.
/// Every edit returns new settings and touches only its own field: choosing an engine never starts
/// a download and never rewrites the stored Whisper id. German copy: `LocalASRSettingsCopy.swift`.
struct LocalASRSettingsModel {
  enum PrimaryAction: Equatable { case download, prepare, verify, cancel }

  let settings: AppSettings
  /// `LocalASRManager.readiness`, keyed by engine id.
  let readiness: [String: LocalASRReadiness]
  /// `LocalASRManager.progress`, keyed by engine id; an entry means an explicit preparation runs.
  let progress: [String: LocalASRDownloadProgress]
  /// The configured transcription language. Blank falls back to German.
  let language: String
  let microphoneAuthorized: Bool
  /// Display name of the installed legacy Whisper model, nil when none is installed.
  let installedWhisperName: String?
  let osMajorVersion: Int

  init(
    settings: AppSettings,
    readiness: [String: LocalASRReadiness],
    progress: [String: LocalASRDownloadProgress],
    language: String,
    microphoneAuthorized: Bool,
    installedWhisperName: String?,
    osMajorVersion: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
  ) {
    self.settings = settings
    self.readiness = readiness
    self.progress = progress
    self.language = language
    self.microphoneAuthorized = microphoneAuthorized
    self.installedWhisperName = installedWhisperName
    self.osMajorVersion = osMajorVersion
  }

  // MARK: - Selection

  var descriptors: [LocalASRModelDescriptor] { LocalASRCatalog.models }
  var selection: LocalASRSelection? { settings.selectedLocalASR }
  /// nil selection = the existing Whisper path. The Whisper picker is "active" only then.
  var usesWhisper: Bool { selection == nil }
  var localLiveEnabled: Bool { settings.localLiveEnabled }

  func isSelected(_ model: LocalASRModelDescriptor) -> Bool { selection == model.selection }

  /// The language handed to the manager. Same rule everywhere the card talks to it.
  var asrLanguage: String { Self.asrLanguage(language) }

  static func asrLanguage(_ configured: String) -> String {
    let trimmed = configured.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? "de" : trimmed
  }

  // MARK: - Engine state

  func status(of model: LocalASRModelDescriptor) -> LocalASREngineStatus {
    let known = readiness[model.id]
    if let running = progress[model.id] {
      let downloading = known?.state != .notVerified
      let determinate = downloading && model.downloadBytes > 0 && running.totalBytes > 0
      return .preparing(
        .init(
          fraction: determinate ? min(max(running.fraction, 0), 1) : nil,
          receivedBytes: running.receivedBytes, totalBytes: running.totalBytes,
          isDownloading: downloading))
    }
    guard let known else { return .checking }
    switch known.state {
    case .ready: return .ready(finalTextTrusted: known.finalTextTrusted)
    case .needsDownload: return .needsDownload
    case .notVerified: return .notVerified
    case .unavailable: return .unavailable(unavailableReason(for: model))
    }
  }

  var isPreparingAny: Bool { descriptors.contains { progress[$0.id] != nil } }

  var headerStatus: LocalASRHeaderStatus {
    guard let selection else { return .whisper(installed: installedWhisperName != nil) }
    guard let model = LocalASRCatalog.model(for: selection) else { return .unknownEngine }
    return .engine(status(of: model))
  }

  private func unavailableReason(for model: LocalASRModelDescriptor)
    -> LocalASREngineStatus.Unavailable
  {
    if osMajorVersion < model.minimumMacOS { return .macOSTooOld(required: model.minimumMacOS) }
    if !model.languages.isEmpty, !model.languages.contains(languageCode) {
      return .languageNotSupported
    }
    return .notSupportedHere
  }

  /// "de-DE" → "de", the same split the Moonshine engine applies.
  private var languageCode: String {
    asrLanguage.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first
      .map(String.init) ?? "de"
  }

  // MARK: - Row decisions

  /// Any engine this Mac can run may be chosen, ready or not: choosing is only a stored preference
  /// and the card says what is still missing. Engines that cannot run here are not offered.
  func canSelect(_ model: LocalASRModelDescriptor) -> Bool {
    if isSelected(model) { return false }
    switch status(of: model) {
    case .checking, .unavailable: return false
    case .ready, .needsDownload, .notVerified, .preparing: return true
    }
  }

  func primaryAction(for model: LocalASRModelDescriptor) -> PrimaryAction? {
    switch status(of: model) {
    case .needsDownload: return model.kind == .downloaded ? .download : .prepare
    case .notVerified: return .verify
    case .preparing: return .cancel
    case .checking, .ready, .unavailable: return nil
    }
  }

  /// Only downloaded engines can be removed, and the manager refuses while a preparation runs.
  /// Apple's OS-managed assets are never offered for removal.
  func canRemove(_ model: LocalASRModelDescriptor) -> Bool {
    guard model.kind == .downloaded else { return false }
    switch status(of: model) {
    case .ready, .notVerified: return true
    case .checking, .needsDownload, .unavailable, .preparing: return false
    }
  }

  // MARK: - Local live

  /// What the switch would do. Resolved as if the switch were on and the backend local, so a
  /// disabled switch still explains what is missing instead of hiding the option. There is no
  /// secure-local branch on purpose: local live is allowed in both privacy modes.
  var liveStatus: LocalASRLiveStatus {
    guard let selection else { return .noEngineSelected }
    guard LocalASRCatalog.model(for: selection) != nil else { return .unknownEngine }
    if progress[selection.engineID] != nil { return .preparing }
    guard let known = readiness[selection.engineID] else { return .checking }
    switch LocalLiveAvailability.resolve(
      featureEnabled: true, backendIsLocal: true, readiness: known,
      microphoneAuthorized: microphoneAuthorized)
    {
    case .available: return .ready(finalTextTrusted: known.finalTextTrusted)
    case .unavailable(let reason): return .blocked(reason)
    }
  }

  // MARK: - Edits

  /// Choosing an engine changes this one field. No download, no Whisper id rewrite, no live change.
  static func selecting(_ selection: LocalASRSelection?, in settings: AppSettings) -> AppSettings {
    var updated = settings
    updated.selectedLocalASR = selection
    return updated
  }

  /// "nutzen" on a Whisper model is an explicit choice of the Whisper path with that model.
  static func choosingWhisperModel(_ modelID: String, in settings: AppSettings) -> AppSettings {
    var updated = settings
    updated.selectedLocalTranscriptionModelName = modelID
    updated.selectedLocalASR = nil
    return updated
  }

  static func settingLocalLive(_ enabled: Bool, in settings: AppSettings) -> AppSettings {
    var updated = settings
    updated.localLiveEnabled = enabled
    return updated
  }
}
