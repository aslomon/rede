import ApplicationServices
import Foundation

/// AX handles are immutable references. This adapter is confined to one detached capture worker;
/// it never touches AppKit/observable state. Every cross-process message has a 100ms timeout.
final class AccessibilityContextNodeSource: AccessibleContextNodeSource, @unchecked Sendable {
  private var elements: [Int: AXUIElement]
  private let deadline: ContinuousClock.Instant
  let root: Int
  let focused: Int

  init(window: AXUIElement, focused: AXUIElement) {
    root = Int(bitPattern: CFHash(window))
    self.focused = Int(bitPattern: CFHash(focused))
    elements = [root: window]
    elements[self.focused] = focused
    deadline = .now + .milliseconds(400)
  }

  func read(_ id: Int) -> AccessibleContextNode? {
    guard let element = elements[id], ContinuousClock.now < deadline, !Task.isCancelled else {
      return nil
    }
    AXUIElementSetMessagingTimeout(element, 0.1)
    let role = string(element, kAXRoleAttribute)
    let subrole = string(element, kAXSubroleAttribute)
    let secure =
      role.lowercased().contains("securetextfield")
      || subrole.lowercased().contains("securetextfield")
    if secure { return .init(id: id, secure: true) }
    let kind = kind(role + " " + subrole)
    // No generic window/group/static-text values: they may aggregate other inbox messages.
    // Without an app-specific current-message adapter only the focused editable field is scoped.
    if kind == .userInterface { return .init(id: id, kind: .userInterface) }
    let scoped = id == focused && role.lowercased() == "axtextarea"
    let text = scoped ? firstText(element) : ""
    let children = childElements(element).map { child -> Int in
      let identity = Int(bitPattern: CFHash(child))
      elements[identity] = child
      return identity
    }
    guard ContinuousClock.now < deadline, !Task.isCancelled else { return nil }
    return .init(
      id: id, text: text, children: children, kind: kind,
      isContentRegion: scoped)
  }

  private func kind(_ role: String) -> AccessibleContextSegment.Kind {
    let lower = role.lowercased()
    return ["toolbar", "menu", "sidebar", "outline", "list", "button", "tabgroup", "row"].contains {
      lower.contains($0)
    }
      ? .userInterface : .content
  }

  private func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    guard ContinuousClock.now < deadline, !Task.isCancelled else { return nil }
    let remaining = ContinuousClock.now.duration(to: deadline).components
    let seconds = Double(remaining.seconds) + Double(remaining.attoseconds) / 1e18
    AXUIElementSetMessagingTimeout(element, Float(min(0.1, max(0.001, seconds))))
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
      return nil
    }
    return value
  }

  private func string(_ element: AXUIElement, _ name: String) -> String {
    guard let raw = value(element, name), CFGetTypeID(raw) == CFStringGetTypeID() else { return "" }
    return (raw as? String) ?? ""
  }

  private func firstText(_ element: AXUIElement) -> String {
    for name in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute] {
      let text = string(element, name)
      if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return text }
    }
    return ""
  }

  private func childElements(_ element: AXUIElement) -> [AXUIElement] {
    var children: [AXUIElement] = []
    var seen = Set<Int>()
    for name in [kAXChildrenAttribute, kAXVisibleChildrenAttribute, kAXRowsAttribute] {
      guard let raw = value(element, name), let array = raw as? [AXUIElement] else { continue }
      for child in array.prefix(500) where seen.insert(Int(bitPattern: CFHash(child))).inserted {
        children.append(child)
      }
    }
    return children
  }
}
