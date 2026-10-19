import Foundation

/// Capacity of one served model. Context consumers must not infer capacity from a model family.
struct LocalContextBudget: Equatable, Sendable {
  enum Evidence: Equatable, Sendable {
    case measured(build: String, date: String)
    case estimated
  }

  let modelID: String
  let servedContextTokens: Int
  let completionReserveTokens: Int
  let maxPromptTokens: Int
  let evidence: Evidence

  init(modelID: String, servedContextTokens: Int, evidence: Evidence = .estimated) {
    self.modelID = modelID
    self.servedContextTokens = max(0, servedContextTokens)
    self.completionReserveTokens = min(2_048, self.servedContextTokens)
    self.maxPromptTokens = max(0, self.servedContextTokens - completionReserveTokens - 128)
    self.evidence = evidence
  }

  func completionLimit(promptTokens: Int, requested: Int) -> Int {
    guard promptTokens >= 0, promptTokens < servedContextTokens, requested > 0 else { return 0 }
    return min(requested, completionReserveTokens, servedContextTokens - promptTokens)
  }
}

struct LocalRuntimeConfiguration: Equatable, Sendable {
  let modelID: String
  let contextTokens: Int
}
