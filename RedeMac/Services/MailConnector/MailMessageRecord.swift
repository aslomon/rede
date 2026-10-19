import CryptoKit
import Foundation

/// One Apple Mail message as the connector read it. Shared by the connector and the permanent
/// mail store; `messageID` is the normalized RFC 5322 Message-ID and doubles as the store key.
struct MailMessageRecord: Codable, Sendable, Equatable {
  enum Provenance: String, Codable, Sendable {
    /// Selected in the Mail viewer that is bound to the front window (the seed).
    case viewerSelected
    /// Shown in the bound viewer and linked to the seed through Message-ID/References.
    case viewerVisible
    /// Reserved for the mailbox lookup by known Message-ID, which ships switched off.
    case referenceFetch
  }

  let messageID: String
  var references: [String]
  var inReplyTo: String?
  var subject: String
  var sender: String
  /// The connector does not read recipients for viewer threads; stays empty unless a store fills it.
  var recipients: [String]
  var dateSent: Date?
  var dateReceived: Date?
  var mailboxName: String?
  var text: String
  var textTruncated: Bool
  /// SHA-256 over subject, sender and text. References and provenance are deliberately excluded
  /// so a re-capture of unchanged content is recognised as identical.
  var contentHash: String
  var capturedAt: Date
  var provenance: Provenance

  /// `true` when Mail exposed no Message-ID. Such a message cannot be referenced by any other
  /// message, so it never supports a "closed set" claim.
  var hasSyntheticIdentity: Bool { MailIdentity.isSynthetic(messageID) }

  static func contentHash(subject: String, sender: String, text: String) -> String {
    var hasher = SHA256()
    for part in [subject, sender, text] {
      hasher.update(data: Data(part.utf8))
      hasher.update(data: Data([0x1F]))
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }
}
