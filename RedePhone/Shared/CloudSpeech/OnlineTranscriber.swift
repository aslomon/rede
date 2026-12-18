import AVFoundation
import Foundation

/// Opt-in remote speech backend (OpenAI realtime transcription, gpt-live-transcribe).
/// The owner must call `finish()` or `cancel()`; either closes the socket immediately.
/// `onFailure` fires once for a failure while collecting audio; during `finish()` the error is thrown instead.
@MainActor
public final class OnlineTranscriber {
  enum Phase: Equatable {
    case collecting, finishing, finished
    case failed(OnlineTranscriberError)
    case cancelled
  }

  enum Link { case idle, connecting, configuring, ready }

  static let handshakeTimeout: Duration = .seconds(15)
  static let finishTimeout: Duration = .seconds(20)
  static let pingInterval: Duration = .seconds(15)
  static let maxQueuedAudioBytes = 20 * SpeechSegmenter.bytesPerSecond
  static let maxSessionAudioBytes = 55 * 60 * SpeechSegmenter.bytesPerSecond

  let languageCode: String?
  let key: String?
  let allowed: @Sendable () -> Bool
  let onPartial: (String) -> Void
  let onFailure: () -> Void
  let makeSocket: (String) -> any RealtimeSocket

  var resampler = PCM16Resampler()
  var segmenter = SpeechSegmenter()
  var ledger = TranscriptLedger()
  var phase = Phase.collecting
  var link = Link.idle
  var socket: (any RealtimeSocket)?
  var outbox: [Outbound] = []
  var isSending = false
  var requestedDelay = true
  var sendTask: Task<Void, Never>?
  var queuedAudioBytes = 0
  var totalAudioBytes = 0
  var commitsSent = 0
  var lastPartial = ""
  var finishWaiter: CheckedContinuation<String, any Error>?
  var receiveTask: Task<Void, Never>?
  var pingTask: Task<Void, Never>?
  var watchdog: Task<Void, Never>?

  public convenience init(
    language: String,
    key: String,
    allowed: @escaping @Sendable () -> Bool,
    onPartial: @escaping (String) -> Void,
    onFailure: @escaping () -> Void
  ) {
    self.init(
      language: language, key: key, allowed: allowed, onPartial: onPartial, onFailure: onFailure,
      makeSocket: { URLSessionRealtimeSocket(key: $0) }
    )
  }

  init(
    language: String,
    key: String,
    allowed: @escaping @Sendable () -> Bool,
    onPartial: @escaping (String) -> Void,
    onFailure: @escaping () -> Void,
    makeSocket: @escaping (String) -> any RealtimeSocket
  ) {
    self.languageCode = SpeechEndpoint.languageCode(language)
    self.key = SpeechEndpoint.validatedKey(key)
    self.allowed = allowed
    self.onPartial = onPartial
    self.onFailure = onFailure
    self.makeSocket = makeSocket
    // LiveSpeech creates this object only for a started dictation. Overlap the handshake
    // with microphone startup. Only append() can supply audio, after its own consent check.
    if self.key != nil && allowed() { connect() }
  }

  /// Takes mono Float32 PCM (any rate). The energy gate controls the start of streaming.
  public func append(_ buffer: AVAudioPCMBuffer) {
    guard phase == .collecting else { return }
    guard allowed() else { return fail(.consentWithdrawn) }
    guard key != nil else { return fail(.invalidKey) }
    guard let pcm = resampler.convert(buffer) else { return fail(.audioConversionFailed) }
    apply(segmenter.push(pcm))
  }

  /// Commits the last turn, waits (bounded) for every turn's final text and returns the full
  /// transcript. Throws instead of ever returning a partial or truncated one.
  public func finish() async throws -> String {
    guard phase == .collecting else {
      if case .failed(let error) = phase { throw error }
      throw OnlineTranscriberError.invalidState
    }
    guard allowed() else {
      fail(.consentWithdrawn)
      throw OnlineTranscriberError.consentWithdrawn
    }
    if Task.isCancelled {
      cancel()
      throw OnlineTranscriberError.cancelled
    }
    phase = .finishing
    guard let tail = resampler.flush() else {
      fail(.audioConversionFailed)
      throw OnlineTranscriberError.audioConversionFailed
    }
    apply(segmenter.push(tail))
    apply(segmenter.flush())
    if case .failed(let error) = phase { throw error }
    guard commitsSent > 0 else {
      phase = .finished
      teardown()
      return ""
    }
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, any Error>) in
        finishWaiter = continuation
        armWatchdog(Self.finishTimeout)
        completeIfDone()
      }
    } onCancel: {
      Task { @MainActor [weak self] in self?.cancel() }
    }
  }

  /// Stops immediately: closes the socket, drops queued audio and all text. Idempotent.
  public func cancel() {
    guard phase == .collecting || phase == .finishing else { return }
    phase = .cancelled
    let waiter = finishWaiter
    finishWaiter = nil
    teardown()
    waiter?.resume(throwing: OnlineTranscriberError.cancelled)
  }

  /// User-selected file, uploaded once. Call only after the app obtained confirmation.
  public nonisolated static func transcribe(
    file: URL, language: String, key: String, allowed: @escaping @Sendable () -> Bool
  ) async throws -> String {
    try await FileSpeechUploader.transcribe(
      file: file, language: language, key: key, allowed: allowed)
  }
}
