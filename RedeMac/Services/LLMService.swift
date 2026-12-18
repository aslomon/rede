import Foundation

/// Builds the system prompts for the rewrite step. Transport lives in the
/// `RewriteProvider` implementations; this stays the durable, provider-agnostic asset.
enum LLMService {
  /// Default rewrite temperature (providers omit it for models that don't support it).
  static let defaultRewriteTemperature = 0.3

  // MARK: - Rewrite prompt (E-Mail / Prompt / generischer Verbesserer)

  static func rewriteSystemPrompt(
    _ rewrite: RewriteConfig,
    customTerms: [String],
    selection: SelectionContext?,
    automaticContext: AutomaticRewriteContext? = nil,
    memory: MemoryContext? = nil,
    userIdentity: UserIdentityContext? = nil,
    emailMemory: EmailSemanticMemoryContext? = nil,
    dictatedText: String = "",
    contextBudget: RewriteContextBudget = .cloud(),
    forActualRewrite: Bool = false,
    onWritingExamples: ([MemoryWorkAuthorization]) -> Void = { _ in }
  ) -> String {
    var prompt: String

    if !rewrite.systemPrompt.isEmpty {
      prompt = rewrite.systemPrompt
    } else {
      prompt = defaultImproverPrompt(tone: rewrite.tone)
      if !rewrite.context.isEmpty {
        prompt += "\n\nKontext: \(rewrite.context)"
      }
    }

    if !customTerms.isEmpty {
      prompt +=
        "\n\nWichtig: Diese Eigennamen und Fachbegriffe müssen exakt so geschrieben werden: \(customTerms.joined(separator: ", "))"
    }

    // Memory block is only ever passed when the global master AND the per-mode toggle are on;
    // gating lives at the call site (AppState) so plain Diktat is never affected.
    if let memory, let block = memoryContextBlock(memory) {
      prompt += block
    }

    if let userIdentity, let block = userIdentityBlock(userIdentity) {
      prompt += block
    }

    var authorizations: [MemoryWorkAuthorization] = []
    if forActualRewrite {
      prompt += RewriteGrounding.fidelity
      if let style = rewrite.writingStyle, style.isCurrent {
        prompt += style.instruction
        authorizations = style.authorizations
      }
    }
    prompt = RewritePromptContext.append(
      to: prompt, input: .init(
        rewrite: rewrite, selection: selection, automaticContext: automaticContext,
        emailMemory: emailMemory, dictatedText: dictatedText, budget: contextBudget),
      onExamples: { authorizations.append(contentsOf: $0) })
    if forActualRewrite { prompt += RewriteGrounding.sourceLanguage(dictatedText) }
    if !authorizations.isEmpty { onWritingExamples(authorizations) }

    return prompt
  }

  static func userIdentityBlock(_ identity: UserIdentityContext) -> String? {
    let name = identity.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return nil }
    return """


      [Schreibperspektive]
      Ich schreibe als: \(name)
      Nutze diese Identität, um Pronomen, Absenderperspektive und Signaturbezug korrekt zu verstehen. \
      Wenn der aktuelle Fenster- oder Auswahlkontext E-Mail-Felder wie Von, An, Betreff oder \
      bisherigen Nachrichtentext enthält, leite daraus ab, an wen ich schreibe und wer mir geschrieben \
      hat. Erfinde keine Empfänger, Absender, Zusagen oder Fakten.
      """
  }

  static func semanticEmailMemoryBlock(_ context: EmailSemanticMemoryContext) -> String? {
    EmailMemoryPrompt.render(context)
  }

  // MARK: - Memory context block (Phase 4b)

  /// Renders the structured personal-vocabulary block as a SPELLING hint (not "use these words").
  static func memoryContextBlock(_ memory: MemoryContext) -> String? {
    guard !memory.isEmpty else { return nil }
    var lines = ["\n\n[Persönliches Vokabular – exakt so schreiben]"]
    if !memory.names.isEmpty {
      lines.append("Namen: \(memory.names.joined(separator: ", "))")
    }
    if !memory.terms.isEmpty {
      lines.append("Fachbegriffe: \(memory.terms.joined(separator: ", "))")
    }
    if !memory.foreign.isEmpty {
      lines.append("Fremdwörter: \(memory.foreign.joined(separator: ", "))")
    }
    lines.append(
      "Diese Begriffe sind Schreibweisen-Hinweise: Wenn sie vorkommen, schreibe sie exakt so. Erzwinge sie nicht."
    )
    return lines.joined(separator: "\n")
  }

  static func automaticContextBlock(_ context: AutomaticRewriteContext?) -> String? {
    guard let context, !context.isEmpty else { return nil }
    return RewriteContextAssembler.assemble(
      text: RewriteGrounding.sourceDescription(context) + RewriteGrounding.contextText(context),
      dictatedText: "", budget: .cloud(), basePrompt: "").text
  }

  // MARK: - Emoji prompt

  static func emojiSystemPrompt(
    _ rewrite: RewriteConfig, customTerms: [String] = [], forActualRewrite: Bool = false
  ) -> String {
    let densityInstruction: String
    switch rewrite.emojiDensity {
    case .wenig: densityInstruction = "Use emojis sparingly, at most one or two per paragraph."
    case .mittel: densityInstruction = "Use a fitting emoji every one or two sentences."
    case .viel: densityInstruction = "Use emojis generously where they fit."
    }

    var prompt = trimmed(rewrite.systemPrompt) ?? """
      Unless routed otherwise, write a finished social post or caption. Lead with the actual news.
      Keep it short and personal. Preserve the speaker's voice, dates, places and restrictions.
      Use natural breaks. No preamble, generic sales pitch or invented enthusiasm. Add no claims,
      links, hashtags or calls to action unless requested. Respect explicit emoji instructions first.
      \(densityInstruction)
      """

    if !customTerms.isEmpty {
      prompt +=
        "\n\nWichtig: Diese Eigennamen und Fachbegriffe müssen exakt so geschrieben werden: \(customTerms.joined(separator: ", "))"
    }

    if forActualRewrite {
      prompt += RewriteGrounding.fidelity
      if let style = rewrite.writingStyle, style.isCurrent { prompt += style.instruction }
    }
    return prompt
  }

  // MARK: - Helpers

  private static func defaultImproverPrompt(tone: TextImprovementSettings.TextTone) -> String {
    let register: String
    switch tone {
    case .formal: register = "formal and professional"
    case .neutral: register = "clear and neutral"
    case .casual: register = "casual and natural"
    }
    return """
      Return only the improved text. Smooth awkward wording, sentence structure and paragraph
      breaks without changing meaning or adding details. Keep concise text concise. Preserve
      requests to the reader and questions instead of answering them. Unless directed otherwise,
      use a \(register) tone.
      """
  }

  private static func trimmed(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
      !trimmed.isEmpty
    else {
      return nil
    }
    return trimmed
  }

}
