import Foundation
import Synchronization

/// Failure reasons. Carries only status codes, never keys, bodies or transcripts.
public enum OnlineTranscriberError: Error, Sendable, Equatable {
  case invalidKey
  case consentWithdrawn
  case unauthorized
  case rateLimited
  case serverRejected(status: Int)
  case serverError(status: Int)
  case network
  case timedOut
  case protocolFailure
  case transcriptionFailed
  case audioConversionFailed
  case backlogOverflow
  case sessionLimitReached
  case unsupportedFile
  case fileTooLarge
  case fileUnreadable
  case invalidState
  case cancelled
}

enum SpeechEndpoint {
  static let realtimeURL = constantURL("wss://api.openai.com/v1/realtime?intent=transcription")
  static let transcriptionURL = constantURL("https://api.openai.com/v1/audio/transcriptions")
  static let liveModel = "gpt-live-transcribe"
  static let fileModel = "gpt-transcribe"

  private static func constantURL(_ string: String) -> URL {
    guard let url = URL(string: string) else { preconditionFailure("invalid constant URL") }
    return url
  }

  /// Accepts printable ASCII only, so the key can never inject header lines.
  static func validatedKey(_ raw: String) -> String? {
    let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty, key.unicodeScalars.allSatisfy({ (0x21...0x7E).contains($0.value) }) else {
      return nil
    }
    return key
  }

  /// Maps app locales ("de-DE", "zh_Hans_CN") to the codes the API accepts ("de", "zh-cn").
  static func languageCode(_ raw: String) -> String? {
    let parts = raw.lowercased().replacingOccurrences(of: "_", with: "-")
      .split(separator: "-").map(String.init)
    guard let base = parts.first, (2...3).contains(base.count),
      base.allSatisfy({ $0.isASCII && $0.isLetter })
    else { return nil }
    guard base == "zh" else { return base }
    if parts.contains("hk") { return "zh-hk" }
    if parts.contains("tw") || parts.contains("hant") { return "zh-tw" }
    return "zh-cn"
  }

  static func error(forStatus status: Int) -> OnlineTranscriberError {
    switch status {
    case 401, 403: .unauthorized
    case 413: .fileTooLarge
    case 429: .rateLimited
    case 500...599: .serverError(status: status)
    default: .serverRejected(status: status)
    }
  }

  static func ephemeralConfiguration(requestTimeout: TimeInterval) -> URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    configuration.urlCredentialStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
    configuration.waitsForConnectivity = false
    configuration.timeoutIntervalForRequest = requestTimeout
    return configuration
  }
}

/// Refuses every redirect (the Authorization header must never follow one) and
/// cancels an upload as soon as consent is withdrawn.
final class SpeechTaskDelegate: NSObject, URLSessionTaskDelegate, Sendable {
  private let allowed: (@Sendable () -> Bool)?
  private let withdrawn = Mutex(false)

  init(allowed: (@Sendable () -> Bool)? = nil) {
    self.allowed = allowed
  }

  var wasWithdrawn: Bool { withdrawn.withLock { $0 } }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
    totalBytesSent: Int64, totalBytesExpectedToSend: Int64
  ) {
    guard let allowed, !allowed() else { return }
    withdrawn.withLock { $0 = true }
    task.cancel()
  }
}
