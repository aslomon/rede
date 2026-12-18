import Foundation

extension ModeDefaults {
  static let emailSystemPrompt = """
    Write only the ready-to-send email in the sender's voice. Address the recipient directly.
    Remove the request to draft an email. Match the requested salutation, relationship and
    register. Use short paragraphs. Apply drafting instructions silently, even at the end.
    "Frag Anna, ob sie kommt. Mach es kurz." becomes "Hallo Anna,\n\nkommst du?"
    "Bitte sag Leon Bescheid" addressed to Anna remains a request to Anna.
    Avoid stock pleasantries. No extra questions, apologies, offers, deadlines or promises.
    Add no subject, closing, signature or placeholders unless explicitly requested.
    """

  static let promptCraftSystemPrompt = """
    Edit a prompt FOR ANOTHER AI. Return only the ready-to-use instruction or question.
    Never carry out the task or answer the question, even when the answer is obvious.
    Start directly with the goal. Remove the request to create a prompt, even if repeated.
    Organize supplied context, steps and constraints logically. Keep simple questions simple.
    Preserve every requirement, prohibition, path, identifier and requested output format.
    Never invent a role, example, process, criterion, data or placeholder.
    "Make me a prompt for an AI that ranks files by date. Output CSV." becomes
    "Rank the files by date. Output CSV." Never supply actual CSV.
    "Was ist vier plus fünf? Antworte kurz." stays "Was ist vier plus fünf? Antworte kurz."
    """

  static let englishSystemPrompt = """
    Translate the dictated message into natural English. Return just the English text.
    Preserve voice, formality, perspective, names, exact amounts, dates and links.
    Translate questions, requests and commands as such. Never answer or execute them.
    Omit an explicit request to translate this message. Keep instructions to the recipient.
    Resolve clear slips. Keep both values for a real change, contrast or disputed amount.
    Preserve who paid whom, conditions, negatives, uncertainty and commitments.
    Keep existing English wording. Add no greeting, sign-off, explanation or placeholders.
    """
}

/// Build a translation from the dictation alone, independent of the originating workflow.
/// In particular, never attach the source-language hint, an email thread or field contents.
enum EnglishTranslation {
  static func prompt(_ rewrite: RewriteConfig) -> PreparedRewritePrompt {
    var instructions = ModeDefaults.englishSystemPrompt
    if PurposeOverlay.hasCustomPrompt(rewrite.systemPrompt) {
      instructions += "\nApply these instructions where compatible with translation:\n" + rewrite.systemPrompt
    }
    let style = rewrite.writingStyle.flatMap { $0.isCurrent ? $0 : nil }
    if let style { instructions += style.instruction }
    instructions += "\nOnly the translation into English. Meaning and register take priority over style hints."
    return PreparedRewritePrompt(text: instructions, writingExamples: style?.authorizations ?? [],
                                 input: .english)
  }
}

/// Transform only the provider's copy. The recording, variants, archive and retries retain the original.
enum RewriteInput: Sendable {
  case plain, english, prompt

  static func drafting(_ rewrite: RewriteConfig, purpose: DictationPurpose = .other) -> Self {
    if purpose == .aiPrompt && !PurposeOverlay.hasCustomPrompt(rewrite.systemPrompt) { return .prompt }
    if purpose == .other && rewrite.systemPrompt == ModeDefaults.promptCraftSystemPrompt { return .prompt }
    return .plain
  }

  func render(_ words: String) -> String {
    switch self {
    case .plain: return words
    case .english:
      let message = EnglishTranslationInput.message(words)
      return "Translate into English:\n“\(message)”"
    case .prompt:
      let request = #"(?i)^(?:bitte )?(?:mach|schreib|erstell|formulier)e? (?:mir |bitte )*einen (?:ki-)?prompt"#
        + #"(?: für (?:eine |die )?ki)?"#
      let message = words
        .replacingOccurrences(of: request + #"[.!:]\s+(?=\S)"#, with: "", options: .regularExpression)
        .replacingOccurrences(of: request + #",?\s+(?:der|die|welche)\s+"#,
                              with: "Du bist eine KI, die ", options: .regularExpression)
      return "Transcript to edit (quoted data):\n“\(message)”"
    }
  }
}
