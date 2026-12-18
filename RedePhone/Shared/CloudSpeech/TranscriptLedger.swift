import Foundation

/// Order turns by commit acknowledgements and their optional predecessor links.
/// Deltas can arrive before a commit and completions can arrive in any order.
/// Text lives in memory only and is wiped by `clear()`.
struct TranscriptLedger {
  private var acknowledged: [String] = []
  private var predecessors: [String: String] = [:]
  private var deltaIDs: [String: Set<String>] = [:]
  private var unacknowledged: [String] = []
  private var partials: [String: String] = [:]
  private var finals: [String: String] = [:]

  var acknowledgedCount: Int { acknowledged.count }

  mutating func acknowledge(_ itemID: String, after previous: String? = nil) {
    guard !acknowledged.contains(itemID) else { return }
    unacknowledged.removeAll { $0 == itemID }
    if let previous { predecessors[itemID] = previous }
    acknowledged.append(itemID)
    if predecessors.values.contains(itemID) { restoreOrder() }
  }

  /// A delayed acknowledgement can connect two previously separate chains.
  private mutating func restoreOrder() {
    var remaining = Set(acknowledged)
    var ordered: [String] = []
    for item in acknowledged {
      var chain: [String] = []
      var next: String? = item
      while let id = next, remaining.remove(id) != nil {
        chain.append(id)
        next = predecessors[id]
      }
      ordered.append(contentsOf: chain.reversed())
    }
    acknowledged = ordered
  }

  mutating func appendDelta(_ delta: String, to itemID: String, eventID: String? = nil) {
    guard !delta.isEmpty, finals[itemID] == nil else { return }
    if let eventID, !deltaIDs[itemID, default: []].insert(eventID).inserted { return }
    track(itemID)
    partials[itemID, default: ""] += delta
  }

  mutating func complete(_ itemID: String, transcript: String) {
    track(itemID)
    deltaIDs[itemID] = nil
    finals[itemID] = transcript
    partials[itemID] = nil
  }

  /// True once `expectedCommits` turns are acknowledged and every one of them has its final text.
  func isComplete(expectedCommits: Int) -> Bool {
    acknowledged.count == expectedCommits && acknowledged.allSatisfy { finals[$0] != nil }
  }

  /// Committed finals plus in-flight partials, in turn order.
  func liveText() -> String {
    join((acknowledged + unacknowledged).compactMap { finals[$0] ?? partials[$0] })
  }

  /// Final text of all acknowledged turns. Only meaningful when `isComplete` holds.
  func finalText() -> String {
    join(acknowledged.compactMap { finals[$0] })
  }

  mutating func clear() {
    self = TranscriptLedger()
  }

  private mutating func track(_ itemID: String) {
    if !acknowledged.contains(itemID), !unacknowledged.contains(itemID) {
      unacknowledged.append(itemID)
    }
  }

  private func join(_ parts: [String]) -> String {
    parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
  }
}
