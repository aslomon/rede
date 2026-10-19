import Foundation

/// The result of one successful connector capture. Pure data: the connector never writes it
/// anywhere; the owner of the store decides, using `persistenceEligible`.
struct MailThreadSnapshot: Sendable, Equatable {
  let subjectNormalized: String
  /// Messages read live from Mail, oldest first. These are the only ones a store should write.
  let messages: [MailMessageRecord]
  /// Earlier messages filled in from the store by Message-ID, oldest first. Context only. They
  /// count against the same message and character caps as the live messages; a record cut to fit
  /// has `textTruncated` set, and anything left out marks the coverage `capped`.
  let storedAncestors: [MailMessageRecord]
  /// Message-IDs of the selected seed messages (at most three).
  let seedMessageIDs: [String]
  /// Sorted normalized IDs of every fetched, stored and referenced message in this component,
  /// including the missing ones. A store derives its thread key (lowest ID) and merges from it.
  let componentIDs: [String]
  let coverage: MailThreadCoverage
  let capturedAt: Date

  /// Only a thread bound through the viewer's own selection may become permanent memory.
  /// Compose-matched and unbound captures are live context only.
  var persistenceEligible: Bool {
    coverage.binding == .viewerSelected
      && messages.contains { $0.provenance == .viewerSelected }
  }
}
