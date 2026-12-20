import AVFoundation
import Foundation
import Speech

/// Owns the host application's audio session while the microphone is prepared.
/// Use one instance in the host app and call close() when the warm period ends.
/// Background recording depends on the host's audio background mode.
@MainActor
public final class VoiceEngine {
    /// Live hypotheses, including the final text when it differs from the last hypothesis.
    public var onPartial: (String) -> Void = { _ in }
    /// Unsolicited live failures. Calls that are waiting for a result throw their own errors.
    public var onFailure: (String) -> Void = { _ in }

    /// Whether a new live dictation can start now.
    public var isReady: Bool {
        setup == nil && live == nil && recognition == nil && capture?.isRunning == true
            && liveLanguage != nil
    }

    private var setup: VoicePermissionSetup?
    private var capture: VoiceAudioCapture?
    private var liveLanguage: String?
    private var liveWords: [String] = []
    private var recognition: VoiceRecognition?
    private var live: LiveSpeech?

    public init() {}

    func sample() -> CGFloat {
        let level = capture?.level ?? 0
        live?.monitor(level: level)
        return CGFloat(level)
    }

    func cancelUtterance() {
        live?.cancel()
        live = nil
    }

    isolated deinit {
        close()
    }

    /// Opens the microphone. Lookback additionally requires a visible, opted-in keyboard.
    public func prepare(language: String, words: [String], local: Bool = true) async throws {
        let setup = try beginSetup()
        defer { endSetup(setup) }
        releaseCapture()
        if local { try await setup.authorizeSpeech() }
        try await setup.authorizeMicrophone()
        try setup.checkCancellation()

        let captureID = UUID()
        let capture = try VoiceAudioCapture(id: captureID) { [weak self] failure in
            self?.audioFailed(failure, captureID: captureID)
        }
        do {
            try setup.checkCancellation()
        } catch {
            capture.stop()
            throw error
        }
        self.capture = capture
        liveLanguage = language
        liveWords = words
    }

    func buffer(_ window: UUID?) { capture?.buffer(window) }

    /// A visible editor must never bring up a system permission dialog by itself.
    func openEditorWindow(_ window: UUID, options: KeyboardOptions) throws {
        guard setup == nil, recognition == nil, live == nil, capture == nil,
              VoicePermissionSetup.granted else { throw VoiceEngineError.notReady }
        let id = UUID()
        capture = try VoiceAudioCapture(id: id) { [weak self] failure in
            self?.audioFailed(failure, captureID: id)
        }
        liveLanguage = options.language
        liveWords = options.terms
        buffer(window)
    }

    func start(cloud: CloudPermit?, window: UUID? = nil) throws {
        guard setup == nil, recognition == nil, live == nil else { throw VoiceEngineError.busy }
        guard let capture, capture.isRunning, let liveLanguage else {
            throw VoiceEngineError.notReady
        }
        guard AVAudioApplication.shared.recordPermission == .granted else {
            releaseCapture()
            throw VoiceEngineError.microphonePermission
        }
        guard cloud != nil || SFSpeechRecognizer.authorizationStatus() == .authorized else {
            releaseCapture()
            throw VoiceEngineError.speechPermission
        }
        capture.committedWindow = window
        live = LiveSpeech(language: liveLanguage, words: liveWords, cloud: cloud, capture: capture,
                                partial: onPartial, failure: onFailure)
    }

    public func finish() async throws -> String {
        guard let live else { throw VoiceEngineError.notRecording }
        defer {
            if self.live === live { self.live = nil }
        }
        let result = try await live.finish()
        guard self.live === live else { throw CancellationError() }
        return result
    }

    /// Stop hardware at the readiness deadline while Speech finishes the submitted buffers.
    func endCapture() {
        capture?.finishForwarding()
        releaseCapture()
    }

    /// Cancels pending work and releases the microphone. Safe to call repeatedly.
    public func close() {
        cancelUtterance()
        let pendingSetup = setup
        setup = nil
        pendingSetup?.cancel()
        let pendingRecognition = recognition
        recognition = nil
        releaseCapture()
        pendingRecognition?.cancel()
    }

    /// Transcribes a readable local file without opening the microphone.
    /// Keep any required security-scoped access active until the call returns.
    public func transcribe(file: URL, language: String, words: [String]) async throws -> String {
        let setup = try beginSetup()
        defer { endSetup(setup) }
        try VoiceSpeech.checkFile(file)
        try await setup.authorizeSpeech()
        let recognizer = try VoiceSpeech.recognizer(language: language)
        try setup.checkCancellation()

        let request = SFSpeechURLRecognitionRequest(url: file)
        let vocabulary = LocalSpeechVocabulary(words: words, language: language)
        VoiceSpeech.configure(request, vocabulary: vocabulary, partials: false)
        let recognition = beginRecognition(request, with: recognizer)
        endSetup(setup)
        defer { releaseRecognition(recognition) }
        let text = try await wait(for: recognition, upTo: .seconds(60))
        return vocabulary.restoreSpellings(in: text)
    }

    private func beginSetup() throws -> VoicePermissionSetup {
        guard setup == nil, live == nil, recognition == nil else { throw VoiceEngineError.busy }
        try Task.checkCancellation()
        let setup = VoicePermissionSetup()
        self.setup = setup
        return setup
    }

    private func endSetup(_ setup: VoicePermissionSetup) {
        if self.setup === setup { self.setup = nil }
    }

    private func wait(for recognition: VoiceRecognition, upTo timeout: Duration) async throws -> String {
        let result: Result<String, Error>
        do {
            result = .success(try await recognition.wait(upTo: timeout))
        } catch {
            result = .failure(error)
        }
        guard self.recognition === recognition else { throw CancellationError() }
        return try result.get()
    }

    @discardableResult
    private func beginRecognition(
        _ request: SFSpeechRecognitionRequest, with recognizer: SFSpeechRecognizer
    ) -> VoiceRecognition {
        let recognition = VoiceRecognition(recognizer: recognizer, isLive: false)
        self.recognition = recognition
        recognizer.queue = .main
        recognition.task = recognizer.recognitionTask(
            with: request
        ) { @Sendable [weak self, weak recognition] result, error in
            let update = VoiceSpeechUpdate(result: result, error: error)
            DispatchQueue.main.async { [weak self, weak recognition] in
                guard let recognition else { return }
                self?.receive(update, from: recognition)
            }
        }
        return recognition
    }

    private func receive(_ update: VoiceSpeechUpdate, from recognition: VoiceRecognition) {
        guard self.recognition === recognition, recognition.outcome == nil else { return }
        if update.isFinal, let text = update.text, !text.isEmpty {
            recognition.complete(with: .success(text))
        } else if let failure = update.failure ?? (update.isFinal ? .noSpeech : nil) {
            recognition.complete(with: .failure(failure), cancelTask: true)
        }
    }

    private func audioFailed(_ error: VoiceEngineError, captureID: UUID) {
        guard capture?.id == captureID else { return }
        releaseCapture()
        onFailure(error.localizedDescription)
    }

    private func releaseCapture() {
        let previous = capture
        capture = nil
        liveLanguage = nil
        liveWords = []
        previous?.stop()
    }

    private func releaseRecognition(_ recognition: VoiceRecognition) {
        if self.recognition === recognition { self.recognition = nil }
    }
}
