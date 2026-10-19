import Foundation

/// Compose path: match the draft in the front window, find its parent only among the messages
/// currently selected in open viewers, and read that parent's thread. Any doubt ends in
/// `composeUnbound`, which sends the caller back to the focused field.
///
/// Subject and participants alone never bind a parent: the draft's quoted text must repeat the
/// parent's opening, so a draft without a quote is unbound before Mail is asked anything. Even
/// then the result is only "compose matched" (live context, never persisted), not a proof.
struct MailComposeCapture: Sendable {
  let caller: MailCaller
  let limits: MailConnectorLimits
  let viewerCapture: MailViewerCapture

  func run(facts: MailWindowFacts) async -> MailCaptureOutcome {
    guard let quote = facts.composeQuote, !MailIdentity.quoteKey(quote).isEmpty else {
      return fallback(.composeUnbound)
    }
    switch await caller.call(.outgoingMeta) {
    case .failure(let failure): return fallback(failure.fallbackReason, failure.automation)
    case .success(let reply):
      guard let drafts = MailEventRows.drafts(reply) else { return fallback(.malformedReply) }
      guard let draft = MailComposeBinder.matchingDraft(facts, drafts: drafts) else {
        return fallback(.composeUnbound)
      }
      return await bindParent(draft: draft, quote: quote)
    }
  }

  private func bindParent(draft: MailDraftMeta, quote: String) async -> MailCaptureOutcome {
    let selections: [MailViewerSelection]
    switch await openSelections() {
    case .failure(let failure): return fallback(failure.fallbackReason, failure.automation)
    case .success(let found): selections = found
    }
    let parents = MailComposeBinder.parentCandidates(draft: draft, selections: selections)
    guard parents.count == 1, let parentID = parents[0].message.messageID else {
      return fallback(.composeUnbound)
    }
    let parent = parents[0]
    let args = [
      parent.viewerID, String(limits.visibleCeiling), String(limits.maxCharsPerMessage + 1),
      parent.message.appleID,
    ]
    switch await caller.call(.bodiesBatch, args) {
    case .failure(let failure): return fallback(failure.fallbackReason, failure.automation)
    case .success(let reply):
      guard let body = MailEventRows.textsByID(reply)?[parent.message.appleID],
        MailComposeBinder.quoteContainsParent(
          quote: quote, parentBody: body, prefixLength: limits.quotePrefixLength)
      else { return fallback(.composeUnbound) }  // a quote that disagrees rules the parent out
      return await viewerCapture.run(
        viewerID: parent.viewerID, binding: .composeMatched, expectedSeedIDs: [parentID],
        knownBodies: [parent.message.appleID: body], quoteVerified: true)
    }
  }

  /// Selected messages of every open viewer (metadata only; no visible list, no bodies).
  private func openSelections() async -> Result<[MailViewerSelection], MailCallFailure> {
    let viewers: [MailViewerInfo]
    switch await caller.call(.viewerIndex) {
    case .failure(let failure): return .failure(failure)
    case .success(let reply): viewers = MailEventRows.viewers(reply) ?? []
    }
    var selections: [MailViewerSelection] = []
    for viewer in viewers.prefix(limits.maxViewers) {
      switch await caller.call(.viewerState, [viewer.viewerID, "0"]) {
      case .failure(let failure):
        if failure.endsCapture { return .failure(failure) }
      case .success(let reply):
        guard let state = MailEventRows.viewerState(reply),
          state.selectedCount <= limits.maxSeeds
        else { continue }
        selections += state.selected.map {
          MailViewerSelection(viewerID: viewer.viewerID, message: $0)
        }
      }
    }
    return .success(selections)
  }

  private func fallback(
    _ reason: MailCaptureFallbackReason, _ automation: MailAutomationState = .granted
  ) -> MailCaptureOutcome {
    .fallback(
      MailCaptureFallback(
        reason: reason, automation: automation, elapsedMs: caller.budget.elapsedMs))
  }
}
