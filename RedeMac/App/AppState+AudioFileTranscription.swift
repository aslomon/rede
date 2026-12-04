import Foundation

extension AppState {
  /// Shared with the menu bar so a shortcut observes active settings and their live remote gate.
  static let shared = AppState()

  func transcribeAudioFile(_ source: AudioFileTranscription.Source) async throws -> String {
    let backend = rewriteTranscriptionBackend
    let language = transcriptionSettings.language
    let terms = effectiveCustomTerms
    let dictionary = appSettings.dictationDictionary
    let fuzzyTerms = effectiveFuzzyTerms
    let localModelName = selectedLocalModelName
    let localSelection = backend == .local ? appSettings.selectedLocalASR : nil
    let allowsRemote = remoteGate.allowsRemote
    return try await AudioFileTranscription.withPreparedAudio(
      source: source, enforceOnlineLimit: backend == .remote
    ) { prepared in
      let result = try await WorkflowTranscriptionProcessor.transcribeAndClean(
        originalAudioURL: prepared,
        mode: .transcription,
        backend: backend,
        vocabularyHints: terms,
        language: language,
        localModelName: localModelName,
        dictionary: dictionary,
        fuzzyTerms: fuzzyTerms,
        silenceTrimmingEnabled: false,
        isRemoteAllowed: allowsRemote,
        selectedLocalASR: localSelection)
      return result.cleanedText
    }
  }
}
