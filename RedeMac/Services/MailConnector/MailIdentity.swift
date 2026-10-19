import CryptoKit
import Foundation

/// Pure normalization helpers shared by the connector, the binder and the permanent store, so all
/// three agree on what "the same message", "the same subject" and "the same address" mean.
enum MailIdentity {
  static let syntheticPrefix = "synthetic:"

  private static let subjectPrefixes = [
    "re:", "aw:", "antw:", "fwd:", "fw:", "wg:", "tr:", "sv:", "vs:",
  ]

  /// `<ID@host>` → `id@host`. Returns nil for empty input. Case is folded because mail systems
  /// disagree about local-part case and a split identity would break reference matching.
  static func normalizedMessageID(_ raw: String) -> String? {
    var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasPrefix("<") { value.removeFirst() }
    if value.hasSuffix(">") { value.removeLast() }
    value = value.filter { !$0.isWhitespace }.lowercased()
    return value.isEmpty ? nil : value
  }

  static func isSynthetic(_ messageID: String) -> Bool {
    messageID.hasPrefix(syntheticPrefix)
  }

  /// Identity for a message Mail gave no Message-ID: a hash of what the message itself says.
  static func syntheticMessageID(sender: String, dateSent: Date?, text: String) -> String {
    var hasher = SHA256()
    let stamp = dateSent.map { String(Int64($0.timeIntervalSince1970)) } ?? ""
    for part in [sender, stamp, text] {
      hasher.update(data: Data(part.utf8))
      hasher.update(data: Data([0x1F]))
    }
    let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
    return syntheticPrefix + String(hex.prefix(32))
  }

  /// Lowercased, reply/forward prefixes removed, whitespace collapsed. A pre-filter for what to
  /// read and a hint for compose matching, never a thread identity.
  static func normalizedSubject(_ raw: String) -> String {
    var value = collapseWhitespace(raw).lowercased()
    var stripped = true
    while stripped {
      stripped = false
      for prefix in subjectPrefixes where value.hasPrefix(prefix) {
        value = String(value.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        stripped = true
      }
    }
    return value
  }

  /// `Name <A@B.de>` → `a@b.de`; bare addresses pass through; text without `@` yields nil.
  static func normalizedAddress(_ raw: String) -> String? {
    var candidate = raw
    if let open = raw.lastIndex(of: "<"), let close = raw.lastIndex(of: ">"), open < close {
      candidate = String(raw[raw.index(after: open)..<close])
    }
    let value = candidate.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return value.contains("@") && !value.contains(" ") ? value : nil
  }

  /// Quote markers and whitespace removed so a quoted reply can be compared with the original.
  static func quoteKey(_ raw: String) -> String {
    String(raw.lowercased().filter { !$0.isWhitespace && $0 != ">" && $0 != "\u{200B}" })
  }

  static func collapseWhitespace(_ raw: String) -> String {
    raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
  }
}
