import Foundation

enum EmailMemoryEmbeddingSpace {
  private static let nomicModel = "nomic-embed-text-v1.5-q8"
  private static let nomicSearch = "nomic-search-v1"

  static func currentVersion(for modelID: String) -> String? {
    modelID == nomicModel ? nomicSearch : nil
  }

  static func document(_ text: String, version: String?) -> String {
    input(text, prefix: version == nomicSearch ? "search_document: " : "")
  }

  static func query(_ text: String, version: String?) -> String {
    input(text, prefix: version == nomicSearch ? "search_query: " : "")
  }

  private static func input(_ text: String, prefix: String) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? "" : prefix + trimmed
  }
}
