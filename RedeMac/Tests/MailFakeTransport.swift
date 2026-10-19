import Foundation

@testable import Rede

struct FakeMessage {
  var appleID: Int
  var messageID: String?
  var references: [String] = []
  var inReplyTo: String?
  var subject = "Budget 2026"
  var sender = "Anna <anna@example.com>"
  var replyTo = ""
  var body = "Synthetic body"
  var dateSent: Date?
  var mailbox = "Posteingang"
  /// Overrides the generated header block, e.g. to test folding.
  var rawHeaders: String?

  var headerBlock: String {
    if let rawHeaders { return rawHeaders }
    var lines = ["Received: from synthetic.invalid", "Subject: \(subject)"]
    if let messageID { lines.append("Message-ID: \(messageID)") }
    if !references.isEmpty { lines.append("References: " + references.joined(separator: " ")) }
    if let inReplyTo { lines.append("In-Reply-To: \(inReplyTo)") }
    return lines.joined(separator: "\r\n") + "\r\n"
  }
}

struct FakeViewer {
  var id: Int
  var windowName = "Posteingang"
  var windowIndex = 1
  var selected: [Int] = []
  var visible: [Int] = []
}

struct FakeDraft {
  var id = 900
  var subject: String
  var visible = true
  var recipients: [String]
}

struct FakeMailCall: Equatable {
  let handler: MailHandler
  let args: [String]
  let deadline: Duration
  let at: Duration
}

/// Speaks the script's documented reply shapes, enforces the pool/limit semantics and records
/// what was asked, so tests can assert exactly which messages were read.
final class FakeMailTransport: MailAppleEventTransport, @unchecked Sendable {
  private let lock = NSLock()
  var messages: [Int: FakeMessage] = [:]
  var viewers: [FakeViewer] = []
  var drafts: [FakeDraft] = []
  var clock: VirtualClock?
  var tick: Duration = .zero
  var failures: [MailHandler: MailTransportError] = [:]
  var hang: (handler: MailHandler, started: MailTestLatch, release: MailTestLatch)?

  private var log: [FakeMailCall] = []
  private var headerReads: [Int] = []
  private var bodyReads: [Int] = []

  var calls: [FakeMailCall] { locked { log } }
  var handlersCalled: [MailHandler] { calls.map(\.handler) }
  var headerIDsRead: Set<Int> { locked { Set(headerReads) } }
  var bodyIDsRead: Set<Int> { locked { Set(bodyReads) } }

  func add(_ message: FakeMessage) { messages[message.appleID] = message }

  private func locked<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }

  func run(_ handler: MailHandler, args: [String], deadline: Duration) async throws
    -> MailEventReply
  {
    locked {
      log.append(
        FakeMailCall(handler: handler, args: args, deadline: deadline, at: clock?.now() ?? .zero))
    }
    if let hang, hang.handler == handler {
      hang.started.open()
      await hang.release.wait()
    }
    clock?.advance(tick)
    if let failure = failures[handler] { throw failure }
    switch handler {
    case .viewerIndex: return viewerIndexReply()
    case .viewerState: return viewerStateReply(args)
    case .headersBatch:
      return textRows(args, skip: 2) {
        headerReads.append($0)
        return messages[$0]?.headerBlock
      }
    case .bodiesBatch:
      let limit = Int(args[2]) ?? 0
      return textRows(args, skip: 3) {
        bodyReads.append($0)
        return messages[$0].map { String($0.body.prefix(limit)) }
      }
    case .outgoingMeta: return draftsReply()
    }
  }

  private func viewer(_ args: [String]) -> FakeViewer? {
    viewers.first { String($0.id) == args.first }
  }

  private func viewerIndexReply() -> MailEventReply {
    .list(
      viewers.map {
        .list([.text(String($0.id)), .text($0.windowName), .integer($0.windowIndex)])
      })
  }

  private func viewerStateReply(_ args: [String]) -> MailEventReply {
    guard let viewer = viewer(args), args.count >= 2 else { return .missing }
    let limit = Int(args[1]) ?? 0
    let selected = viewer.selected.compactMap { messages[$0] }
    let rows: [MailEventReply] =
      selected.count > 3
      ? []
      : selected.map { message in
        .list([
          .text(String(message.appleID)), .text(message.messageID ?? ""), .text(message.subject),
          .text(message.sender), .text(message.replyTo),
          message.dateSent.map { .date($0) } ?? .missing, .text(message.mailbox),
        ])
      }
    let shown = limit > 0 ? viewer.visible.prefix(limit).compactMap { messages[$0] } : []
    let columns: [MailEventReply] = [
      .list(shown.map { .integer($0.appleID) }),
      .list(shown.map { $0.messageID.map { .text($0) } ?? .missing }),
      .list(shown.map { .text($0.subject) }),
      .list(shown.map { .text($0.sender) }),
      .list(shown.map { $0.dateSent.map { .date($0) } ?? .missing }),
    ]
    return .list([
      .integer(selected.count), .list(rows), .integer(limit > 0 ? viewer.visible.count : 0),
      .list(columns),
    ])
  }

  /// Rows only for ids inside the viewer's pool (visible up to the limit, plus selected).
  private func textRows(
    _ args: [String], skip: Int, text: (Int) -> String?
  ) -> MailEventReply {
    guard let viewer = viewer(args), let limit = Int(args[1]) else { return .missing }
    let pool = Set(viewer.visible.prefix(limit) + viewer.selected)
    var rows: [MailEventReply] = []
    for raw in args.dropFirst(skip) {
      guard let id = Int(raw), pool.contains(id), let value = locked({ text(id) }) else { continue }
      rows.append(.list([.text(raw), .text(value)]))
    }
    return .list(rows)
  }

  private func draftsReply() -> MailEventReply {
    .list(
      drafts.map {
        .list([
          .text(String($0.id)), .text($0.subject), .bool($0.visible),
          .list($0.recipients.map { .text($0) }),
        ])
      })
  }
}

/// Runs a hook after a call has returned its reply, to model the toggle being switched off (or the
/// user acting) while Mail was busy with that very call.
struct ObservedMailTransport: MailAppleEventTransport {
  let inner: FakeMailTransport
  let after: @Sendable (MailHandler) -> Void

  init(wrapping inner: FakeMailTransport, after: @escaping @Sendable (MailHandler) -> Void) {
    self.inner = inner
    self.after = after
  }

  func run(_ handler: MailHandler, args: [String], deadline: Duration) async throws
    -> MailEventReply
  {
    let reply = try await inner.run(handler, args: args, deadline: deadline)
    after(handler)
    return reply
  }
}
