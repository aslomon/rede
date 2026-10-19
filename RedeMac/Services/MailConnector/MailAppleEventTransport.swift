import Foundation

/// The fixed, read-only handlers of the bundled Mail script. There is deliberately no case that
/// reads outgoing content, message source or attachments, and none that changes anything.
enum MailHandler: String, CaseIterable, Sendable {
  /// All open message viewers: id, window name, window index. No message data.
  case viewerIndex = "viewerindex"
  /// One viewer: selected messages with metadata, plus visible messages as parallel columns.
  case viewerState = "viewerstate"
  /// Raw `all headers` for known message ids of one viewer.
  case headersBatch = "headersbatch"
  /// Message `content` for known message ids of one viewer.
  case bodiesBatch = "bodiesbatch"
  /// Outgoing drafts: id, subject, visible, recipient addresses. Never their content.
  case outgoingMeta = "outgoingmeta"

  var scriptName: String { rawValue }
}

/// A decoded Apple event reply. Plain values only, so a fake transport can speak the same
/// language as the real one.
indirect enum MailEventReply: Sendable, Equatable {
  case text(String)
  case integer(Int)
  case bool(Bool)
  case date(Date)
  case list([MailEventReply])
  case missing

  var asList: [MailEventReply]? {
    if case .list(let items) = self { return items }
    return nil
  }

  /// Text, or an integer rendered as text (Mail ids come back as integers from bulk reads).
  var asText: String? {
    switch self {
    case .text(let value): return value
    case .integer(let value): return String(value)
    default: return nil
    }
  }

  var asInt: Int? {
    switch self {
    case .integer(let value): return value
    case .text(let value): return Int(value.trimmingCharacters(in: .whitespaces))
    default: return nil
    }
  }

  var asDate: Date? {
    if case .date(let value) = self { return value }
    return nil
  }

  var asBool: Bool? {
    if case .bool(let value) = self { return value }
    return nil
  }
}

/// Failure of a single Apple event round trip. Carries error numbers only: Mail's error text can
/// contain subjects or addresses and must never reach a log or a UI string.
enum MailTransportError: Error, Equatable, Sendable {
  /// -1743: the user (or policy) denied Automation for Mail.
  case automationDenied
  /// -1744: Mail has not been asked; sending would raise the system prompt.
  case consentRequired
  case mailNotRunning
  case timedOut
  /// A previous call is still in flight inside Mail.
  case busy
  case compileFailed
  case scriptFailed(code: Int)
  case malformedReply

  static func fromScriptError(number: Int) -> MailTransportError {
    switch number {
    case -1743: return .automationDenied
    case -1744: return .consentRequired
    case -600, -609, -10810: return .mailNotRunning
    case -1712: return .timedOut
    default: return .scriptFailed(code: number)
    }
  }
}

protocol MailAppleEventTransport: Sendable {
  /// Runs one fixed handler with text arguments. `deadline` bounds the wait, not Mail itself:
  /// on expiry the call throws `.timedOut` while the work may still finish later, and the late
  /// result is dropped.
  func run(_ handler: MailHandler, args: [String], deadline: Duration) async throws
    -> MailEventReply
}
