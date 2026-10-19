import Foundation
import Observation

/// Forwards the two Apple Mail gestures to `AppState` and tracks that they are running.
///
/// The system Automation prompt is a consequence of an explicit "on" gesture only, so exactly one
/// path reaches `setEnabled`: `userSet`, called from the Toggle's setter. Nothing here is called
/// from `.task`, `onAppear` or `onChange`, and `check` can never switch the connector on.
@MainActor
@Observable
final class MailConnectorSettingsController {
  private let setEnabled: @MainActor (Bool) async -> Void
  private let checkAccess: @MainActor () async -> Void

  /// The value the user just chose while the facade call is still running. Keeps the switch from
  /// snapping back during a system prompt.
  private(set) var pendingEnabled: Bool?
  private(set) var isChecking = false

  init(
    setEnabled: @escaping @MainActor (Bool) async -> Void,
    checkAccess: @escaping @MainActor () async -> Void
  ) {
    self.setEnabled = setEnabled
    self.checkAccess = checkAccess
  }

  var isPending: Bool { pendingEnabled != nil }

  func displayedEnabled(stored: Bool) -> Bool { pendingEnabled ?? stored }

  /// One gesture at a time: a second tap while a prompt is open is ignored, not queued.
  func userSet(_ enabled: Bool) async {
    guard pendingEnabled == nil, !isChecking else { return }
    pendingEnabled = enabled
    await setEnabled(enabled)
    pendingEnabled = nil
  }

  /// The non-prompting read behind "zugriff prüfen".
  func check() async {
    guard pendingEnabled == nil, !isChecking else { return }
    isChecking = true
    await checkAccess()
    isChecking = false
  }
}
