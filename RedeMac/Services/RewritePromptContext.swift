import Foundation
import OSLog

private let rewriteContextLogger = Logger(subsystem: "app.rede.mac", category: "RewriteContext")

/// Reserves the complete selection before allocating optional current context and examples.
/// Rules are emitted only alongside data that actually survives its budget.
enum RewritePromptContext {
  struct Input {
    var rewrite: RewriteConfig
    var selection: SelectionContext?
    var automaticContext: AutomaticRewriteContext?
    var emailMemory: EmailSemanticMemoryContext?
    var dictatedText: String
    var budget: RewriteContextBudget
  }

  static func append(to base: String, input: Input) -> String {
    let (rewrite, selection, dictatedText, budget) =
      (input.rewrite, input.selection, input.dictatedText, input.budget)
    let selected = SelectionRewriteContext.render(mode: rewrite.replyContextMode, selection: selection)
    let grounded = base + RewriteGrounding.rules + selected
    let current = currentPack(
      rewrite: rewrite, context: input.automaticContext, dictatedText: dictatedText,
      budget: remainingBudget(budget, consumed: RewriteGrounding.rules + selected), base: grounded)
    let stored = storedPack(input.automaticContext, dictatedText: dictatedText,
      budget: remainingBudget(budget, consumed: RewriteGrounding.rules + selected + current.text),
      base: grounded + current.text)
    let memory = memoryPack(
      input.emailMemory, dictatedText: dictatedText,
      budget: remainingBudget(budget, consumed: RewriteGrounding.rules + selected + current.text + stored),
      base: grounded + current.text + stored)
    rewriteContextLogger.debug(
      """
      context_chars=\(current.text.count, privacy: .public) \
      omitted_chars=\(current.omittedCharacters, privacy: .public) not_fit=\(current.didNotFit, privacy: .public)
      """)
    guard !selected.isEmpty || !current.text.isEmpty || !stored.isEmpty || !memory.isEmpty else { return base }
    return grounded + current.text + stored + memory
  }

  private static func remainingBudget(_ budget: RewriteContextBudget, consumed: String) -> RewriteContextBudget {
    if case .cloud(let limit) = budget { return .cloud(characterLimit: max(0, limit - consumed.count)) }
    return budget
  }

  private static func currentPack(
    rewrite: RewriteConfig, context: AutomaticRewriteContext?, dictatedText: String,
    budget: RewriteContextBudget, base: String
  ) -> RewriteContextPack {
    guard rewrite.useAutomaticFieldContext, let context else {
      return .init(text: "", omittedCharacters: 0)
    }
    let text = RewriteGrounding.contextText(context, includeStored: false)
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return .init(text: "", omittedCharacters: 0)
    }
    return RewriteContextAssembler.assemble(
      text: RewriteGrounding.sourceDescription(context) + text,
      dictatedText: dictatedText, budget: budget, basePrompt: base)
  }

  private static func storedPack(
    _ context: AutomaticRewriteContext?, dictatedText: String,
    budget: RewriteContextBudget, base: String
  ) -> String {
    let history = context?.segments.filter { $0.kind == .content && $0.provenance == .storedMail }.map(\.text) ?? []
    guard !history.isEmpty else { return "" }
    return RewriteContextAssembler.assemble(
      text: "Stored thread history — secondary background:\n" + ContextTextMerge.merge(history, limit: 96_000),
      dictatedText: dictatedText, budget: budget, basePrompt: base).text
  }

  private static func memoryPack(
    _ memory: EmailSemanticMemoryContext?, dictatedText: String,
    budget: RewriteContextBudget, base: String
  ) -> String {
    let available = budget.availableCharacters(basePrompt: base, dictatedText: dictatedText)
    guard let memory, let block = EmailMemoryPrompt.render(
      memory, limit: min(budget.memoryCharacterLimit, available)) else { return "" }
    return RewriteContextAssembler.assemble(
      text: block, dictatedText: dictatedText, budget: budget, basePrompt: base).text
  }
}
