import Foundation

enum LLMError: LocalizedError {
  case notConfigured
  case networkError(String)
  case apiError(String)
  case noContent
  case modelUnavailable(String)
  case localModelUnavailable(String)

  var errorDescription: String? {
    switch self {
    case .notConfigured:
      return "OpenAI API Key fehlt. Bitte in den Einstellungen hinterlegen."
    case .networkError(let msg):
      return "Verbindungsproblem: \(msg)"
    case .apiError(let msg):
      return "Fehler von OpenAI: \(msg)"
    case .noContent:
      return "Keine Antwort erhalten. Bitte nochmal versuchen."
    case .modelUnavailable(let model):
      return "Modell \(model) ist auf deinem OpenAI-Account nicht verfügbar."
    case .localModelUnavailable(let reason):
      return reason
    }
  }
}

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

    if forActualRewrite { prompt += RewriteGrounding.fidelity }
    prompt = RewritePromptContext.append(
      to: prompt, input: .init(
        rewrite: rewrite, selection: selection, automaticContext: automaticContext,
        emailMemory: emailMemory, dictatedText: dictatedText, budget: contextBudget),
      onExamples: onWritingExamples)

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
    case .wenig:
      densityInstruction = "Setze nur vereinzelt Emojis ein, maximal 1-2 pro Absatz."
    case .mittel:
      densityInstruction = "Setze regelmaessig passende Emojis ein, etwa alle 1-2 Saetze."
    case .viel:
      densityInstruction = "Setze grosszuegig Emojis ein, gerne mehrere pro Satz."
    }

    let customPrompt = rewrite.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
    var prompt =
      customPrompt.isEmpty
      ? "Du erhaeltst ein gesprochenes Transkript. Gib den Text moeglichst originalgetreu zurueck, aber fuege passende Emojis ein. \(densityInstruction) Korrigiere offensichtliche Sprach- und Grammatikfehler. Behalte den Stil und die Bedeutung bei. Gib NUR den Text mit Emojis zurueck, keine Erklaerungen."
      : customPrompt

    if !customTerms.isEmpty {
      prompt +=
        "\n\nWichtig: Diese Eigennamen und Fachbegriffe müssen exakt so geschrieben werden: \(customTerms.joined(separator: ", "))"
    }

    if forActualRewrite { prompt += RewriteGrounding.fidelity }
    return prompt
  }

  // MARK: - Helpers

  private static func defaultImproverPrompt(tone: TextImprovementSettings.TextTone) -> String {
    var prompt = """
      Du bist ein Lektor und Schreibassistent. Verbessere den folgenden Text:
      - Korrigiere Rechtschreibung und Grammatik
      - Verbessere die Formulierung und den Lesefluss
      - Behalte die urspruengliche Bedeutung bei
      - Gib NUR den verbesserten Text zurueck, keine Erklaerungen
      """
    switch tone {
    case .formal:
      prompt += "\n- Verwende einen formellen, professionellen Ton"
    case .neutral:
      prompt += "\n- Verwende einen neutralen, klaren Ton"
    case .casual:
      prompt += "\n- Verwende einen lockeren, natuerlichen Ton"
    }
    return prompt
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
