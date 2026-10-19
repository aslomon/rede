import ApplicationServices
import Foundation

/// Confined to one capture worker. Metadata is read before policy authorizes a text read.
final class AccessibilityContextReader {
  let deadline: ContinuousClock.Instant

  init(deadline: ContinuousClock.Instant) { self.deadline = deadline }

  func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    guard setTimeout(element) else { return nil }
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
    return result
  }

  func facts(
    _ element: AXUIElement, focused: Bool = false,
    ancestors: [String] = [], insideRegion: Bool = false
  ) -> AXNodeFacts {
    var facts = AXNodeFacts(role: string(element, kAXRoleAttribute),
      subrole: string(element, kAXSubroleAttribute), focused: focused,
      ancestorRoles: ancestors, insideContentRegion: insideRegion)
    guard ContentScopePolicy.classify(facts) != .interface else { return facts }
    facts.roleDescription = string(element, kAXRoleDescriptionAttribute)
    facts.identifier = string(element, kAXIdentifierAttribute)
    facts.domClasses = (value(element, "AXDOMClassList") as? [String]) ?? []
    guard ContentScopePolicy.classify(facts) != .interface else { return facts }
    facts.editable = (value(element, kAXIsEditableAttribute) as? Bool) == true
    if focused && !facts.editable && setTimeout(element) {
      var settable = DarwinBoolean(false)
      if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success {
        facts.editable = settable.boolValue
      }
    }
    return facts
  }

  func scopedFocusedFacts(_ element: AXUIElement) -> AXNodeFacts {
    var facts = facts(element, focused: true)
    var next = parent(element)
    var seen: Set<Int> = [Int(bitPattern: CFHash(element))]
    for _ in 0..<12 {
      guard let ancestor = next else { break }
      guard seen.insert(Int(bitPattern: CFHash(ancestor))).inserted else { break }
      let parentFacts = self.facts(ancestor)
      facts.ancestorRoles += [parentFacts.role, parentFacts.subrole] + parentFacts.domClasses
      if parentFacts.role == "AXWindow" || parentFacts.role == "AXApplication" { break }
      next = parent(ancestor)
    }
    if ContinuousClock.now >= deadline { facts.role = ""; facts.editable = false }
    return facts
  }

  func parent(_ element: AXUIElement) -> AXUIElement? {
    guard let raw = value(element, kAXParentAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
    return unsafeBitCast(raw, to: AXUIElement.self)
  }

  func children(_ element: AXUIElement) -> [AXUIElement] {
    var result: [AXUIElement] = []
    var seen = Set<Int>()
    for name in [kAXChildrenAttribute, kAXVisibleChildrenAttribute] {
      guard let array = value(element, name) as? [AXUIElement] else { continue }
      for child in array.prefix(500) where seen.insert(Int(bitPattern: CFHash(child))).inserted {
        result.append(child)
      }
    }
    return Array(result.prefix(500))
  }

  func text(_ element: AXUIElement, limit: Int = 128_000) -> (text: String, omitted: Int) {
    let direct = string(element, kAXValueAttribute)
    let total = max(direct.utf16.count, (value(element, kAXNumberOfCharactersAttribute) as? Int) ?? 0)
    return AccessibleTextExpansion.read(initial: direct, totalUTF16: total, limit: limit) { range in
      guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
      return rangeText(element, range: CFRange(location: range.location, length: range.length))
    }
  }

  private func rangeText(_ element: AXUIElement, range: CFRange) -> String? {
    var range = range
    guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
    for name in [kAXAttributedStringForRangeParameterizedAttribute, kAXStringForRangeParameterizedAttribute] {
      guard setTimeout(element) else { return nil }
      var raw: CFTypeRef?
      guard AXUIElementCopyParameterizedAttributeValue(element, name as CFString, parameter, &raw) == .success
      else { continue }
      if let attributed = raw as? NSAttributedString { return attributed.string }
      if let string = raw as? String { return string }
    }
    return nil
  }

  private func string(_ element: AXUIElement, _ name: String) -> String {
    guard let raw = value(element, name) else { return "" }
    if let attributed = raw as? NSAttributedString { return attributed.string }
    return (raw as? String) ?? ""
  }

  private func setTimeout(_ element: AXUIElement) -> Bool {
    guard ContinuousClock.now < deadline, !Task.isCancelled else { return false }
    let remaining = ContinuousClock.now.duration(to: deadline).components
    let seconds = Double(remaining.seconds) + Double(remaining.attoseconds) / 1e18
    AXUIElementSetMessagingTimeout(element, Float(min(0.1, max(0.001, seconds))))
    return true
  }
}
