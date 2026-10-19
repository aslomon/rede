import AppKit
import ApplicationServices
import Foundation

/// Reads (and, only when asked, requests) the Automation grant for Mail. Splitting "check" from
/// "ask" keeps the system prompt out of dictation: only the settings toggle may pass `askUser`.
protocol MailAutomationPermissionChecking: Sendable {
  func state(askUser: Bool) async -> MailAutomationState
}

enum MailTargetProcess {
  static let bundleIdentifier = "com.apple.mail"

  /// A pure process-table query. No Apple event, no launch, no activation.
  static func isMailRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
  }
}

struct SystemMailAutomationPermission: MailAutomationPermissionChecking {
  func state(askUser: Bool) async -> MailAutomationState {
    // Asking a stopped app would either fail or tempt a launch; report it instead.
    guard MailTargetProcess.isMailRunning() else { return .mailNotRunning }
    return await withCheckedContinuation { continuation in
      // With askUser the call blocks until the person answers the system prompt.
      DispatchQueue.global(qos: .userInitiated).async {
        continuation.resume(returning: Self.determine(askUser: askUser))
      }
    }
  }

  static func state(forStatus status: OSStatus) -> MailAutomationState {
    switch status {
    case noErr: return .granted
    case -1743: return .denied
    case -600: return .mailNotRunning
    default: return .unknown  // includes -1744: consent still undecided
    }
  }

  private static func determine(askUser: Bool) -> MailAutomationState {
    let target = NSAppleEventDescriptor(bundleIdentifier: MailTargetProcess.bundleIdentifier)
    guard let address = target.aeDesc else { return .unknown }
    let status = AEDeterminePermissionToAutomateTarget(
      address, AEEventClass(typeWildCard), AEEventID(typeWildCard), askUser)
    return state(forStatus: status)
  }
}
