import Foundation

enum WorkflowRewriteVariantProcessor {
  static func firstRewrite(
    provider: any RewriteProvider,
    systemPrompt: PreparedRewritePrompt,
    userText: String,
    temperature: Double,
    mode: WorkflowType,
    backend: TranscriptionBackend
  ) async throws -> RewriteOutcome {
    let rewriteStartedAt = Date()
    let outcome = try await systemPrompt.rewrite(
      provider: provider,
      userText: userText,
      temperature: temperature
    )
    WorkflowLatencyDiagnostics.logStage(
      .rewrite,
      mode: mode,
      backend: backend,
      startedAt: rewriteStartedAt
    )
    return outcome
  }

  static func resultWithOptionalVariant(
    firstText: String,
    firstOutcome: RewriteOutcome,
    cleanedRawText: String,
    recordingDuration: TimeInterval,
    mode: WorkflowType,
    backend: TranscriptionBackend,
    rewrite: RewriteConfig,
    provider: any RewriteProvider,
    systemPrompt: PreparedRewritePrompt,
    temperature: Double,
    rejectsNoSpeechSentinel: Bool
  ) async throws -> WorkflowRewriteProcessingResult {
    if rewrite.showTwoVariants {
      do {
        let secondStartedAt = Date()
        let secondOutcome = try await systemPrompt.rewrite(
          provider: provider,
          userText: cleanedRawText,
          temperature: temperature,
          alternative: true
        )
        WorkflowLatencyDiagnostics.logStage(
          .secondVariant,
          mode: mode,
          backend: backend,
          startedAt: secondStartedAt
        )
        let cleanedSecond = TranscriptionQualityService.cleanedTranscript(secondOutcome.text)
        if rejectsNoSpeechSentinel, cleanedSecond == "KEINE_AUFNAHME_ERKANNT" {
          throw LLMError.noContent
        }
        let variants = RewriteVariantBuilder.uniqueVariants(
          first: firstText, second: cleanedSecond)
        guard variants.count > 1 else {
          throw LLMError.noContent
        }
        return .variants(
          PendingRewriteVariants(
            mode: mode,
            rawTranscript: cleanedRawText,
            variants: variants,
            backend: backend,
            durationSec: recordingDuration
          ),
          fallbackNote: RewriteVariantBuilder.fallbackNote(
            primary: firstOutcome, secondary: secondOutcome)
        )
      } catch {
        if WorkflowCancellation.isTerminal(error) { throw error }
        // One-variant fallback: keep the successful first rewrite and paste it normally.
      }
    }

    return .completed(
      rawTranscript: cleanedRawText,
      finalText: firstText,
      fallbackNote: RewriteModelRegistry.fallbackNote(
        requested: firstOutcome.requestedModelID, used: firstOutcome.usedModelID)
    )
  }

  static func resultWithConcurrentVariant(
    cleanedRawText: String,
    recordingDuration: TimeInterval,
    mode: WorkflowType,
    backend: TranscriptionBackend,
    provider: any RewriteProvider,
    systemPrompt: PreparedRewritePrompt,
    temperature: Double,
    rejectsNoSpeechSentinel: Bool
  ) async throws -> WorkflowRewriteProcessingResult {
    let firstStartedAt = Date()
    async let firstOutcome = systemPrompt.rewrite(
      provider: provider,
      userText: cleanedRawText,
      temperature: temperature
    )
    let secondStartedAt = Date()
    async let secondOutcome = systemPrompt.rewrite(
      provider: provider,
      userText: cleanedRawText,
      temperature: temperature,
      alternative: true
    )

    let primary = try await firstOutcome
    WorkflowLatencyDiagnostics.logStage(
      .rewrite,
      mode: mode,
      backend: backend,
      startedAt: firstStartedAt
    )
    let firstText = TranscriptionQualityService.cleanedTranscript(primary.text)
    guard !rejectsNoSpeechSentinel || firstText != "KEINE_AUFNAHME_ERKANNT" else {
      throw WorkflowProcessingError.noSpeech
    }

    do {
      let secondary = try await secondOutcome
      WorkflowLatencyDiagnostics.logStage(
        .secondVariant,
        mode: mode,
        backend: backend,
        startedAt: secondStartedAt
      )
      let secondText = TranscriptionQualityService.cleanedTranscript(secondary.text)
      if rejectsNoSpeechSentinel, secondText == "KEINE_AUFNAHME_ERKANNT" {
        throw LLMError.noContent
      }
      let variants = RewriteVariantBuilder.uniqueVariants(first: firstText, second: secondText)
      guard variants.count > 1 else {
        throw LLMError.noContent
      }
      return .variants(
        PendingRewriteVariants(
          mode: mode,
          rawTranscript: cleanedRawText,
          variants: variants,
          backend: backend,
          durationSec: recordingDuration
        ),
        fallbackNote: RewriteVariantBuilder.fallbackNote(primary: primary, secondary: secondary)
      )
    } catch {
      if WorkflowCancellation.isTerminal(error) { throw error }
      return .completed(
        rawTranscript: cleanedRawText,
        finalText: firstText,
        fallbackNote: RewriteModelRegistry.fallbackNote(
          requested: primary.requestedModelID, used: primary.usedModelID)
      )
    }
  }
}
