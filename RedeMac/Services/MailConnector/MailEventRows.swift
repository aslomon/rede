import Foundation

/// Metadata of one Mail message as returned by the viewer handlers. `appleID` is Mail's own
/// per-library id, used only as a handle to ask for headers/body; `messageID` is the RFC 5322 one.
struct MailMessageMetadata: Sendable, Equatable {
  let appleID: String
  let messageID: String?
  let subject: String
  let sender: String
  let replyTo: String?
  let dateSent: Date?
  let mailboxName: String?

  var normalizedSubject: String { MailIdentity.normalizedSubject(subject) }
}

struct MailViewerInfo: Sendable, Equatable {
  let viewerID: String
  let windowName: String
  let windowIndex: Int
}

struct MailViewerState: Sendable, Equatable {
  let selectedCount: Int
  let selected: [MailMessageMetadata]
  let visibleCount: Int
  let visible: [MailMessageMetadata]
}

struct MailDraftMeta: Sendable, Equatable {
  let appleID: String
  let subject: String
  let visible: Bool
  let recipients: [String]
}

/// Decodes handler replies into typed values. Anything that does not match the documented shape
/// yields nil, which the connector reports as a malformed reply instead of guessing.
enum MailEventRows {
  static func viewers(_ reply: MailEventReply) -> [MailViewerInfo]? {
    guard let rows = reply.asList else { return nil }
    return rows.compactMap { row in
      guard let cells = row.asList, cells.count == 3, let id = cells[0].asText,
        let name = cells[1].asText, let index = cells[2].asInt
      else { return nil }
      return MailViewerInfo(viewerID: id, windowName: name, windowIndex: index)
    }
  }

  static func viewerState(_ reply: MailEventReply) -> MailViewerState? {
    guard let parts = reply.asList, parts.count == 4,
      let selectedCount = parts[0].asInt, let selectedRows = parts[1].asList,
      let visibleCount = parts[2].asInt, let columns = parts[3].asList, columns.count == 5
    else { return nil }
    let selected = selectedRows.compactMap(selectedRow)
    let lists = columns.map { $0.asList ?? [] }
    let length = lists[0].count
    guard lists.allSatisfy({ $0.count == length }) else { return nil }
    let visible = (0..<length).compactMap { index -> MailMessageMetadata? in
      guard let appleID = lists[0][index].asText else { return nil }
      return MailMessageMetadata(
        appleID: appleID,
        messageID: lists[1][index].asText.flatMap(MailIdentity.normalizedMessageID),
        subject: lists[2][index].asText ?? "",
        sender: lists[3][index].asText ?? "",
        replyTo: nil,
        dateSent: lists[4][index].asDate,
        mailboxName: nil)
    }
    return MailViewerState(
      selectedCount: selectedCount, selected: selected, visibleCount: visibleCount,
      visible: visible)
  }

  private static func selectedRow(_ row: MailEventReply) -> MailMessageMetadata? {
    guard let cells = row.asList, cells.count == 7, let appleID = cells[0].asText else {
      return nil
    }
    return MailMessageMetadata(
      appleID: appleID,
      messageID: cells[1].asText.flatMap(MailIdentity.normalizedMessageID),
      subject: cells[2].asText ?? "",
      sender: cells[3].asText ?? "",
      replyTo: cells[4].asText.flatMap { $0.isEmpty ? nil : $0 },
      dateSent: cells[5].asDate,
      mailboxName: cells[6].asText.flatMap { $0.isEmpty ? nil : $0 })
  }

  /// `{{id, text}}` rows → text by Mail id. Used for both headers and bodies.
  static func textsByID(_ reply: MailEventReply) -> [String: String]? {
    guard let rows = reply.asList else { return nil }
    var texts: [String: String] = [:]
    for row in rows {
      guard let cells = row.asList, cells.count == 2, let id = cells[0].asText else { return nil }
      texts[id] = cells[1].asText ?? ""
    }
    return texts
  }

  static func drafts(_ reply: MailEventReply) -> [MailDraftMeta]? {
    guard let rows = reply.asList else { return nil }
    return rows.compactMap { row in
      guard let cells = row.asList, cells.count == 4, let id = cells[0].asText,
        let visible = cells[2].asBool
      else { return nil }
      return MailDraftMeta(
        appleID: id, subject: cells[1].asText ?? "", visible: visible,
        recipients: (cells[3].asList ?? []).compactMap { $0.asText })
    }
  }
}
