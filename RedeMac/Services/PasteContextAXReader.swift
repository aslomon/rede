import AppKit
import ApplicationServices

/// Best-effort reads from a known target app. The deadline covers the entire group of AX
/// messages, and the remaining time is applied to each specific app or element object.
@MainActor
struct PasteContextAXReader {
  static let maxValueLength = 20_000
  let deadline = ContinuousClock.now + .milliseconds(100)

  static func read(pid: pid_t) -> (windowTitle: String?, elementRole: String?, isSecureField: Bool)
  {
    guard pid > 0 else { return (nil, nil, false) }
    let trusted = AXIsProcessTrusted()
    guard trusted else { return (nil, nil, isSensitiveTarget(verifiedSecureField: nil, accessibilityTrusted: trusted)) }
    let reader = Self()
    let app = AXUIElementCreateApplication(pid)
    let element = reader.element(app, kAXFocusedUIElementAttribute, pid: pid)
    let field = element.flatMap { reader.roleAndSecurity(of: $0) }
    let sensitive = isSensitiveTarget(verifiedSecureField: field?.isSecure, accessibilityTrusted: trusted)
    guard !sensitive else { return (nil, field?.role, true) }
    let window = reader.element(app, kAXFocusedWindowAttribute, pid: pid)
    let title = window.flatMap { reader.string($0, kAXTitleAttribute) }?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return (title?.isEmpty == false ? title : nil, field?.role, false)
  }

  /// Focused value for the opt-in improvement diff. A secure or unverified field is skipped.
  static func readFocusedValue(pid: pid_t) -> String? {
    guard AXIsProcessTrusted(), pid > 0 else { return nil }
    let reader = Self()
    let app = AXUIElementCreateApplication(pid)
    guard let element = reader.element(app, kAXFocusedUIElementAttribute, pid: pid),
      let field = reader.roleAndSecurity(of: element), !field.isSecure,
      field.role.localizedCaseInsensitiveContains("textfield")
        || field.role.localizedCaseInsensitiveContains("textarea"),
      let value = reader.string(element, kAXValueAttribute),
      value.utf16.count <= maxValueLength
    else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  func nonSecureFocusedElement(_ app: AXUIElement, pid: pid_t) -> AXUIElement? {
    guard let focused = element(app, kAXFocusedUIElementAttribute, pid: pid),
      let field = roleAndSecurity(of: focused), !field.isSecure else { return nil }
    return focused
  }

  private func roleAndSecurity(of element: AXUIElement) -> (role: String, isSecure: Bool)? {
    guard let role = string(element, kAXRoleAttribute), !role.isEmpty else { return nil }
    if Self.isSecureFieldRole(role: role, subrole: nil) { return (role, true) }

    let subrole: String?
    switch readAttribute(element, kAXSubroleAttribute) {
    case (.success, let value):
      guard let string = Self.stringValue(value) else { return nil }
      subrole = string
    case (.attributeUnsupported, _), (.noValue, _):
      subrole = nil
    default:
      return nil
    }
    return (role, Self.isSecureFieldRole(role: role, subrole: subrole))
  }

  /// A password field can carry the marker on its role or its subrole.
  nonisolated static func isSecureFieldRole(role: String?, subrole: String?) -> Bool {
    let marker = "securetextfield"
    return (role ?? "").lowercased().contains(marker)
      || (subrole ?? "").lowercased().contains(marker)
  }

  /// Losing metadata during an authorized capture must not authorize sensitive features.
  /// With no Accessibility grant, ordinary dictation still follows its existing archive policy.
  nonisolated static func isSensitiveTarget(verifiedSecureField: Bool?, accessibilityTrusted: Bool) -> Bool {
    verifiedSecureField ?? accessibilityTrusted
  }

  func element(_ source: AXUIElement, _ attribute: String, pid: pid_t) -> AXUIElement? {
    guard let value = value(source, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    let element = unsafeDowncast(value, to: AXUIElement.self)
    var elementPID: pid_t = 0
    guard AXUIElementGetPid(element, &elementPID) == .success, elementPID == pid else { return nil }
    return element
  }

  func string(_ element: AXUIElement, _ attribute: String) -> String? {
    Self.stringValue(value(element, attribute))
  }

  private static func stringValue(_ value: CFTypeRef?) -> String? {
    guard let value, CFGetTypeID(value) == CFStringGetTypeID() else { return nil }
    return unsafeDowncast(value, to: CFString.self) as String
  }

  func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    let (result, value) = readAttribute(element, attribute)
    return result == .success ? value : nil
  }

  private func readAttribute(_ element: AXUIElement, _ attribute: String) -> (AXError, CFTypeRef?) {
    let remaining = ContinuousClock.now.duration(to: deadline).components
    let seconds = Double(remaining.seconds) + Double(remaining.attoseconds) / 1e18
    guard seconds >= 0.001,
      AXUIElementSetMessagingTimeout(element, Float(seconds)) == .success else { return (.cannotComplete, nil) }
    var value: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    return (result, value)
  }
}
