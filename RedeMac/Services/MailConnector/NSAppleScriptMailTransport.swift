import Foundation
import OSLog

private let mailTransportLogger = Logger(subsystem: "app.rede.mac", category: "MailTransport")

/// Runs the fixed Mail handlers through `NSAppleScript` on one dedicated serial queue, never on
/// the main thread. Apple Developer Technical Support documents that `NSAppleScript` may run on a
/// secondary thread when access is serialized: the queue plus the single in-flight permit do that.
/// Both are process-wide and shared by every instance, so two transports can never overlap in
/// `NSAppleScript`. A call that outlives its waiter keeps the permit (state "unresponsive") and its
/// late reply is dropped, so at most one blocked worker can ever exist.
final class NSAppleScriptMailTransport: MailAppleEventTransport, @unchecked Sendable {
  private static let sharedQueue = DispatchQueue(
    label: "app.rede.mac.mail-connector.applescript", qos: .userInitiated)
  private static let sharedPermit = MailInFlightPermit()

  private let source: String
  private let isTargetRunning: (@Sendable () -> Bool)?
  private let onExecute: (@Sendable () -> Void)?
  private let queue = NSAppleScriptMailTransport.sharedQueue
  private let permit = NSAppleScriptMailTransport.sharedPermit
  /// This instance's compiled script. Only touched on the shared `queue`.
  private var script: NSAppleScript?

  /// `isTargetRunning` guards against launching Mail through an Apple event; pass nil only for a
  /// script that never addresses another app. `onExecute` runs on the queue before each call.
  init(
    source: String = MailScriptSource.text,
    isTargetRunning: (@Sendable () -> Bool)? = { MailTargetProcess.isMailRunning() },
    onExecute: (@Sendable () -> Void)? = nil
  ) {
    self.source = source
    self.isTargetRunning = isTargetRunning
    self.onExecute = onExecute
  }

  /// True while any call of any instance is still inside `NSAppleScript`.
  var isBusy: Bool { permit.isHeld }
  static var isAnyCallInFlight: Bool { sharedPermit.isHeld }

  func run(_ handler: MailHandler, args: [String], deadline: Duration) async throws
    -> MailEventReply
  {
    if let isTargetRunning, !isTargetRunning() { throw MailTransportError.mailNotRunning }
    guard permit.acquire() else { throw MailTransportError.busy }
    let outcome = await MailBoundedWait.race(deadline: deadline) { [self] in
      try await withCheckedThrowingContinuation { continuation in
        queue.async {
          defer { self.permit.release() }
          continuation.resume(with: Result { try self.execute(handler, args: args) })
        }
      }
    }
    switch outcome {
    case .value(let reply): return reply
    case .failed(let error): throw error
    case .timedOut:
      mailTransportLogger.notice("call exceeded deadline; worker keeps the permit")
      throw MailTransportError.timedOut
    case .cancelled: throw CancellationError()
    }
  }

  /// Compile-only check of the script text, on the queue. Loads Mail's terminology but sends no
  /// event; meant for the first supervised run, not for tests.
  func verifyCompiles() async -> Result<Void, MailTransportError> {
    guard permit.acquire() else { return .failure(.busy) }
    return await withCheckedContinuation { continuation in
      queue.async {
        defer { self.permit.release() }
        continuation.resume(returning: self.compileIfNeeded().map { _ in () })
      }
    }
  }

  private func compileIfNeeded() -> Result<NSAppleScript, MailTransportError> {
    if let script { return .success(script) }
    guard let candidate = NSAppleScript(source: source) else { return .failure(.compileFailed) }
    var errorInfo: NSDictionary?
    guard candidate.compileAndReturnError(&errorInfo) else { return .failure(.compileFailed) }
    script = candidate
    return .success(candidate)
  }

  private func execute(_ handler: MailHandler, args: [String]) throws -> MailEventReply {
    onExecute?()
    let compiled = try compileIfNeeded().get()
    var errorInfo: NSDictionary?
    let reply = compiled.executeAppleEvent(
      MailEventCoding.subroutineEvent(handler, args: args), error: &errorInfo)
    if let errorInfo {
      let number = (errorInfo[NSAppleScript.errorNumber] as? NSNumber)?.intValue ?? -1
      mailTransportLogger.notice("script error \(number, privacy: .public)")
      throw MailTransportError.fromScriptError(number: number)
    }
    return MailEventCoding.decode(reply)
  }
}
