import Foundation

// MARK: - Rewrite outcome

/// Result of a single rewrite call. Carries the produced `text` plus the model that was REQUESTED
/// and the model that ACTUALLY ran. They differ only when the OpenAI provider fell back after the
/// chosen model was rejected — that gap is what the UI surfaces so a silent quality drop is visible.
struct RewriteOutcome: Equatable, Sendable {
  let text: String
  let variants: [String]
  /// The model that actually produced `text`. `nil` only when the provider can't name one.
  let usedModelID: String?
  /// The model the caller asked for. `nil` only when the provider can't name one.
  let requestedModelID: String?

  init(
    text: String,
    variants: [String]? = nil,
    usedModelID: String?,
    requestedModelID: String?
  ) {
    self.text = text
    self.variants = variants ?? [text]
    self.usedModelID = usedModelID
    self.requestedModelID = requestedModelID
  }

  /// True when the effective model differs from the requested one (a fallback happened).
  var didFallBack: Bool {
    guard let usedModelID, let requestedModelID else { return false }
    return usedModelID != requestedModelID
  }
}

// MARK: - Provider seam

/// Abstracts the rewrite transport so a mode can run on OpenAI or on-device.
/// Prompt-building stays in `LLMService`; a provider only turns
/// (systemPrompt, userText) into rewritten text.
protocol RewriteProvider: Sendable {
  func rewrite(systemPrompt: String, userText: String, temperature: Double) async throws
    -> RewriteOutcome
}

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
