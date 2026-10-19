import ApplicationServices
import Foundation

/// One ephemeral run, no mailbox fetches, writes, UI automation or retained thread store.
enum AutomaticContextPrefetch {
  static func start(
    window: AXUIElement, focused: AXUIElement, initial: AutomaticRewriteContext
  ) -> BoundedContextOperation<AutomaticRewriteContext> {
    return BoundedContextOperation {
      let source = AccessibilityContextNodeSource(window: window, focused: focused)
      source.selectScope()
      let captured = AccessibleContextTraversal.capture(
        source: source, root: source.root, focused: source.focused)
      let allSegments = initial.segments + captured.segments
      let content = allSegments.filter { $0.kind == .content }.map(\.text)
      let text = ContextTextMerge.merge(content, limit: 128_000)
      var result = initial
      result.prefetch = nil
      result.text = text.isEmpty ? initial.text : text
      result.segments = allSegments
      result.coverage = captured.coverage
      result.coverage.source = source.selection.regionAncestorIndex == nil ? .focusedFieldOnly : .scopedDocument
      result.coverage.ambiguousRegions = source.selection.ambiguousRegions
      result.coverage.charsKept = result.text.count
      result.coverage.omittedChars = max(
        captured.coverage.omittedChars, max(0, captured.coverage.charsRead - 128_000))
      result.draftContainedInWindow = !initial.text.isEmpty && text.contains(initial.text)
      return result
    }
  }
}
