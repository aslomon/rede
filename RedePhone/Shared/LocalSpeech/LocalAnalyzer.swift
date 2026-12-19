import AVFoundation
import Speech

/// Streaming, fully on-device recognition with SpeechAnalyzer + SpeechTranscriber.
///
/// Usage: check `available(language:)`, create an instance, call `append(_:)` with
/// mono Float32 buffers at the real capture rate, then `await finish()`.
/// Never downloads assets, never writes audio to disk, never touches the network.
///
/// Failure contract: startup or recognition errors are reported once through
/// `onFailure` (except while `finish()` is running, where the same error is thrown
/// instead) and rethrown by `finish()`. The caller owns any fallback.
@available(iOS 26.0, *)
@MainActor
public final class LocalAnalyzer {
    enum Phase { case settingUp, running, finishing, finished, failed, cancelled }

    /// Upper bound for audio queued while the model is still loading.
    static let maxPendingSeconds: Double = 30
    /// How long `finish()` waits for the analyzer to finalise the tail of the audio.
    static let finalizeTimeoutSeconds: Double = 20
    /// How long `finish()` waits for model loading before giving up with `.setupFailed`.
    static let setupTimeoutSeconds: Double = 30

    // Shared with the setup/finish extensions in sibling files.
    let language: String
    let vocabulary: LocalSpeechVocabulary
    let onPartial: (String) -> Void
    let onFailure: () -> Void

    var phase: Phase = .settingUp {
        didSet { if oldValue == .settingUp && phase != .settingUp { resumeSetupWaiters() } }
    }
    var setupWaiters: [CheckedContinuation<Void, Never>] = []
    var failure: LocalAnalyzerError?
    var assembler: TranscriptAssembler
    var transcriptText: String { vocabulary.restoreSpellings(in: assembler.fullText) }
    var pending: [AVAudioPCMBuffer] = []
    var pendingSeconds: Double = 0
    var receivedAudio = false
    var finishCalled = false
    var finalizeTimedOut = false
    var resampler: AudioResampler?
    var analyzer: SpeechAnalyzer?
    var continuation: AsyncStream<AnalyzerInput>.Continuation?
    var setupTask: Task<Void, Never>?
    var resultsTask: Task<Void, Never>?

    public init(language: String, words: [String],
                onPartial: @escaping (String) -> Void, onFailure: @escaping () -> Void) {
        self.language = language
        self.vocabulary = LocalSpeechVocabulary(words: words, language: language)
        self.onPartial = onPartial
        self.onFailure = onFailure
        self.assembler = TranscriptAssembler(language: language)
        setupTask = Task { [weak self] in await self?.runSetup() }
    }

    isolated deinit { releaseResources() }

    /// Accepts one capture buffer. The buffer must stay unchanged after this call;
    /// it may be queued while the model loads. Ignored once finishing, failed or cancelled.
    public func append(_ buffer: AVAudioPCMBuffer) {
        guard buffer.frameLength > 0, !finishCalled else { return }
        switch phase {
        case .settingUp: enqueue(buffer)
        case .running: forward(buffer)
        case .finishing, .finished, .failed, .cancelled: break
        }
    }

    /// Stops recording-side input, lets the analyzer finalise and returns the full
    /// transcript (final plus any remaining volatile text). Throws `LocalAnalyzerError`.
    public func finish() async throws -> String {
        guard !finishCalled else { throw LocalAnalyzerError.alreadyFinished }
        finishCalled = true
        await waitForSetupEnd()
        if let failure { throw failure }
        guard phase == .running, let analyzer, let continuation else { throw LocalAnalyzerError.cancelled }
        phase = .finishing
        return try await finalize(analyzer: analyzer, continuation: continuation)
    }

    /// Abandons the session immediately. Idempotent; `finish()` then throws `.cancelled`.
    public func cancel() {
        guard phase != .cancelled, phase != .finished else { return }
        phase = .cancelled
        releaseResources()
    }

    // MARK: - Input path

    private func enqueue(_ buffer: AVAudioPCMBuffer) {
        pendingSeconds += Double(buffer.frameLength) / buffer.format.sampleRate
        guard pendingSeconds <= Self.maxPendingSeconds else { return fail(.pendingAudioOverflow) }
        pending.append(buffer)
        receivedAudio = true
    }

    func forward(_ buffer: AVAudioPCMBuffer) {
        guard let resampler, let continuation else { return }
        do {
            for converted in try resampler.convert(buffer) {
                continuation.yield(AnalyzerInput(buffer: converted))
            }
            receivedAudio = true
        } catch {
            fail(Self.mapped(error))
        }
    }

    // MARK: - Failure and cleanup

    /// Records the first failure. Calls `onFailure` unless `finish()` was already called
    /// (then `finish()` throws it instead).
    func fail(_ error: LocalAnalyzerError) {
        guard failure == nil, phase != .cancelled, phase != .finished else { return }
        failure = error
        if phase != .finishing { phase = .failed }
        releaseResources()
        if !finishCalled { onFailure() }
    }

    func releaseResources() {
        pending.removeAll()
        pendingSeconds = 0
        resampler = nil
        continuation?.finish()
        continuation = nil
        setupTask?.cancel()
        resultsTask?.cancel()
        if let analyzer {
            self.analyzer = nil
            Task { await analyzer.cancelAndFinishNow() }
        }
    }

    static func mapped(_ error: Error) -> LocalAnalyzerError {
        (error as? LocalAnalyzerError) ?? .recognitionFailed(error.localizedDescription)
    }
}
