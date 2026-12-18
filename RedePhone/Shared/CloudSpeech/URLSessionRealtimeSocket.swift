import Foundation

/// The production websocket: ephemeral session (no cache, cookies or credential storage),
/// bearer key in the header only, redirects refused.
final class URLSessionRealtimeSocket: RealtimeSocket {
  private let session: URLSession
  private let task: URLSessionWebSocketTask
  private let delegate = SpeechTaskDelegate()

  init(key: String) {
    session = URLSession(configuration: SpeechEndpoint.ephemeralConfiguration(requestTimeout: 60))
    var request = URLRequest(url: SpeechEndpoint.realtimeURL)
    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    task = session.webSocketTask(with: request)
    task.delegate = delegate
    task.maximumMessageSize = 1_048_576
  }

  func connect() {
    task.resume()
  }

  func send(_ text: String) async throws(OnlineTranscriberError) {
    do {
      try await task.send(.string(text))
    } catch {
      throw failure()
    }
  }

  func receive() async throws(OnlineTranscriberError) -> String {
    let message: URLSessionWebSocketTask.Message
    do {
      message = try await task.receive()
    } catch {
      throw failure()
    }
    switch message {
    case .string(let text): return text
    case .data(let data):
      guard let string = String(bytes: data, encoding: .utf8) else { throw .protocolFailure }
      return string
    @unknown default: throw .protocolFailure
    }
  }

  func ping() async throws(OnlineTranscriberError) {
    do {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        task.sendPing { error in
          if let error { continuation.resume(throwing: error) } else { continuation.resume() }
        }
      }
    } catch {
      throw failure()
    }
  }

  func close() {
    task.cancel(with: .normalClosure, reason: nil)
    session.invalidateAndCancel()
  }

  /// Distinguishes a rejected upgrade (401/429/...) from a plain network failure.
  private func failure() -> OnlineTranscriberError {
    // Foundation exposes the upgrade response only as URLResponse.
    if let http = task.response as? HTTPURLResponse, http.statusCode >= 300 {
      return SpeechEndpoint.error(forStatus: http.statusCode)
    }
    return .network
  }
}
