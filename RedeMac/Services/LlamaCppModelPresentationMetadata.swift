import Foundation

/// Presentation-only facts about bundled GGUF catalog entries: model family, generation and the date
/// of the catalog metadata. A lookup table keyed by catalog id — `LlamaCppModelCatalog.Model` and the
/// catalog data stay untouched, and nothing here selects, adopts or ranks a model.
///
/// `catalogDate` is the day the publisher metadata of that entry was last verified in the catalog
/// (`2026-10-22` for the two entries added in the October refresh, `2026-10-19` for the earlier
/// current entries). It is NOT a release or „added“ date; legacy rows carry `nil`, which the UI shows
/// as unknown.
struct LlamaCppModelPresentationMetadata: Equatable, Sendable {
  let family: String
  let generation: String
  /// ISO `yyyy-MM-dd`; nil means the catalog has no verified date for this entry.
  let catalogDate: String?

  private static let refreshDate = "2026-10-22"
  private static let earlierCurrentDate = "2026-10-19"

  private static let table: [String: LlamaCppModelPresentationMetadata] = [
    "gemma-4-12b-it-q4-0": .init(family: "Gemma", generation: "4", catalogDate: refreshDate),
    "qwen3.8-27b-q4-0": .init(family: "Qwen", generation: "3.8", catalogDate: refreshDate),
    "qwen3.5-4b-q4-k-m": .init(family: "Qwen", generation: "3.5", catalogDate: earlierCurrentDate),
    "qwen3.5-9b-q4-k-m": .init(family: "Qwen", generation: "3.5", catalogDate: earlierCurrentDate),
    "gemma-4-e2b-it-q4-0": .init(
      family: "Gemma", generation: "4", catalogDate: earlierCurrentDate),
    "gemma-4-e4b-it-q4-0": .init(
      family: "Gemma", generation: "4", catalogDate: earlierCurrentDate),
    "qwen3-1.7b-q4-k-m": .init(family: "Qwen", generation: "3", catalogDate: nil),
    "gemma-3-4b-it-q4-k-m": .init(family: "Gemma", generation: "3", catalogDate: nil),
    "qwen3-4b-q4-k-m": .init(family: "Qwen", generation: "3", catalogDate: nil),
    "qwen3-8b-q4-k-m": .init(family: "Qwen", generation: "3", catalogDate: nil),
    "gemma-3-12b-it-q4-k-m": .init(family: "Gemma", generation: "3", catalogDate: nil),
    "qwen3-14b-q4-k-m": .init(family: "Qwen", generation: "3", catalogDate: nil),
    "gemma-3-27b-it-q4-k-m": .init(family: "Gemma", generation: "3", catalogDate: nil),
    "qwen3-32b-q4-k-m": .init(family: "Qwen", generation: "3", catalogDate: nil),
  ]

  /// nil for ids outside the bundled catalog (live Hugging Face rows, custom URLs, installed files
  /// with an unknown id): nothing is claimed about them.
  static func metadata(forModelID id: String) -> LlamaCppModelPresentationMetadata? {
    table[id]
  }
}
