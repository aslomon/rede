import Foundation

/// A bounded local relevance query. Only source-isolated context and explicit selection may add
/// cues; the Decisions router never consumes this query or the enriched context.
enum EmailMemoryQuery {
  static func make(
    dictatedText: String, context: AutomaticRewriteContext?, selection: SelectionContext? = nil
  ) -> String {
    let dictation = String(dictatedText.prefix(1000))
    let content = context?.segments.filter { $0.kind == .content }.map(\.text)
      .joined(separator: "\n\n") ?? ""
    let focused = context?.coverage.source == .focusedFieldOnly ? context?.text ?? "" : ""
    let source = ContextTextMerge.merge(
      [selection?.selectedText ?? "", content.isEmpty ? focused : content], limit: 128_000)
    let messages = RewriteContextSegmentation.segments(source, query: dictatedText)
      .sorted { $0.score > $1.score }.prefix(2).sorted { $0.order < $1.order }
    let cue = String(messages.map(\.text).joined(separator: "\n").prefix(600))
    return cue.isEmpty ? dictation : dictation + "\n\n" + cue
  }
}
