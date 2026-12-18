import Foundation

/// Collects transcript text per committed turn. Turn order is the order of
/// `input_audio_buffer.committed` acknowledgements, never the (unordered) completion order.
/// Text lives in memory only and is wiped by `clear()`.
struct TranscriptLedger {
  private var acknowledged: [String] = []
  private var unacknowledged: [String] = []
  private var partials: [String: String] = [:]
  private var finals: [String: String] = [:]

  var acknowledgedCount: Int { acknowledged.count }

  mutating func acknowledge(_ itemID: String) {
    guard !acknowledged.contains(itemID) else { return }
    unacknowledged.removeAll { $0 == itemID }
    acknowledged.append(itemID)
  }

  mutating func appendDelta(_ delta: String, to itemID: String) {
    track(itemID)
    guard finals[itemID] == nil else { return }
    partials[itemID, default: ""] += delta
  }

  mutating func complete(_ itemID: String, transcript: String) {
    track(itemID)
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
    acknowledged = []
    unacknowledged = []
    partials = [:]
    finals = [:]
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
