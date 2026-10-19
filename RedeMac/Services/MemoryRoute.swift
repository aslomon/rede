import Foundation

enum DestinationKind: Sendable { case email, chat, document, prompt, code, other }
enum MemorySource: Hashable, Sendable { case vocabulary, writingExamples, mailThreads }

enum MemoryRoute {
  static func allowed(destination: DestinationKind, liveMailBound: Bool, secureLocal: Bool) -> Set<MemorySource> {
    destination == .email ? [.vocabulary, .writingExamples, .mailThreads] : [.vocabulary, .writingExamples]
  }

  static func destination(slot: WorkflowType, category: PasteContextCategory) -> DestinationKind {
    if slot == .dampfAblassen { return .prompt }
    switch category {
    case .code, .terminal: return .code
    case .email: return .email
    case .chat: return .chat
    case .document, .notes: return .document
    default: return slot == .textImprover ? .email : .other
    }
  }

  static func writingExamples(
    _ records: [EmailSemanticMemoryRecord], destination: DestinationKind,
    modeConfigs: [ModeConfig.ID: ModeConfig]
  ) -> [EmailSemanticMemoryRecord] {
    guard destination == .prompt || destination == .code else { return records }
    return records.filter { record in
      if let config = modeConfigs[record.modeID] { return config.slot == .dampfAblassen }
      return record.modeID == WorkflowType.dampfAblassen.rawValue
    }
  }
}
