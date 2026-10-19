import ApplicationServices
import Foundation

/// Transient evidence from the exact target Mail window; no mailbox or other-window access.
enum AXMailWindowFacts {
  static func capture(pid: pid_t, expectedTitle: String?, quote: String) -> MailWindowFacts {
    guard AXIsProcessTrusted(), let expectedTitle, !expectedTitle.isEmpty else { return .init(kind: .other) }
    let reader = AccessibilityContextReader(deadline: .now + .milliseconds(200))
    let app = AXUIElementCreateApplication(pid)
    guard let window = reader.value(app, kAXFocusedWindowAttribute),
      CFGetTypeID(window) == AXUIElementGetTypeID() else { return .init(kind: .other) }
    let element = unsafeBitCast(window, to: AXUIElement.self)
    guard (reader.value(element, kAXTitleAttribute) as? String) == expectedTitle,
      let focused = reader.value(app, kAXFocusedUIElementAttribute),
      CFGetTypeID(focused) == AXUIElementGetTypeID() else { return .init(kind: .other) }
    let target = unsafeBitCast(focused, to: AXUIElement.self)
    let facts = reader.scopedFocusedFacts(target)
    if facts.editable {
      let recipients = composeRecipients(window: element, reader: reader)
      return compose(title: expectedTitle, recipients: recipients, quote: quote)
    }
    let viewerRoles = ["AXRow", "AXOutline", "AXStaticText", "AXTextArea", "AXDocument", "AXDocumentText"]
    guard viewerRoles.contains(facts.role), !facts.subrole.lowercased().contains("secure") else {
      return .init(kind: .other, windowTitle: expectedTitle)
    }
    return .init(kind: .viewer, windowTitle: expectedTitle)
  }
  static func compose(title: String, recipients: [String], quote: String) -> MailWindowFacts {
    guard !recipients.isEmpty, !quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return .init(kind: .other, windowTitle: title)
    }
    return .init(kind: .compose, windowTitle: title,
      composeRecipients: Array(recipients.prefix(50)), composeQuote: String(quote.prefix(128_000)))
  }

  static func recipientControlFacts(_ facts: AXNodeFacts, identifier: String) -> AXNodeFacts? {
    let label = identifier.lowercased().trimmingCharacters(in: .punctuationCharacters)
    guard ["to", "cc", "an", "kopie", "torecipients", "ccrecipients"].contains(label),
      ["AXTextField", "AXTextArea", "AXComboBox"].contains(facts.role) else { return nil }
    var protected = facts
    protected.identifier = identifier
    if protected.role == "AXComboBox" { protected.role = "AXTextField" }
    guard ContentScopePolicy.classify(protected) != .interface else { return nil }
    return protected
  }

  private static func composeRecipients(window: AXUIElement, reader: AccessibilityContextReader) -> [String] {
    var queue = [window]
    var visited = Set<Int>()
    var addresses: [String] = []
    while !queue.isEmpty, visited.count < 100, ContinuousClock.now < reader.deadline, !Task.isCancelled {
      let element = queue.removeLast()
      guard visited.insert(Int(bitPattern: CFHash(element))).inserted else { continue }
      let facts = reader.facts(element)
      // Combo boxes are excluded by the generic reader before it reads their identifier.
      let identifier = (reader.value(element, kAXIdentifierAttribute) as? String) ?? facts.identifier
      let recipient = recipientControlFacts(facts, identifier: identifier)
      if ContentScopePolicy.classify(recipient ?? facts) == .interface { continue }
      // Only a positively named To/Cc control is allowed a value read; unrelated fields stay unread.
      if recipient != nil, let value = reader.value(element, kAXValueAttribute) as? String {
        addresses += value.split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == ";" })
          .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }
          .filter { $0.contains("@") && $0.count <= 320 }
      }
      queue += reader.children(element)
    }
    return Array(Set(addresses).sorted().prefix(50))
  }

}
