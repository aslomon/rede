import Foundation

/// The three threading headers of one message, normalized.
struct MailParsedHeaders: Sendable, Equatable {
  var messageID: String?
  var references: [String] = []
  var inReplyTo: [String] = []

  /// Every ID this message points at, References first, without duplicates or its own ID.
  var linkTargets: [String] {
    var seen: Set<String> = []
    if let messageID { seen.insert(messageID) }
    return (references + inReplyTo).filter { seen.insert($0).inserted }
  }
}

/// Parses the raw `all headers` text Mail returns. Only Message-ID, References and In-Reply-To
/// are kept; everything else in the header block is discarded unread.
enum MailHeaderParser {
  private static let maxIDsPerHeader = 500

  static func parse(_ raw: String) -> MailParsedHeaders {
    var parsed = MailParsedHeaders()
    var seen: Set<String> = []
    for (name, value) in unfold(raw) {
      guard seen.insert(name).inserted else { continue }  // first occurrence wins
      switch name {
      case "message-id": parsed.messageID = ids(in: value).first
      case "references": parsed.references = ids(in: value)
      case "in-reply-to": parsed.inReplyTo = ids(in: value)
      default: break
      }
    }
    parsed.references.removeAll { $0 == parsed.messageID }
    parsed.inReplyTo.removeAll { $0 == parsed.messageID }
    return parsed
  }

  /// (lowercased name, unfolded value) pairs in order. A line starting with space or tab continues
  /// the previous header; a blank line ends the header block.
  static func unfold(_ raw: String) -> [(String, String)] {
    var fields: [(String, String)] = []
    for line in raw.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }) {
      if line.isEmpty || line.allSatisfy({ $0 == " " || $0 == "\t" }) {
        if fields.isEmpty { continue }
        break
      }
      if line.first == " " || line.first == "\t" {
        guard let last = fields.indices.last else { continue }
        fields[last].1 += " " + line.trimmingCharacters(in: .whitespaces)
      } else if let colon = line.firstIndex(of: ":") {
        let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
        let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        fields.append((name, value))
      }
    }
    return fields
  }

  /// `<id>` tokens in order; for hand-edited values without brackets, whitespace/comma separated
  /// tokens that contain an `@`.
  static func ids(in value: String) -> [String] {
    var found: [String] = []
    var rest = Substring(value)
    while let open = rest.firstIndex(of: "<") {
      guard let close = rest[open...].firstIndex(of: ">") else { break }
      let inner = String(rest[rest.index(after: open)..<close])
      if let id = MailIdentity.normalizedMessageID(inner) { found.append(id) }
      rest = rest[rest.index(after: close)...]
    }
    if found.isEmpty && !value.contains("<") {
      let tokens = value.split(whereSeparator: { $0 == " " || $0 == "," || $0 == "\t" })
      found = tokens.compactMap { MailIdentity.normalizedMessageID(String($0)) }
        .filter { $0.contains("@") }
    }
    var seen: Set<String> = []
    return Array(found.filter { seen.insert($0).inserted }.prefix(maxIDsPerHeader))
  }
}
