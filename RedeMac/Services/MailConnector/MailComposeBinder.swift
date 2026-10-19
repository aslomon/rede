import Foundation

/// A message selected in one open viewer, with the viewer it was seen in.
struct MailViewerSelection: Sendable, Equatable {
  let viewerID: String
  let message: MailMessageMetadata
}

/// Heuristic matching of a compose window to the message it answers. Nothing here proves a
/// reply relationship (Mail exposes no parent id for drafts), so a positive result is only ever
/// reported as "compose matched" and an ambiguous one as no match at all.
enum MailComposeBinder {
  /// The one visible draft whose subject and recipients equal what the compose window shows.
  /// Zero or several matches return nil: an ambiguous draft must never pick a thread.
  static func matchingDraft(_ facts: MailWindowFacts, drafts: [MailDraftMeta]) -> MailDraftMeta? {
    guard let title = facts.windowTitle.map(MailIdentity.collapseWhitespace)?.lowercased(),
      !title.isEmpty
    else { return nil }
    let shown = addresses(facts.composeRecipients)
    let matches = drafts.filter {
      $0.visible
        && MailIdentity.collapseWhitespace($0.subject).lowercased() == title
        && addresses($0.recipients) == shown
    }
    return matches.count == 1 ? matches[0] : nil
  }

  /// Selected messages that look like the draft's parent: same normalized subject, and the sender
  /// (or reply-to) is among the draft's recipients. Distinct by Message-ID.
  static func parentCandidates(
    draft: MailDraftMeta, selections: [MailViewerSelection]
  ) -> [MailViewerSelection] {
    let subject = MailIdentity.normalizedSubject(draft.subject)
    let recipients = addresses(draft.recipients)
    var seen = Set<String>()
    return selections.filter { selection in
      let message = selection.message
      guard let messageID = message.messageID, !subject.isEmpty,
        message.normalizedSubject == subject
      else { return false }
      let senders = addresses([message.sender] + [message.replyTo].compactMap { $0 })
      return !senders.isDisjoint(with: recipients) && seen.insert(messageID).inserted
    }
  }

  /// The parent's opening characters must reappear in the draft's quote, ignoring case,
  /// whitespace and quote markers.
  static func quoteContainsParent(quote: String, parentBody: String, prefixLength: Int) -> Bool {
    let opening = MailIdentity.quoteKey(parentBody).prefix(prefixLength)
    return !opening.isEmpty && MailIdentity.quoteKey(quote).contains(opening)
  }

  private static func addresses(_ raw: [String]) -> Set<String> {
    Set(raw.compactMap(MailIdentity.normalizedAddress))
  }
}
