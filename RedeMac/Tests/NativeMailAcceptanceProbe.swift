#if REDE_CONTEXT_PROBE
  import AppKit
  import ApplicationServices
  import Darwin
  import XCTest

  @testable import Rede

  /// Supervised synthetic S2 only. Never prompts, manipulates Mail, or logs captured content.
  @MainActor
  final class NativeMailAcceptanceProbeTests: XCTestCase {
    private static let canary = "REDE_SYNTHETIC_MAIL_S2_7F3C"
    private enum Refusal: Error { case unsafeEnvironment, failedAcceptance }
    private final class CallCounter: @unchecked Sendable {
      private let lock = NSLock()
      private var count = 0
      func increment() { lock.withLock { count += 1 } }
      var value: Int { lock.withLock { count } }
    }

    func testSyntheticNativeMailS2() async throws {
      let environment = ProcessInfo.processInfo.environment
      guard environment["REDE_MAIL_PROBE"] == "1" else {
        throw XCTSkip("Dedicated synthetic Mail acceptance is not enabled")
      }
      executionTimeAllowance = 25
      do {
        try require(environment["REDE_MAIL_PROBE_CANARY"] == Self.canary, "Fixture canary missing")
        let evidence = try evidenceURL(environment: environment, phase: "mail-s2")
        try require(AXIsProcessTrusted(), "AX permission absent; refusing without a prompt")
        let permission = await MailBoundedWait.race(deadline: .seconds(1)) {
          await SystemMailAutomationPermission().state(askUser: false)
        }
        if case .cancelled = permission { throw CancellationError() }
        guard case .value(.granted) = permission else {
          throw Refusal.failedAcceptance
        }
        // The operator restores the synthetic fixture after the test host takes focus.
        try await Task.sleep(for: .seconds(12))
        try Task.checkCancellation()
        let target = try guardedViewer()
        let facts = AXMailWindowFacts.capture(pid: target.pid, expectedTitle: Self.canary, quote: "")
        try require(facts.kind == .viewer, "Actual product AX facts are not viewer-bound")
        let counter = CallCounter()
        let connector = MailConnector(transport: NSAppleScriptMailTransport(onExecute: { counter.increment() }),
          isEnabled: { true })
        let outcome = await connector.capture(front: facts, deadline: .seconds(3))
        guard case .captured(let snapshot) = outcome else { throw Refusal.failedAcceptance }
        let current = try guardedViewer()
        try require(current.pid == target.pid && CFEqual(current.window, target.window),
          "Synthetic Mail viewer changed during capture")
        try validate(snapshot)
        let report = try await storeProof(snapshot: snapshot, evidence: evidence, counter: counter)
        try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
          .write(to: evidence, options: .withoutOverwriting)
      } catch let cancellation as CancellationError {
        throw cancellation
      } catch {
        XCTFail("Synthetic Mail S2 refused or failed; no raw error or captured content is logged")
        throw Refusal.failedAcceptance
      }
    }

    private func guardedViewer() throws -> (pid: pid_t, window: AXUIElement) {
      guard let front = NSWorkspace.shared.frontmostApplication,
        front.bundleIdentifier == "com.apple.mail"
      else { throw Refusal.failedAcceptance }
      let app = AXUIElementCreateApplication(front.processIdentifier)
      var raw: CFTypeRef?
      guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &raw) == .success,
        let raw, CFGetTypeID(raw) == AXUIElementGetTypeID()
      else { throw Refusal.failedAcceptance }
      let window = unsafeBitCast(raw, to: AXUIElement.self)
      AXUIElementSetMessagingTimeout(window, 0.1)
      var title: CFTypeRef?
      guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title) == .success,
        title as? String == Self.canary
      else { throw Refusal.failedAcceptance }
      return (front.processIdentifier, window)
    }

    private var expectedIDs: Set<String> {
      Set((1...6).map { String(format: "rede-s2-chain-%02d@fixtures.invalid", $0) })
    }

    private func validate(_ snapshot: MailThreadSnapshot) throws {
      let ids = Set(snapshot.messages.map(\.messageID))
      let allIDs = Set(snapshot.componentIDs + snapshot.storedAncestors.map(\.messageID))
      let expected = expectedIDs
      try require(snapshot.messages.count == 6 && ids == expected && allIDs.isSubset(of: expected),
        "Snapshot contains unexpected or missing synthetic IDs; refusing persistence")
      try require(snapshot.seedMessageIDs == ["rede-s2-chain-06@fixtures.invalid"]
        && snapshot.persistenceEligible && snapshot.storedAncestors.isEmpty,
        "Snapshot does not match the exact selected synthetic seed")
      for (index, id) in expected.sorted().enumerated() {
        guard let message = snapshot.messages.first(where: { $0.messageID == id }) else {
          throw Refusal.failedAcceptance
        }
        let canary = String(format: "CHAIN_BODY_%02d_", index + 1) + Self.canary
        try require(message.text.contains(canary) && message.subject.contains(Self.canary)
          && MailIdentity.normalizedAddress(message.sender)?.hasSuffix("@fixtures.invalid") == true,
          "Synthetic content guard failed; refusing persistence")
        try require(!message.text.contains("UNLINKED_DECOY_BODY_")
          && !message.text.contains("UNRELATED_BODY_"), "Excluded decoy content captured")
      }
    }

    private func storeProof(snapshot: MailThreadSnapshot, evidence: URL, counter: CallCounter) async throws
      -> [String: Any] {
      let root = evidence.deletingLastPathComponent().appendingPathComponent("mail-s2-store")
      try require(!FileManager.default.fileExists(atPath: root.path)
        && (try? FileManager.default.destinationOfSymbolicLink(atPath: root.path)) == nil,
        "Isolated Mail store must be fresh")
      let calls = counter.value
      let store = MailMemoryStore(rootURL: root, isEnabled: { true })
      let inserted = await store.upsert(snapshot)
      try require(inserted.disposition == .stored, "Isolated snapshot was not stored")
      try await store.flush()
      let reopened = MailMemoryStore(rootURL: root, isEnabled: { true })
      let records = await reopened.messages(ids: Array(expectedIDs))
      let ancestors = await reopened.messages(ids: Array(expectedIDs.subtracting(snapshot.seedMessageIDs)))
      try require(records.count == 6 && Set(records.map(\.messageID)) == expectedIDs,
        "Isolated reopen did not return exactly six synthetic records")
      try require(ancestors.count == 5 && Set(ancestors.map(\.messageID))
        == expectedIDs.subtracting(snapshot.seedMessageIDs), "Stored ancestors differ from fixture")
      try require(counter.value == calls && calls > 0, "Store lookup made an unexpected connector call")
      return ["accepted": true, "capturedMessages": snapshot.messages.count,
        "reopenedMessages": records.count, "storedAncestors": ancestors.count,
        "decoysExcluded": true, "unknownIDsPersisted": false,
        "transportCalls": calls, "transportCallsDuringStoreLookup": counter.value - calls,
        "viewerSelected": snapshot.coverage.binding == .viewerSelected,
        "closedReferenceSet": snapshot.coverage.completeness == .closedSet,
        "automation": snapshot.coverage.automation.rawValue,
        "storeDisposition": "stored"]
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
      guard let path = environment["REDE_MAIL_PROBE_EVIDENCE"],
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

    private func require(_ condition: Bool, _ message: String) throws {
      guard condition else { XCTFail(message); throw Refusal.failedAcceptance }
    }
  }
#endif
