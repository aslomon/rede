import Foundation
import Speech

/// A short-lived session owned by the visible keyboard. Audio never enters the shared container.
@MainActor
final class DirectDictation {
    let stream: MicrophoneStream
    var onReady: () -> Void = {}
    var onPartial: (String) -> Void = { _ in }
    var onFailure: () -> Void = {}
    var onLimit: () -> Void = {}
    private var recognition: LiveSpeech?
    private let cloud: CloudPermit?
    private let field: WritingDestination
    private var watch: Task<Void, Never>?
    private var started = Date()

    init?(options: KeyboardOptions, prepared: MicrophoneStream?, cloud: CloudPermit?, field: WritingDestination) {
        self.cloud = cloud
        self.field = field
        guard let stream = prepared ?? MicrophoneStream(bundle: .main) else { return nil }
        self.stream = stream
        stream.onFailure = { [weak self] in self?.onFailure() }
        stream.onReady = { [weak self] in self?.onReady() }
        recognition = LiveSpeech(language: options.language, words: options.terms, cloud: cloud, capture: stream,
                                       partial: { [weak self] in self?.onPartial($0) },
                                       failure: { [weak self] _ in self?.onFailure() })
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(260))
                guard let self, !Task.isCancelled else { return }
                if -(stream.lastBuffer ?? started).timeIntervalSinceNow > 4 {
                    onFailure()
                    return
                }
                if -started.timeIntervalSinceNow >= 900 { onLimit(); return }
                recognition?.monitor(level: stream.level)
            }
        }
    }

    isolated deinit { close() }

    func close() {
        watch?.cancel()
        recognition?.cancel()
        stream.stopForwarding()
        recognition = nil
    }

    func finish(mode: WritingMode, variants: Bool) async throws -> VoiceStatus {
        watch?.cancel()
        guard let recognition else { throw VoiceEngineError.notRecording }
        let words = try await recognition.finish()
        try Task.checkCancellation()
        onPartial(words)
        let instructions: ModeInstructions? = VoiceLink.read(.instructions)
        if instructions == nil && mode == .custom {
            return VoiceStatus(phase: .result, text: words, notice: "öffne rede einmal für deine anweisung", mode: mode)
        }
        let writer = KeyboardWriter(instructions: instructions ?? ModeInstructions([:]), cloud: cloud, field: field)
        var result = try await writer.apply(words, mode: mode, variants: variants)
        if instructions == nil && result.mode != .dictation && result.notice == nil {
            result.notice = "standard · für eigene anweisungen rede öffnen"
        }
        return result
    }
}
