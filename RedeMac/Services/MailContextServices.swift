import Foundation

/// Composition only. Actors retain their own backend contracts; privacy state is always fresh.
final class MailContextServices: Sendable {
  struct Destination: Sendable {
    let bundleID: String?
    let processID: Int32
    let windowTitle: String?
    let category: PasteContextCategory
    let config: ModeConfig
    let isSecureField: Bool
  }

  let flags: MailFeatureGate
  let store: MailMemoryStore
  let connector: MailConnector

  init() {
    let flags = MailFeatureGate()
    let store = MailMemoryStore(isEnabled: { flags.memoryEnabled }, isIdle: { flags.isIdle })
    self.flags = flags
    self.store = store
    connector = MailConnector(transport: NSAppleScriptMailTransport(),
      isEnabled: { flags.connectorEnabled }, storedMessages: { ids in
        guard flags.runMemoryEnabled, !Task.isCancelled else { return [] }
        return await store.messages(ids: ids)
      })
  }

  func context(initial: AutomaticRewriteContext?, destination: Destination) -> AutomaticRewriteContext? {
    let config = destination.config
    let token = flags.beginRun(modeMemory: config.rewrite.useSemanticEmailMemory)
    guard !destination.isSecureField else { return nil }
    let kind = MemoryRoute.destination(slot: config.slot, category: destination.category)
    let safeInitial = MemoryRoute.filteredContext(initial, destination: kind)
    guard config.kind.rewritesText,
      MemoryRoute.allowed(destination: kind, liveMailBound: false, secureLocal: true).contains(.mailThreads)
    else { return safeInitial }
    var context = safeInitial ?? .init(text: "", appBundleID: destination.bundleID, appName: nil, windowTitle: nil)
    if flags.allowsMemory(token) { context.storedMailLookup = lookup(token: token, context: context) }
    guard config.rewrite.useAutomaticFieldContext,
      flags.connectorEnabled, destination.bundleID == "com.apple.mail" else { return context }
    let stageA = context
    context.mailPrefetch = BoundedContextOperation {
      let facts = AXMailWindowFacts.capture(pid: destination.processID,
        expectedTitle: destination.windowTitle, quote: RewriteGrounding.contextText(stageA))
      guard facts.kind != .other, self.flags.allows(token), !Task.isCancelled else { return stageA }
      let outcome = await self.connector.capture(front: facts, deadline: .seconds(3))
      guard self.flags.allows(token), !Task.isCancelled else { return stageA }
      var result = await stageA.resolved()
      guard self.flags.allows(token), !Task.isCancelled else { return stageA }
      result.mailCoverage = outcome.coverage
      if let snapshot = outcome.snapshot {
        result = MailContextAssembly.applying(snapshot, to: result)
        if snapshot.persistenceEligible, self.flags.allowsMemory(token), !Task.isCancelled {
          _ = await self.store.upsert(snapshot)
        }
      }
      return result
    }
    return context
  }

  private func lookup(token: UUID, context: AutomaticRewriteContext) -> @Sendable (String, MailThreadSnapshot?) async
    -> [AccessibleContextSegment] {
    { [flags, store] text, snapshot in
      guard flags.allowsMemory(token), !Task.isCancelled else { return [] }
      if let snapshot {
        let present = Set((snapshot.messages + snapshot.storedAncestors).map(\.messageID))
        let wanted = snapshot.componentIDs.filter { !present.contains($0) && !MailIdentity.isSynthetic($0) }
        guard !wanted.isEmpty else { return [] }
        let records = await store.messages(ids: Array(wanted.prefix(200)))
        guard flags.allowsMemory(token), !Task.isCancelled else { return [] }
        return MailContextAssembly.segments(records, source: .storedMail)
      }
      let queryText = EmailMemoryQuery.make(dictatedText: text, context: context)
      let query = MailQuery(scope: .email, text: queryText)
      let matches = await store.search(query)
      guard flags.allowsMemory(token), !Task.isCancelled else { return [] }
      return matches.flatMap { MailContextAssembly.segments($0.messages, source: .storedMail) }
    }
  }
}
