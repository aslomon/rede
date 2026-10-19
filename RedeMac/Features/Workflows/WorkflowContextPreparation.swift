import Foundation

@MainActor
protocol WorkflowContextReporting: AnyObject {
  var onContextCoverage: ((ContextCoverage) -> Void)? { get set }
}

enum WorkflowContextPreparation {
  static func budget(
    provider: any RewriteProvider, config: RewriteConfig, dictatedText: String, localLimit: Int
  ) -> RewriteContextBudget {
    guard provider is LlamaCppRewriteProvider || config.rewriteBackend == .local else {
      return .cloud()
    }
    return .local(
      contextTokenLimit: localLimit,
      reservedOutputTokens: LlamaCppServerClient.maxCompletionTokens(for: dictatedText))
  }

  static func validate(_ text: String, duration: TimeInterval) throws {
    if TranscriptionQualityService.isLikelyArtifact(text, recordingDuration: duration) {
      throw WorkflowProcessingError.noSpeech
    }
  }
}
