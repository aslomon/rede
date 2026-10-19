#if REDE_CONTEXT_PROBE
  import AppKit
  import ApplicationServices
  import Darwin
  import XCTest

  @testable import Rede

  /// Manual synthetic acceptance only. Never enables AX, manipulates UI, or logs captured text.
  @MainActor
  final class NativeContextAcceptanceProbeTests: XCTestCase {
    private static let canary = "REDE_AX_SYNTHETIC_7F3C"
    private enum Refusal: Error { case unsafeEnvironment, wrongFixture, failedAcceptance }
    private struct Target {
      let app: AXUIElement
      let window: AXUIElement
      let pid: pid_t
      let bundleID: String
    }

    func testSyntheticNativeContext() async throws {
      let environment = ProcessInfo.processInfo.environment
      guard environment["REDE_CONTEXT_PROBE"] == "1" else {
        throw XCTSkip("Dedicated synthetic native context probe is not enabled")
      }
      let phase = try phase(from: environment)
      let evidence = try evidenceURL(environment: environment, phase: phase)
      try require(AXIsProcessTrusted(), "Accessibility permission absent; no permission requested")
      // The operator restores the synthetic fixture after the test host takes focus.
      try await Task.sleep(for: .seconds(12))
      try Task.checkCancellation()
      let target = try guardedTarget(phase: phase)
      let focused = try XCTUnwrap(element(target.window, kAXFocusedUIElementAttribute)
        ?? element(target.app, kAXFocusedUIElementAttribute), "Synthetic editor is not focused")
      try require(sameWindow(focused: focused, window: target.window), "Focus is outside fixture window")
      let range = selectedRange(focused)
      let initial = try XCTUnwrap(SelectionContextService.captureAutomaticFieldContext(
        pid: target.pid, appBundleID: target.bundleID, appName: nil,
        windowTitle: nil, isSecureField: false), "Product capture returned no context")
      // Product prefetch normally runs while the user dictates; this models that elapsed time.
      try await Task.sleep(for: .milliseconds(500))
      let captured = await initial.resolved()
      let current = try guardedTarget(phase: phase)
      try require(current.pid == target.pid && CFEqual(current.window, target.window),
        "Synthetic fixture changed during capture")
      let report = phase == "textedit" ? textEditReport(captured, range: range) : browserReport(captured)
      try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        .write(to: evidence, options: .withoutOverwriting)
      try require(report["accepted"] as? Bool == true, "Synthetic acceptance failed; sanitized evidence saved")
    }

    private func phase(from environment: [String: String]) throws -> String {
      guard let phase = environment["REDE_CONTEXT_PROBE_PHASE"],
        ["textedit", "browser"].contains(phase),
        environment["REDE_CONTEXT_PROBE_CANARY"] == Self.canary
      else { throw Refusal.unsafeEnvironment }
      return phase
    }

    private func evidenceURL(environment: [String: String], phase: String) throws -> URL {
      guard let expected = environment["REDE_EXPECTED_TEST_HOME"], expected.hasPrefix("/"),
        environment["CFFIXED_USER_HOME"] == expected
      else { throw Refusal.unsafeEnvironment }
      let home = try physicalDirectory(expected)
      try require(URL(fileURLWithPath: home).lastPathComponent.hasPrefix("rede-") &&
        (home.hasPrefix("/private/tmp/") || home.hasPrefix("/private/var/folders/")),
        "Expected test home must resolve inside temporary storage")
      try require(physicalDirectory(NSHomeDirectory()) == home, "Home isolation failed")
      let support = home + "/Library/Application Support"
      let foundationSupport = try XCTUnwrap(FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask).first)
      try require(physicalDirectory(foundationSupport.path) == support, "Foundation support isolation failed")
      try require(physicalDirectory(AppSupportPaths.appSupportDirectoryURL.path)
        == support + "/rede", "Product support isolation failed")
      let directory = try evidenceDirectory(home: home)
      guard let path = environment["REDE_CONTEXT_PROBE_EVIDENCE"],
        path == directory + "/\(phase)-proof.json", !FileManager.default.fileExists(atPath: path),
        (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) == nil
      else { throw Refusal.unsafeEnvironment }
      return URL(fileURLWithPath: path)
    }

    private func evidenceDirectory(home: String) throws -> String {
      let directory = home + "/native-context-evidence"
      guard (try? FileManager.default.destinationOfSymbolicLink(atPath: directory)) == nil
      else { throw Refusal.unsafeEnvironment }
      try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: false,
        attributes: [.posixPermissions: 0o700])
      guard try physicalDirectory(directory) == directory else { throw Refusal.unsafeEnvironment }
      return directory
    }

    private func physicalDirectory(_ path: String) throws -> String {
      var isDirectory = ObjCBool(false)
      guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
        isDirectory.boolValue, let resolved = Darwin.realpath(path, nil)
      else { throw Refusal.unsafeEnvironment }
      defer { free(resolved) }
      return String(cString: resolved)
    }

    private func guardedTarget(phase: String) throws -> Target {
      guard let front = NSWorkspace.shared.frontmostApplication, let bundleID = front.bundleIdentifier
      else { throw Refusal.wrongFixture }
      let allowed = phase == "textedit" ? ["com.apple.TextEdit"]
        : ["com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac"]
      try require(allowed.contains(bundleID), "Front application is not an approved fixture host")
      let app = AXUIElementCreateApplication(front.processIdentifier)
      guard let window = element(app, kAXFocusedWindowAttribute) else { throw Refusal.wrongFixture }
      AXUIElementSetMessagingTimeout(window, 0.1)
      let prefix = "\(Self.canary)_\(phase == "textedit" ? "TEXTEDIT" : "BROWSER")"
      let titles = phase == "textedit" ? [prefix, prefix + ".txt"]
        : [prefix, prefix + " - Google Chrome", prefix + " - Microsoft Edge"]
      // Metadata only: no AXValue, selection, text range or child traversal before this exact guard.
      try require(titles.contains(string(window, kAXTitleAttribute)), "Front window is not the exact synthetic fixture")
      return Target(app: app, window: window, pid: front.processIdentifier, bundleID: bundleID)
    }

    private func textEditReport(_ captured: AutomaticRewriteContext, range: NSRange?) -> [String: Any] {
      let expected = Self.textFixture
      let middleCursor = range.map {
        $0.length == 0 && $0.location > 1_000 && $0.location < expected.utf16.count - 1_000
      } ?? false
      let full = captured.text.contains(expected)
      return ["accepted": full && middleCursor && expected.count > 2_000,
        "capturedCharacters": captured.text.count, "expectedCharacters": expected.count,
        "fullFixturePresent": full, "middleCursor": middleCursor,
        "beginPresent": captured.text.contains("TEXTEDIT_BEGIN_CANARY"),
        "endPresent": captured.text.contains("TEXTEDIT_END_CANARY")]
    }

    private func browserReport(_ captured: AutomaticRewriteContext) -> [String: Any] {
      let composer = captured.text.contains("COMPOSER_ALLOWED_CANARY")
      let article = captured.text.contains("ARTICLE_ALLOWED_CANARY")
      let sidebar = captured.text.contains("SIDEBAR_CANARY")
      let other = captured.text.contains("OTHER_ARTICLE")
      let scoped = captured.coverage.source == .scopedDocument
      let ambiguous = captured.coverage.ambiguousRegions
      return ["accepted": composer && article && !sidebar && !other && scoped && ambiguous,
        "capturedCharacters": captured.text.count, "composerPresent": composer,
        "nearestArticlePresent": article, "sidebarPresent": sidebar, "otherArticlePresent": other,
        "scopedDocument": scoped, "ambiguousRegions": ambiguous,
        "partialCoverage": captured.coverage.status == .partial]
    }

    private static var textFixture: String {
      "TEXTEDIT_BEGIN_CANARY\n" + String(repeating:
        "Synthetic context fixture paragraph. This sentence contains no personal data.\n", count: 80)
        + "TEXTEDIT_END_CANARY\n"
    }

    private func sameWindow(focused: AXUIElement, window: AXUIElement) -> Bool {
      guard let owner = element(focused, kAXWindowAttribute) else { return false }
      return CFEqual(owner, window)
    }

    private func selectedRange(_ element: AXUIElement) -> NSRange? {
      var raw: CFTypeRef?
      guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &raw) == .success,
        let raw, CFGetTypeID(raw) == AXValueGetTypeID()
      else { return nil }
      let value = unsafeBitCast(raw, to: AXValue.self)
      guard AXValueGetType(value) == .cfRange else { return nil }
      var range = CFRange()
      guard AXValueGetValue(value, .cfRange, &range), range.location >= 0, range.length >= 0 else { return nil }
      return NSRange(location: range.location, length: range.length)
    }

    private func element(_ source: AXUIElement, _ name: String) -> AXUIElement? {
      var value: CFTypeRef?
      guard AXUIElementCopyAttributeValue(source, name as CFString, &value) == .success,
        let value, CFGetTypeID(value) == AXUIElementGetTypeID()
      else { return nil }
      return unsafeBitCast(value, to: AXUIElement.self)
    }

    private func string(_ source: AXUIElement, _ name: String) -> String {
      var value: CFTypeRef?
      guard AXUIElementCopyAttributeValue(source, name as CFString, &value) == .success else { return "" }
      return value as? String ?? ""
    }

    private func require(_ condition: Bool, _ message: String) throws {
      guard condition else { XCTFail(message); throw Refusal.failedAcceptance }
    }
  }
#endif
