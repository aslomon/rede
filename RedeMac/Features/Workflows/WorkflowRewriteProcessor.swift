import Foundation

enum WorkflowRewriteProcessingResult: Sendable {
  case completed(rawTranscript: String, finalText: String, fallbackNote: String?)
  case variants(PendingRewriteVariants, fallbackNote: String?)
}

enum WorkflowRewriteProcessor {
  static func textImprovementResult(
    cleanedRawText: String,
    recordingDuration: TimeInterval,
    mode: WorkflowType,
    backend: TranscriptionBackend,
    rewrite: RewriteConfig,
    provider: any RewriteProvider,
    rewriteTerms: [String],
    selection: SelectionContext?,
    automaticContext: AutomaticRewriteContext?,
    memoryContext: MemoryContext?,
    userIdentity: UserIdentityContext?,
    emailMemoryLevel: SemanticEmailEnrichmentLevel,
    emailMemoryLoader: EmailMemoryMatchLoader?,
    purpose: DictationPurpose = .other,
    contextBudget: RewriteContextBudget = .cloud(),
    emailMemoryMatches: [EmailMemoryMatch]? = nil
  ) async throws -> WorkflowRewriteProcessingResult {
    let memoryStartedAt = Date()
    let lookup = emailMemoryMatches == nil ? EmailMemoryLookup.start(
      dictatedText: cleanedRawText, context: automaticContext, loader: emailMemoryLoader, selection: selection) : nil
    let matches: [EmailMemoryMatch]
    if let emailMemoryMatches { matches = emailMemoryMatches } else {
      matches = await EmailMemoryLookup.matches(lookup)
    }
    try Task.checkCancellation()
    WorkflowLatencyDiagnostics.logStage(
      .memoryContextRetrieval,
      mode: mode,
      backend: backend,
      startedAt: memoryStartedAt
    )
    let emailMemoryContext =
      matches.isEmpty
      ? nil
      : EmailSemanticMemoryContext(matches: matches, level: emailMemoryLevel)

    let promptStartedAt = Date()
    let basePrompt = LLMService.rewriteSystemPrompt(
      rewrite,
      customTerms: rewriteTerms,
      selection: selection,
      automaticContext: automaticContext,
      memory: memoryContext,
      userIdentity: userIdentity,
      emailMemory: emailMemoryContext, dictatedText: cleanedRawText,
      contextBudget: contextBudget, forActualRewrite: true)
    // Allowlisted purposes append a short overlay after the mode prompt; `.other` changes nothing.
    let systemPrompt = PurposeOverlay.apply(purpose, to: basePrompt)
    try SelectionRewriteContext.validateEdit(
      mode: rewrite.replyContextMode, selection: selection, systemPrompt: systemPrompt,
      dictatedText: cleanedRawText, budget: contextBudget)
    WorkflowLatencyDiagnostics.logStage(
      .promptConstruction,
      mode: mode,
      backend: backend,
      startedAt: promptStartedAt
    )

    if rewrite.showTwoVariants, backend == .remote {
      return try await WorkflowRewriteVariantProcessor.resultWithConcurrentVariant(
        cleanedRawText: cleanedRawText,
        recordingDuration: recordingDuration,
        mode: mode,
        backend: backend,
        provider: provider,
        systemPrompt: systemPrompt,
        temperature: LLMService.defaultRewriteTemperature,
        rejectsNoSpeechSentinel: false
      )
    }

    let outcome = try await WorkflowRewriteVariantProcessor.firstRewrite(
      provider: provider,
      systemPrompt: systemPrompt,
      userText: cleanedRawText,
      temperature: LLMService.defaultRewriteTemperature,
      mode: mode,
      backend: backend
    )
    let finalText = TranscriptionQualityService.cleanedTranscript(outcome.text)
    return try await WorkflowRewriteVariantProcessor.resultWithOptionalVariant(
      firstText: finalText,
      firstOutcome: outcome,
      cleanedRawText: cleanedRawText,
      recordingDuration: recordingDuration,
      mode: mode,
      backend: backend,
      rewrite: rewrite,
      provider: provider,
      systemPrompt: systemPrompt,
      temperature: LLMService.defaultRewriteTemperature,
      rejectsNoSpeechSentinel: false
    )
  }

  static func dampfAblassenResult(
    cleanedRawText: String,
    recordingDuration: TimeInterval,
    mode: WorkflowType,
    backend: TranscriptionBackend,
    rewrite: RewriteConfig,
    provider: any RewriteProvider,
    rewriteTerms: [String],
    automaticContext: AutomaticRewriteContext?,
    memoryContext: MemoryContext?,
    userIdentity: UserIdentityContext?,
    purpose: DictationPurpose = .other,
    contextBudget: RewriteContextBudget = .cloud()
  ) async throws -> WorkflowRewriteProcessingResult {
    logNoLookupMemoryStage(mode: mode, backend: backend)
    let promptStartedAt = Date()
    let basePrompt = LLMService.rewriteSystemPrompt(
      rewrite,
      customTerms: rewriteTerms,
      selection: nil,
      automaticContext: automaticContext,
      memory: memoryContext,
      userIdentity: userIdentity, dictatedText: cleanedRawText, contextBudget: contextBudget, forActualRewrite: true)
    let systemPrompt = PurposeOverlay.apply(purpose, to: basePrompt)
    WorkflowLatencyDiagnostics.logStage(
      .promptConstruction,
      mode: mode,
      backend: backend,
      startedAt: promptStartedAt
    )

    if rewrite.showTwoVariants, backend == .remote {
      return try await WorkflowRewriteVariantProcessor.resultWithConcurrentVariant(
        cleanedRawText: cleanedRawText,
        recordingDuration: recordingDuration,
        mode: mode,
        backend: backend,
        provider: provider,
        systemPrompt: systemPrompt,
        temperature: 0.4,
        rejectsNoSpeechSentinel: true
      )
    }

    let outcome = try await WorkflowRewriteVariantProcessor.firstRewrite(
      provider: provider,
      systemPrompt: systemPrompt,
      userText: cleanedRawText,
      temperature: 0.4,
      mode: mode,
      backend: backend
    )
    let finalText = TranscriptionQualityService.cleanedTranscript(outcome.text)
    guard finalText != "KEINE_AUFNAHME_ERKANNT" else {
      throw WorkflowProcessingError.noSpeech
    }

    return try await WorkflowRewriteVariantProcessor.resultWithOptionalVariant(
      firstText: finalText,
      firstOutcome: outcome,
      cleanedRawText: cleanedRawText,
      recordingDuration: recordingDuration,
      mode: mode,
      backend: backend,
      rewrite: rewrite,
      provider: provider,
      systemPrompt: systemPrompt,
      temperature: 0.4,
      rejectsNoSpeechSentinel: true
    )
  }

  static func emojiResult(
    cleanedRawText: String,
    recordingDuration: TimeInterval,
    mode: WorkflowType,
    backend: TranscriptionBackend,
    rewrite: RewriteConfig,
    provider: any RewriteProvider,
    rewriteTerms: [String],
    purpose: DictationPurpose = .other
  ) async throws -> WorkflowRewriteProcessingResult {
    logNoLookupMemoryStage(mode: mode, backend: backend)
    let promptStartedAt = Date()
    // The overlay goes after the whole emoji prompt, so density and tone stay the mode's own.
    let systemPrompt = PurposeOverlay.apply(
      purpose, to: LLMService.emojiSystemPrompt(rewrite, customTerms: rewriteTerms, forActualRewrite: true))
    WorkflowLatencyDiagnostics.logStage(
      .promptConstruction,
      mode: mode,
      backend: backend,
      startedAt: promptStartedAt
    )

    if rewrite.showTwoVariants, backend == .remote {
      return try await WorkflowRewriteVariantProcessor.resultWithConcurrentVariant(
        cleanedRawText: cleanedRawText,
        recordingDuration: recordingDuration,
        mode: mode,
        backend: backend,
        provider: provider,
        systemPrompt: systemPrompt,
        temperature: LLMService.defaultRewriteTemperature,
        rejectsNoSpeechSentinel: true
      )
    }

    let outcome = try await WorkflowRewriteVariantProcessor.firstRewrite(
      provider: provider,
      systemPrompt: systemPrompt,
      userText: cleanedRawText,
      temperature: LLMService.defaultRewriteTemperature,
      mode: mode,
      backend: backend
    )
    let finalText = TranscriptionQualityService.cleanedTranscript(outcome.text)
    guard finalText != "KEINE_AUFNAHME_ERKANNT" else {
      throw WorkflowProcessingError.noSpeech
    }

    return try await WorkflowRewriteVariantProcessor.resultWithOptionalVariant(
      firstText: finalText,
      firstOutcome: outcome,
      cleanedRawText: cleanedRawText,
      recordingDuration: recordingDuration,
      mode: mode,
      backend: backend,
      rewrite: rewrite,
      provider: provider,
      systemPrompt: systemPrompt,
      temperature: LLMService.defaultRewriteTemperature,
      rejectsNoSpeechSentinel: true
    )
  }

  private static func logNoLookupMemoryStage(mode: WorkflowType, backend: TranscriptionBackend) {
    WorkflowLatencyDiagnostics.logStage(
      .memoryContextRetrieval,
      mode: mode,
      backend: backend,
      startedAt: Date()
    )
  }
}
