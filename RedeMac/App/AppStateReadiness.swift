import Foundation

struct MainPageReadinessIssue: Identifiable, Equatable {
  let id: String
  let message: String
}

/// One enabled mode as the setup recap shows it: ready, or exactly what is missing.
struct ModeReadinessRow: Identifiable, Equatable {
  let id: ModeConfig.ID
  let name: String
  let isReady: Bool
  let detail: String
}

@MainActor
extension AppState {
  /// Per-mode readiness for the wizard recap, from the same checks as the popover banner — so the
  /// recap, the gate and the banner cannot disagree. The detail names what is missing, never a
  /// double negative.
  var modeReadinessRows: [ModeReadinessRow] {
    mainMenuModeConfigs.filter(\.isEnabled).map { config in
      var missing: [String] = []
      switch resolvedTranscriptionBackend(for: config) {
      case .local:
        if !localTranscriptionReady { missing.append("lokale spracherkennung fehlt") }
      case .remote:
        if !hasOpenAIKey { missing.append("OpenAI-Key fehlt") }
      }
      switch config.slot {
      case .transcription, .localTranscription:
        break
      case .textImprover, .dampfAblassen, .emojiText, .englishTranslation:
        switch resolvedRewriteBackend(for: config) {
        case .local:
          if !selectedLocalLLMIsReady { missing.append("lokales sprachmodell fehlt") }
        case .openai:
          if !hasOpenAIKey, !missing.contains("OpenAI-Key fehlt") { missing.append("OpenAI-Key fehlt") }
        }
      }
      return ModeReadinessRow(
        id: config.id, name: displayName(for: config), isReady: missing.isEmpty,
        detail: missing.isEmpty ? "bereit" : missing.joined(separator: " · "))
    }
  }

  var mainPageReadinessIssues: [MainPageReadinessIssue] {
    var localWhisperModes: [String] = []
    var localLLMModes: [String] = []
    var openAIModes: [String] = []

    for config in mainMenuModeConfigs where config.isEnabled {
      let modeName = displayName(for: config)
      collectTranscriptionReadiness(
        for: config,
        modeName: modeName,
        localWhisperModes: &localWhisperModes,
        openAIModes: &openAIModes
      )
      collectRewriteReadiness(
        for: config,
        modeName: modeName,
        localLLMModes: &localLLMModes,
        openAIModes: &openAIModes
      )
    }

    var issues: [MainPageReadinessIssue] = []
    if !localWhisperModes.isEmpty {
      issues.append(
        MainPageReadinessIssue(
          id: appSettings.selectedLocalASR == nil ? "local-whisper" : "local-asr",
          message: "\(Self.readinessModeList(localWhisperModes)): \(localTranscriptionSubtitle)"
        ))
    }
    if !localLLMModes.isEmpty {
      issues.append(
        MainPageReadinessIssue(
          id: "local-llm",
          message:
            "\(Self.readinessModeList(localLLMModes)) nutzt ein lokales sprachmodell, aber \(localLLMReadinessClause)"
        ))
    }
    if !openAIModes.isEmpty {
      issues.append(
        MainPageReadinessIssue(
          id: "openai-key",
          message:
            "\(Self.readinessModeList(openAIModes)) nutzt OpenAI, aber der API-Key fehlt."
        ))
    }
    return issues
  }

  private func collectTranscriptionReadiness(
    for config: ModeConfig,
    modeName: String,
    localWhisperModes: inout [String],
    openAIModes: inout [String]
  ) {
    switch resolvedTranscriptionBackend(for: config) {
    case .local:
      if !localTranscriptionReady { localWhisperModes.append(modeName) }
    case .remote:
      if !hasOpenAIKey { openAIModes.append(modeName) }
    }
  }

  private func collectRewriteReadiness(
    for config: ModeConfig,
    modeName: String,
    localLLMModes: inout [String],
    openAIModes: inout [String]
  ) {
    switch config.slot {
    case .transcription, .localTranscription:
      return
    case .textImprover, .dampfAblassen, .emojiText, .englishTranslation:
      switch resolvedRewriteBackend(for: config) {
      case .local:
        if !selectedLocalLLMIsReady {
          localLLMModes.append(modeName)
        }
      case .openai:
        if !hasOpenAIKey {
          openAIModes.append(modeName)
        }
      }
    }
  }

  private var selectedLocalLLMIsReady: Bool {
    let selection = appSettings.selectedLocalLLM
    return selection.isConfigured
      && selection.runtime == .llamaCpp
      && localModelManager.isLlamaCppInstalled(selection.modelID)
  }

  /// What is missing, as the rest of the sentence: no model chosen yet, or the chosen one is not
  /// loaded. Never „kein Modell ist nicht geladen“.
  var localLLMReadinessClause: String {
    let selection = appSettings.selectedLocalLLM
    guard selection.isConfigured else { return "es ist noch keins gewählt." }
    let name: String
    if let installed = localModelManager.installedLlamaCppModel(for: selection.modelID) {
      name = installed.displayName
    } else if let catalogModel = LlamaCppModelCatalog.model(for: selection.modelID) {
      name = catalogModel.displayName
    } else {
      name = selection.modelID
    }
    return "„\(name)“ ist nicht geladen."
  }

  private static func readinessModeList(_ names: [String]) -> String {
    let uniqueNames = names.reduce(into: [String]()) { result, name in
      guard !result.contains(name) else { return }
      result.append(name)
    }
    switch uniqueNames.count {
    case 0:
      return "dieser modus"
    case 1:
      return uniqueNames[0]
    case 2:
      return "\(uniqueNames[0]) und \(uniqueNames[1])"
    default:
      return "\(uniqueNames[0]), \(uniqueNames[1]) + \(uniqueNames.count - 2) weitere"
    }
  }
}
