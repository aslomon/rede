import Foundation

// MARK: - Selection context (Phase 2)

/// Text the user had selected / surrounding the cursor in the frontmost app,
/// captured at recording start. In-memory only — never persisted.
struct SelectionContext: Sendable {
  var selectedText: String
  var surroundingText: String
  var appBundleID: String?
  /// A bounded AX snapshot must never be used to replace a larger original selection.
  var selectedTextWasTruncated = false

  var isEmpty: Bool {
    selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && surroundingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

// MARK: - Automatic rewrite context

/// Text from the focused input field, captured at recording start when the mode opts in.
/// In-memory only — never persisted. The text is capped before construction.
struct AutomaticRewriteContext: Sendable {
  var text: String
  var appBundleID: String?
  var appName: String?
  var windowTitle: String?
  var coverage: ContextCoverage = .unknown
  var draftContainedInWindow: Bool = false
  var segments: [AccessibleContextSegment] = []
  var prefetch: BoundedContextOperation<AutomaticRewriteContext>?
  var mailPrefetch: BoundedContextOperation<AutomaticRewriteContext>?
  var mailThread: MailThreadSnapshot?
  var mailCoverage: MailThreadCoverage?
  var storedMailLookup: (@Sendable (String, MailThreadSnapshot?) async -> [AccessibleContextSegment])?

  var isEmpty: Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

// MARK: - User identity context

/// Stable local identity of the person using rede. In-memory prompt context only; persisted in
/// `AppSettings.userDisplayName` so E-Mail/Prompt modes know from whose perspective they write.
struct UserIdentityContext: Sendable, Equatable {
  var displayName: String

  var isEmpty: Bool {
    displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}
