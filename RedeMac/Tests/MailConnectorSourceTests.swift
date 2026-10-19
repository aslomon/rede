import XCTest

@testable import Rede

/// Build-time guards: the Automation usage string and entitlement must exist, the fixed script
/// must stay read-only, and the connector sources must stay free of shell, UI and logging leaks.
final class MailConnectorSourceTests: XCTestCase {

  private var repoRoot: URL {
    URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
  }

  private func text(_ relative: String) throws -> String {
    try String(contentsOf: repoRoot.appendingPathComponent(relative), encoding: .utf8)
  }

  private func plist(_ relative: String) throws -> [String: Any] {
    let data = try Data(contentsOf: repoRoot.appendingPathComponent(relative))
    return try XCTUnwrap(
      PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
  }

  // MARK: - Usage description and entitlement

  func testInfoPlistExplainsWhyAppleEventsAreSentInGerman() throws {
    let info = try plist("RedeMac/Resources/Info.plist")
    let usage = try XCTUnwrap(info["NSAppleEventsUsageDescription"] as? String)

    XCTAssertGreaterThan(usage.count, 40)
    XCTAssertTrue(usage.contains("Mail"))
    XCTAssertTrue(usage.contains("geöffnet"), "names the currently opened thread")
    XCTAssertTrue(usage.lowercased().contains("kontext"))
    XCTAssertNotNil(info["NSMicrophoneUsageDescription"], "existing usage string is untouched")
  }

  func testEntitlementsAllowAppleEventsWithoutWideningAnythingElse() throws {
    let entitlements = try plist("RedeMac/Resources/RedeMac.entitlements")

    XCTAssertEqual(entitlements["com.apple.security.automation.apple-events"] as? Bool, true)
    XCTAssertEqual(entitlements["com.apple.security.app-sandbox"] as? Bool, false)
    XCTAssertEqual(
      Set(entitlements.keys),
      [
        "com.apple.security.app-sandbox", "com.apple.security.device.audio-input",
        "com.apple.security.network.client", "com.apple.security.automation.apple-events",
      ])
  }

  /// XcodeGen rewrites RedeMac.entitlements from project.yml, so the key must live there too or
  /// the next `xcodegen generate` silently drops it.
  func testProjectYAMLDeclaresTheEntitlementXcodeGenRegenerates() throws {
    let yaml = try text("RedeMac/project.yml")
    let lines = yaml.components(separatedBy: "\n")
    let anchor = try XCTUnwrap(lines.firstIndex { $0.contains("entitlements:") })
    let properties = try XCTUnwrap(lines[anchor...].firstIndex { $0.contains("properties:") })
    let declared = lines[properties...].prefix(8).map { $0.trimmingCharacters(in: .whitespaces) }

    XCTAssertTrue(declared.contains("com.apple.security.automation.apple-events: true"))
    XCTAssertTrue(declared.contains("com.apple.security.app-sandbox: false"), "sandbox stays off")
  }

  // MARK: - The fixed script

  private var script: String { MailScriptSource.text }

  private func body(ofHandler name: String) throws -> String {
    let start = try XCTUnwrap(script.range(of: "on \(name)("), "missing handler \(name)")
    let end = try XCTUnwrap(
      script.range(of: "end \(name)", range: start.upperBound..<script.endIndex))
    return String(script[start.lowerBound..<end.upperBound])
  }

  func testScriptDefinesExactlyTheDocumentedMailHandlers() throws {
    for handler in MailHandler.allCases {
      XCTAssertTrue(script.contains("on \(handler.scriptName)(args)"), handler.rawValue)
    }
    let defined = script.components(separatedBy: "\n").filter {
      let line = $0.trimmingCharacters(in: .whitespaces)
      return line.hasPrefix("on ") && line.contains("(")
    }
    XCTAssertEqual(defined.count, MailHandler.allCases.count + 7, "seven local helpers")
    XCTAssertEqual(
      MailHandler.allCases.map(\.scriptName), MailHandler.allCases.map { $0.rawValue.lowercased() })
  }

  func testScriptOnlyReadsAndNeverSendsMarksMovesOrActivates() {
    let forbidden = [
      "send ", "delete ", "activate", "move ", "forward ", "open ", "launch", "quit",
      "set read", "set flag", "set junk", "set deleted", "set background", "make new", "save ",
      "reply to message",
      "source of", "attachment", "password", "account", "do shell script", "run script",
      "System Events", "keystroke", "click", "osascript", "display dialog",
    ]
    let lowered = script.lowercased()
    for token in forbidden {
      XCTAssertFalse(lowered.contains(token.lowercased()), "script contains \(token)")
    }
    // The only property-style assignment allowed is appending to a local list.
    let propertyWrite = #"\bset\s+(?!end\s+of\b)[\w ]+?\s+of\s+\S+\s+to\b"#
    XCTAssertNil(lowered.range(of: propertyWrite, options: .regularExpression))
  }

  func testMessageContentIsReadInTheBodiesHandlerAlone() throws {
    XCTAssertEqual(script.components(separatedBy: "content of").count - 1, 1)
    XCTAssertTrue(try body(ofHandler: "bodiesbatch").contains("content of"))
    XCTAssertEqual(script.components(separatedBy: "outgoing messages").count - 1, 1)
    XCTAssertTrue(try body(ofHandler: "outgoingmeta").contains("outgoing messages"))
    XCTAssertFalse(try body(ofHandler: "outgoingmeta").contains("content"))
    XCTAssertEqual(script.components(separatedBy: "all headers").count - 1, 1)
    XCTAssertTrue(try body(ofHandler: "headersbatch").contains("all headers"))
  }

  func testEveryTellTargetsMailByBundleIDInsideATwoSecondTimeout() throws {
    let tells = script.components(separatedBy: "tell application")
    XCTAssertEqual(tells.count - 1, 8, "five handlers plus three helpers")
    for part in tells.dropFirst() {
      XCTAssertTrue(part.hasPrefix(" id \"com.apple.mail\""))
    }
    XCTAssertEqual(script.components(separatedBy: "with timeout of 2 seconds").count - 1, 5)
    XCTAssertEqual(script.components(separatedBy: "end timeout").count - 1, 5)
    XCTAssertEqual(MailTargetProcess.bundleIdentifier, "com.apple.mail")
  }

  func testScriptHasNoInterpolationPoints() {
    XCTAssertFalse(script.contains("\\("), "no Swift interpolation survives into the source")
    XCTAssertFalse(script.contains("run script"))
  }

  // MARK: - Connector sources

  private func connectorSources() throws -> [(String, String)] {
    let directory = repoRoot.appendingPathComponent("RedeMac/Services/MailConnector")
    let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
      .filter { $0.hasSuffix(".swift") }.sorted()
    XCTAssertGreaterThan(names.count, 15)
    return try names.map {
      ($0, try String(contentsOf: directory.appendingPathComponent($0), encoding: .utf8))
    }
  }

  func testConnectorSourcesSpawnNoProcessAndNeverTouchTheUI() throws {
    let forbidden = [
      "NSTask",  // plus a word-boundary `Process(` check below
      "osascript", "NSWorkspace", ".activate(", "launchApplication",
      "openApplication", "NSEvent", "CGEvent", "AXUIElement", "print(", "NSLog(", "ScriptingBridge",
      "FileManager", "SecureFileWriter", "UserDefaults", "URLSession",
    ]
    for (name, source) in try connectorSources() {
      for token in forbidden {
        XCTAssertFalse(source.contains(token), "\(name) contains \(token)")
      }
      XCTAssertNil(source.range(of: #"\bProcess\("#, options: .regularExpression), name)
    }
  }

  func testLogCallsNeverMentionMailContent() throws {
    let contentTerms = [
      ".subject", ".sender", ".text", ".body", "recipients", "windowTitle", "args",
    ]
    let call = try NSRegularExpression(
      pattern: #"[lL]ogger\.(notice|info|error|debug|fault|warning)\("#)
    var inspected = 0
    for (name, source) in try connectorSources() {
      let whole = NSRange(source.startIndex..., in: source)
      for match in call.matches(in: source, range: whole) {
        let start = source.index(source.startIndex, offsetBy: match.range.location)
        let tail = source[start...].prefix(300)
        let statement = tail.components(separatedBy: "\n\n").first ?? ""
        inspected += 1
        for term in contentTerms {
          XCTAssertFalse(statement.contains(term), "\(name): log call mentions \(term)")
        }
      }
    }
    XCTAssertGreaterThanOrEqual(inspected, 4, "the guard actually saw the log calls")
  }

  func testEveryConnectorFileStaysUnder300Lines() throws {
    for (name, source) in try connectorSources() {
      XCTAssertLessThanOrEqual(source.components(separatedBy: "\n").count, 300, name)
    }
  }
}
