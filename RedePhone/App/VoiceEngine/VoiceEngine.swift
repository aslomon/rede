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
        setup == nil && recognition == nil && capture?.isRunning == true
            && liveRecognizer?.supportsOnDeviceRecognition == true
            && liveRecognizer?.isAvailable == true
    }

    private var setup: VoicePermissionSetup?
    private var capture: VoiceAudioCapture?
    private var liveRecognizer: SFSpeechRecognizer?
    private var liveWords: [String] = []
    private var recognition: VoiceRecognition?

    public init() {}

    var level: Float { capture?.level ?? 0 }

    func cancelUtterance() {
        guard let recognition, recognition.isLive else { return }
        capture?.stopForwarding()
        self.recognition = nil
        recognition.cancel()
    }

    isolated deinit {
        close()
    }

    /// Opens the microphone. The tap discards data until start() begins a dictation.
    public func prepare(language: String, words: [String]) async throws {
        let setup = try beginSetup()
        defer { endSetup(setup) }
        releaseCapture()
        try await setup.authorizeSpeech()
        let recognizer = try VoiceSpeech.recognizer(language: language)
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
        liveRecognizer = recognizer
        liveWords = words
    }

    public func start() throws {
        guard setup == nil, recognition == nil else { throw VoiceEngineError.busy }
        guard let capture, capture.isRunning, let liveRecognizer else {
            throw VoiceEngineError.notReady
        }
        guard AVAudioApplication.shared.recordPermission == .granted else {
            releaseCapture()
            throw VoiceEngineError.microphonePermission
        }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            releaseCapture()
            throw VoiceEngineError.speechPermission
        }
        try VoiceSpeech.checkAvailability(liveRecognizer)
        let request = SFSpeechAudioBufferRecognitionRequest()
        VoiceSpeech.configure(request, words: liveWords, partials: true)
        beginRecognition(request, with: liveRecognizer, live: true)
        capture.beginForwarding(to: request)
    }

    /// Stops forwarding audio and waits up to three seconds for a final result.
    /// A final result or a recognition error may already be available when called.
    public func finish() async throws -> String {
        guard let recognition, recognition.isLive else { throw VoiceEngineError.notRecording }
        guard !recognition.isFinishing else { throw VoiceEngineError.busy }
        recognition.isFinishing = true
        defer { releaseRecognition(recognition) }
        if recognition.outcome == nil {
            capture?.finishForwarding()
            recognition.task?.finish()
        }
        return try await wait(for: recognition, upTo: .seconds(3))
    }

    /// Stop hardware at the readiness deadline while Speech finishes the submitted buffers.
    func endCapture() {
        capture?.finishForwarding()
        releaseCapture()
    }

    /// Cancels pending work and releases the microphone. Safe to call repeatedly.
    public func close() {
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
        VoiceSpeech.configure(request, words: words, partials: false)
        let recognition = beginRecognition(request, with: recognizer, live: false)
        endSetup(setup)
        defer { releaseRecognition(recognition) }
        return try await wait(for: recognition, upTo: .seconds(60))
    }

    private func beginSetup() throws -> VoicePermissionSetup {
        guard setup == nil else { throw VoiceEngineError.busy }
        try Task.checkCancellation()
        if let recognition {
            guard recognition.isLive, !recognition.isFinishing,
                  case .failure? = recognition.outcome else { throw VoiceEngineError.busy }
            self.recognition = nil
        }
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
        _ request: SFSpeechRecognitionRequest, with recognizer: SFSpeechRecognizer, live: Bool
    ) -> VoiceRecognition {
        let recognition = VoiceRecognition(recognizer: recognizer, isLive: live)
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
            complete(recognition, with: .success(text))
            if recognition.isLive, recognition.lastPartial != text { onPartial(text) }
            return
        }
        if let failure = update.failure ?? (update.isFinal ? .noSpeech : nil) {
            complete(recognition, with: .failure(failure), cancelTask: true)
            if recognition.isLive, !recognition.isFinishing { onFailure(failure.localizedDescription) }
            return
        }
        guard recognition.isLive, let text = update.text, !text.isEmpty,
              recognition.lastPartial != text else { return }
        recognition.lastPartial = text
        onPartial(text)
    }

    private func complete(
        _ recognition: VoiceRecognition, with result: Result<String, Error>, cancelTask: Bool = false
    ) {
        if recognition.isLive { capture?.stopForwarding() }
        recognition.complete(with: result, cancelTask: cancelTask)
    }

    private func audioFailed(_ error: VoiceEngineError, captureID: UUID) {
        guard capture?.id == captureID else { return }
        releaseCapture()
        if let recognition, recognition.isLive, recognition.outcome == nil {
            recognition.complete(with: .failure(error), cancelTask: true)
            if recognition.isFinishing { return }
        }
        onFailure(error.localizedDescription)
    }

    private func releaseCapture() {
        let previous = capture
        capture = nil
        liveRecognizer = nil
        liveWords = []
        previous?.stop()
    }

    private func releaseRecognition(_ recognition: VoiceRecognition) {
        if self.recognition === recognition { self.recognition = nil }
    }
}
