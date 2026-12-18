import Foundation

struct TranslationSource {
  let text: String
  let duration: TimeInterval
  let mode: WorkflowType
  let backend: TranscriptionBackend

  /// Use the same model, authorization, fallback and variant delivery as the selected mode.
  func translate(
    using rewrite: RewriteConfig, provider: any RewriteProvider
  ) async throws -> WorkflowRewriteProcessingResult {
    try Task.checkCancellation()
    let prompt = EnglishTranslation.prompt(rewrite)
    let temperature = LLMService.defaultRewriteTemperature
    if rewrite.showTwoVariants, backend == .remote {
      return try await WorkflowRewriteVariantProcessor.resultWithConcurrentVariant(
        cleanedRawText: text, recordingDuration: duration, mode: mode, backend: backend,
        provider: provider, systemPrompt: prompt, temperature: temperature, rejectsNoSpeechSentinel: true)
    }
    let outcome = try await WorkflowRewriteVariantProcessor.firstRewrite(
      provider: provider, systemPrompt: prompt, userText: text, temperature: temperature,
      mode: mode, backend: backend)
    let translated = TranscriptionQualityService.cleanedTranscript(outcome.text)
    guard !translated.isEmpty, translated != "KEINE_AUFNAHME_ERKANNT" else {
      throw LLMError.noContent
    }
    return try await WorkflowRewriteVariantProcessor.resultWithOptionalVariant(
      firstText: translated, firstOutcome: outcome, cleanedRawText: text, recordingDuration: duration,
      mode: mode, backend: backend, rewrite: rewrite, provider: provider, systemPrompt: prompt,
      temperature: temperature, rejectsNoSpeechSentinel: true)
  }
}
