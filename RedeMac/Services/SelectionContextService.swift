import ApplicationServices
import Foundation

/// Reads selection and surrounding text from the captured app using its Accessibility grant.
/// Best-effort: many WebKit/Electron apps don't expose AXSelectedText — returns nil then.
@MainActor
enum SelectionContextService {
  private static let maxSelectedChars = 4000
  static let maxSurroundingChars = 600
  static let maxAutomaticFieldContextChars = 2_000
  nonisolated static let maxAutomaticWindowContextChars = 128_000

  struct PopoverSnapshot {
    let selection: SelectionContext?
    let automaticContext: AutomaticRewriteContext?
    fileprivate let pid: pid_t
    fileprivate let focused: AXUIElement

    @MainActor
    func isValid(for targetPID: pid_t) -> Bool {
      guard targetPID == pid, AXIsProcessTrusted() else { return false }
      let app = AXUIElementCreateApplication(pid)
      guard let current = PasteContextAXReader().nonSecureFocusedElement(app, pid: pid) else { return false }
      return CFEqual(focused, current)
    }
  }

  static func capturePopoverSnapshot(
    pid: pid_t, appBundleID: String?, appName: String?, windowTitle: String?,
    includeSelection: Bool, includeAutomaticContext: Bool
  ) -> PopoverSnapshot? {
    guard includeSelection || includeAutomaticContext, AXIsProcessTrusted(), pid > 0 else { return nil }
    let reader = PasteContextAXReader()
    let app = AXUIElementCreateApplication(pid)
    guard let focused = reader.nonSecureFocusedElement(app, pid: pid) else { return nil }
    let selection = includeSelection ? captureSelection(
      focused, appBundleID: appBundleID, reader: reader) : nil
    let automaticContext = includeAutomaticContext ? captureAutomaticFieldContext(
      focused: focused, app: app, pid: pid, appBundleID: appBundleID, appName: appName,
      windowTitle: windowTitle, reader: reader) : nil
    guard selection != nil || automaticContext != nil else { return nil }
    return PopoverSnapshot(selection: selection, automaticContext: automaticContext, pid: pid, focused: focused)
  }

  /// Reads selection from the captured target process. A change to global focus cannot
  /// redirect the read, and a field whose security metadata is unavailable is skipped.
  static func capture(pid: pid_t, appBundleID: String?) -> SelectionContext? {
    guard AXIsProcessTrusted(), pid > 0 else { return nil }
    let reader = PasteContextAXReader()
    let app = AXUIElementCreateApplication(pid)
    guard let focused = reader.nonSecureFocusedElement(app, pid: pid) else { return nil }
    return captureSelection(focused, appBundleID: appBundleID, reader: reader)
  }

  private static func captureSelection(
    _ focused: AXUIElement, appBundleID: String?, reader: PasteContextAXReader
  ) -> SelectionContext? {
    let selected = reader.string(focused, kAXSelectedTextAttribute) ?? ""
    var surroundingText = ""
    if selected.isEmpty {
      let selectedRange = copySelectedRange(focused, reader: reader)
      let fullText = reader.string(focused, kAXValueAttribute) ?? ""
      surroundingText = surroundingWindow(
        fullText: fullText, selectedRange: selectedRange, maxChars: maxSurroundingChars)
    }
    let context = SelectionRewriteContext.capture(
      selectedText: selected, surroundingText: surroundingText,
      appBundleID: appBundleID, limit: maxSelectedChars)
    return context.isEmpty ? nil : context
  }

  /// Captures the small focused-field snapshot synchronously and schedules wider document
  /// discovery for the rewrite worker. Selection and window lookup stay in the target process.
  static func captureAutomaticFieldContext(
    pid: pid_t,
    appBundleID: String?,
    appName: String?,
    windowTitle: String?,
    isSecureField: Bool
  ) -> AutomaticRewriteContext? {
    guard !isSecureField, AXIsProcessTrusted(), pid > 0 else { return nil }
    let reader = PasteContextAXReader()
    let app = AXUIElementCreateApplication(pid)
    guard let focused = reader.nonSecureFocusedElement(app, pid: pid) else { return nil }
    return captureAutomaticFieldContext(
      focused: focused, app: app, pid: pid, appBundleID: appBundleID, appName: appName,
      windowTitle: windowTitle, reader: reader)
  }

  private static func captureAutomaticFieldContext(
    focused: AXUIElement, app: AXUIElement, pid: pid_t,
    appBundleID: String?, appName: String?, windowTitle: String?, reader: PasteContextAXReader
  ) -> AutomaticRewriteContext? {
    let facts = AccessibilityContextReader(deadline: reader.deadline).scopedFocusedFacts(focused)
    let scope = ContentScopePolicy.classify(facts)
    guard scope != .interface, !facts.role.isEmpty else { return nil }

    let selectedRange = scope == .content ? copySelectedRange(focused, reader: reader) : nil
    let field = scope == .content ? reader.string(focused, kAXValueAttribute) ?? "" : ""
    let window = reader.element(app, kAXFocusedWindowAttribute, pid: pid)
    let text = automaticFieldContextWindow(fullText: field, selectedRange: selectedRange)
    let fullField = surroundingWindow(
      fullText: field, selectedRange: nil, maxChars: maxAutomaticWindowContextChars)
    let unitsRead = field.utf16.count
    let unitsKept = fullField.utf16.count
    var context = AutomaticRewriteContext(
      text: text, appBundleID: appBundleID, appName: appName, windowTitle: windowTitle,
      coverage: ContextCoverage(source: .focusedFieldOnly, charsRead: unitsRead,
        charsKept: unitsKept, omittedChars: unitsRead - unitsKept),
      segments: fullField.isEmpty ? [] : [.init(text: fullField)])
    if let window {
      context.prefetch = AutomaticContextPrefetch.start(window: window, focused: focused, initial: context)
    }
    return context.isEmpty && context.prefetch == nil ? nil : context
  }

  /// Generic single-line controls include browser addresses, searches and inbox filters. Only
  /// a multiline editor is safe without a dedicated current-message source adapter.
  nonisolated static func isAutomaticContentRole(_ role: String) -> Bool {
    role.lowercased() == "axtextarea"
  }

  // MARK: - Windowing (testbar, rein)

  /// Uses UTF-16 offsets from AX and decodes at most the requested number of code units.
  /// Missing or invalid locations fall back to the beginning of the field.
  static func surroundingWindow(
    fullText: String, selectedRange: NSRange?, maxChars: Int = 600
  ) -> String {
    guard maxChars > 0 else { return "" }
    let units = fullText.utf16
    let total = units.count
    guard total > maxChars else { return clamp(fullText, to: maxChars) }

    var startOffset = 0
    if let range = selectedRange,
      range.location != NSNotFound, range.location >= 0, range.location <= total, range.length >= 0 {
      let selectionLength = min(range.length, total - range.location)
      let leadingBudget = (maxChars - min(selectionLength, maxChars)) / 2
      startOffset = min(max(0, range.location - leadingBudget), total - maxChars)
    }
    let start = units.index(units.startIndex, offsetBy: startOffset)
    let end = units.index(start, offsetBy: maxChars)
    return clamp(String(decoding: units[start..<end], as: UTF16.self), to: maxChars)
  }

  /// Larger cursor-relative window for automatic field context. Kept separate from
  /// `surroundingWindow` so reply/edit selection stays on its tighter privacy budget.
  static func automaticFieldContextWindow(
    fullText: String, selectedRange: NSRange?, maxChars: Int = 2_000
  ) -> String {
    surroundingWindow(fullText: fullText, selectedRange: selectedRange, maxChars: maxChars)
  }

  /// Builds the transient rewrite context from the focused field and the broader focused window.
  /// The focused field remains cursor-relative; the window scan contributes additional visible text
  /// such as quoted email content. Exact contained duplicates are removed before the final cap.
  static func automaticWindowContext(
    focusedFieldText: String,
    selectedRange: NSRange?,
    windowText: String,
    maxChars: Int = maxAutomaticWindowContextChars
  ) -> String {
    let focusedContext = focusedFieldText.count <= maxChars ? focusedFieldText
      : automaticFieldContextWindow(fullText: focusedFieldText, selectedRange: selectedRange, maxChars: maxChars)
    return ContextTextMerge.merge([focusedContext, windowText], limit: maxChars)
  }

  // MARK: - AX helpers

  private static func copySelectedRange(
    _ element: AXUIElement, reader: PasteContextAXReader
  ) -> NSRange? {
    guard let value = reader.value(element, kAXSelectedTextRangeAttribute),
      CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
    let axValue = unsafeDowncast(value, to: AXValue.self)
    guard AXValueGetType(axValue) == .cfRange else { return nil }
    var range = CFRange()
    guard AXValueGetValue(axValue, .cfRange, &range), range.location >= 0, range.length >= 0 else {
      return nil
    }
    return NSRange(location: range.location, length: range.length)
  }

  private static func clamp(_ text: String, to limit: Int) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count > limit else { return trimmed }
    return String(trimmed.prefix(limit))
  }
}
