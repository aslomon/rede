import Foundation

typealias LocalModelDownloader = @Sendable (
  _ modelName: String, _ progress: @escaping @Sendable (Double) -> Void
) async throws -> URL

extension AppState {
  /// The route consumed by every workflow factory, including the retained legacy dictation slot.
  func resolvedTranscriptionBackend(for config: ModeConfig) -> TranscriptionBackend {
    rewriteTranscriptionBackend
  }

  var transcriptionBackendReady: Bool {
    appSettings.secureLocalModeEnabled ? localTranscriptionReady : hasOpenAIKey
  }

  var localTranscriptionReady: Bool {
    guard appSettings.secureLocalModeEnabled else { return false }
    return LocalTranscriptionReadiness.canTranscribe(selection: appSettings.selectedLocalASR,
      readiness: localASRManager.state(for: appSettings.selectedLocalASR),
      whisperInstalled: selectedLocalModelIsInstalled)
  }

  var localTranscriptionSubtitle: String {
    if let selection = appSettings.selectedLocalASR,
      let descriptor = LocalASRCatalog.model(for: selection) {
      let state = localASRManager.state(for: selection)
      if state.canTranscribe || state.state == .notVerified { return "lokal: \(descriptor.displayName)." }
      if !selectedLocalModelIsInstalled {
        let failure: LocalASRFailure = state.state == .needsDownload ? .assetsMissing : .unsupported
        return "\(descriptor.displayName): \(LocalASRWorkflowFailure.message(failure))"
      }
    }
    return selectedLocalModelIsInstalled
      ? "lokal: \(selectedLocalModelDisplayName)." : "lokales WhisperKit-Modell fehlt."
  }
}
