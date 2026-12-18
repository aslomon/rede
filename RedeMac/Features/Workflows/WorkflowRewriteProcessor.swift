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
    if purpose == .english {
      return try await TranslationSource(text: cleanedRawText, duration: recordingDuration, mode: mode,
                                         backend: backend).translate(using: rewrite, provider: provider)
    }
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
    var writingExamples: [MemoryWorkAuthorization] = []
    let basePrompt = LLMService.rewriteSystemPrompt(
      rewrite,
      customTerms: rewriteTerms,
      selection: selection,
      automaticContext: automaticContext,
      memory: memoryContext,
      userIdentity: userIdentity,
      emailMemory: emailMemoryContext, dictatedText: cleanedRawText,
      contextBudget: contextBudget, forActualRewrite: true
    ) { writingExamples = $0 }
    // Allowlisted purposes append a short overlay after the mode prompt; `.other` changes nothing.
    let systemPrompt = PreparedRewritePrompt(
      text: PurposeOverlay.apply(purpose, to: basePrompt, usingModePrompt: rewrite.systemPrompt),
      writingExamples: writingExamples, input: .drafting(rewrite, purpose: purpose))
    try SelectionRewriteContext.validateEdit(
      mode: rewrite.replyContextMode, selection: selection, systemPrompt: systemPrompt.text,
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
    contextBudget: RewriteContextBudget = .cloud(),
    emailMemoryLoader: EmailMemoryMatchLoader? = nil
  ) async throws -> WorkflowRewriteProcessingResult {
    if mode == .englishTranslation || purpose == .english {
      return try await TranslationSource(text: cleanedRawText, duration: recordingDuration, mode: mode,
                                         backend: backend).translate(using: rewrite, provider: provider)
    }
    let emailMemory = await writingMemory(
      text: cleanedRawText, context: automaticContext, loader: emailMemoryLoader,
      level: rewrite.semanticEmailEnrichmentLevel)
    try Task.checkCancellation()
    let promptStartedAt = Date()
    var writingExamples: [MemoryWorkAuthorization] = []
    let basePrompt = LLMService.rewriteSystemPrompt(
      rewrite,
      customTerms: rewriteTerms,
      selection: nil,
      automaticContext: automaticContext,
      memory: memoryContext,
      userIdentity: userIdentity, emailMemory: emailMemory, dictatedText: cleanedRawText,
      contextBudget: contextBudget, forActualRewrite: true
    ) { writingExamples = $0 }
    let systemPrompt = PreparedRewritePrompt(
      text: PurposeOverlay.apply(purpose, to: basePrompt, usingModePrompt: rewrite.systemPrompt),
      writingExamples: writingExamples, input: .drafting(rewrite, purpose: purpose))
    WorkflowLatencyDiagnostics.logStage(
      .promptConstruction, mode: mode, backend: backend, startedAt: promptStartedAt)

    if rewrite.showTwoVariants, backend == .remote {
      return try await WorkflowRewriteVariantProcessor.resultWithConcurrentVariant(
        cleanedRawText: cleanedRawText, recordingDuration: recordingDuration,
        mode: mode, backend: backend, provider: provider, systemPrompt: systemPrompt,
        temperature: 0.4,
        rejectsNoSpeechSentinel: true
      )
    }

    let outcome = try await WorkflowRewriteVariantProcessor.firstRewrite(
      provider: provider, systemPrompt: systemPrompt, userText: cleanedRawText,
      temperature: 0.4,
      mode: mode, backend: backend
    )
    let finalText = TranscriptionQualityService.cleanedTranscript(outcome.text)
    guard finalText != "KEINE_AUFNAHME_ERKANNT" else {
      throw WorkflowProcessingError.noSpeech
    }

    return try await WorkflowRewriteVariantProcessor.resultWithOptionalVariant(
      firstText: finalText, firstOutcome: outcome,
      cleanedRawText: cleanedRawText, recordingDuration: recordingDuration,
      mode: mode, backend: backend,
      rewrite: rewrite, provider: provider, systemPrompt: systemPrompt,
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
    purpose: DictationPurpose = .other,
    automaticContext: AutomaticRewriteContext? = nil,
    memoryContext: MemoryContext? = nil,
    emailMemoryLoader: EmailMemoryMatchLoader? = nil,
    contextBudget: RewriteContextBudget = .cloud()
  ) async throws -> WorkflowRewriteProcessingResult {
    if mode == .englishTranslation || purpose == .english {
      return try await TranslationSource(text: cleanedRawText, duration: recordingDuration, mode: mode,
                                         backend: backend).translate(using: rewrite, provider: provider)
    }
    let emailMemory = await writingMemory(
      text: cleanedRawText, context: automaticContext, loader: emailMemoryLoader,
      level: rewrite.semanticEmailEnrichmentLevel)
    try Task.checkCancellation()
    let promptStartedAt = Date()
    // The overlay goes after the whole emoji prompt, so density and tone stay the mode's own.
    var contextRewrite = rewrite
    contextRewrite.systemPrompt = LLMService.emojiSystemPrompt(rewrite, customTerms: rewriteTerms)
    var writingExamples: [MemoryWorkAuthorization] = []
    let basePrompt = LLMService.rewriteSystemPrompt(
      contextRewrite, customTerms: [], selection: nil, automaticContext: automaticContext,
      memory: memoryContext, emailMemory: emailMemory, dictatedText: cleanedRawText,
      contextBudget: contextBudget, forActualRewrite: true
    ) { writingExamples = $0 }
    let systemPrompt = PreparedRewritePrompt(
      text: PurposeOverlay.apply(purpose, to: basePrompt, usingModePrompt: rewrite.systemPrompt),
      writingExamples: writingExamples, input: .drafting(rewrite, purpose: purpose))
    WorkflowLatencyDiagnostics.logStage(
      .promptConstruction, mode: mode, backend: backend, startedAt: promptStartedAt)

    if rewrite.showTwoVariants, backend == .remote {
      return try await WorkflowRewriteVariantProcessor.resultWithConcurrentVariant(
        cleanedRawText: cleanedRawText, recordingDuration: recordingDuration,
        mode: mode, backend: backend, provider: provider, systemPrompt: systemPrompt,
        temperature: LLMService.defaultRewriteTemperature,
        rejectsNoSpeechSentinel: true
      )
    }

    let outcome = try await WorkflowRewriteVariantProcessor.firstRewrite(
      provider: provider, systemPrompt: systemPrompt, userText: cleanedRawText,
      temperature: LLMService.defaultRewriteTemperature,
      mode: mode, backend: backend
    )
    let finalText = TranscriptionQualityService.cleanedTranscript(outcome.text)
    guard finalText != "KEINE_AUFNAHME_ERKANNT" else {
      throw WorkflowProcessingError.noSpeech
    }

    return try await WorkflowRewriteVariantProcessor.resultWithOptionalVariant(
      firstText: finalText, firstOutcome: outcome,
      cleanedRawText: cleanedRawText, recordingDuration: recordingDuration,
      mode: mode, backend: backend,
      rewrite: rewrite, provider: provider, systemPrompt: systemPrompt,
      temperature: LLMService.defaultRewriteTemperature,
      rejectsNoSpeechSentinel: true
    )
  }

  private static func writingMemory(
    text: String, context: AutomaticRewriteContext?, loader: EmailMemoryMatchLoader?,
    level: SemanticEmailEnrichmentLevel
  ) async -> EmailSemanticMemoryContext? {
    let lookup = EmailMemoryLookup.start(dictatedText: text, context: context, loader: loader)
    let matches = await EmailMemoryLookup.matches(lookup)
    return matches.isEmpty ? nil : .init(matches: matches, level: level)
  }
}
