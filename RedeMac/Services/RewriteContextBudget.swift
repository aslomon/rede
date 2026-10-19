import Foundation

enum RewriteContextBudget: Sendable {
  case cloud(characterLimit: Int = 96_000)
  case local(contextTokenLimit: Int = 4096, reservedOutputTokens: Int = 2048)

  /// UTF8 bytes provide a conservative token upper bound; reserve template/overlay tokens as well.
  /// A filled base prompt gets ZERO context, never a minimum floor that overflows the runtime.
  func availableCharacters(basePrompt: String, dictatedText: String) -> Int {
    switch self {
    case .cloud(let limit): return max(0, limit)
    case .local(let context, let output):
      let safety = Int(ceil(Double(max(0, context)) * 0.1))
      return max(
        0,
        context - max(0, output) - safety - 512
          - basePrompt.utf8.count - dictatedText.utf8.count)
    }
  }

  var memoryCharacterLimit: Int {
    switch self {
    case .cloud: return 3000
    case .local: return 800
    }
  }

  var countsBytes: Bool {
    if case .local = self { return true }
    return false
  }
}
