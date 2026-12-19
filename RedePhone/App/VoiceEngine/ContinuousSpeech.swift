import Foundation
import Speech

@MainActor
protocol SpeechStream: AnyObject {
    func beginForwarding(to request: SpeechSink)
    func switchForwarding(to request: SpeechSink)
    func finishForwarding()
    func stopForwarding()
}

/// One user dictation can span several short on-device recognition tasks.
/// The microphone tap is switched before awaiting the previous final result.
@MainActor
final class ContinuousSpeech {
    private let recognizer: SFSpeechRecognizer
    private let vocabulary: LocalSpeechVocabulary
    private let capture: any SpeechStream
    private let partial: (String) -> Void
    private let failure: (String) -> Void
    private var current: VoiceRecognition?
    private var handoff: Task<Void, Never>?
    private var started = ContinuousClock.now
    private var completed = ""
    private var stopping = false
    private var cancelled = false
    private var quietSamples = 0

    init(recognizer: SFSpeechRecognizer, words: [String], capture: any SpeechStream,
         partial: @escaping (String) -> Void, failure: @escaping (String) -> Void) {
        self.recognizer = recognizer
        self.vocabulary = LocalSpeechVocabulary(words: words, language: recognizer.locale.identifier(.bcp47))
        self.capture = capture
        self.partial = partial
        self.failure = failure
        let request = makeRequest()
        recognize(request)
        capture.beginForwarding(to: .apple(request))
    }

    private func makeRequest() -> SFSpeechAudioBufferRecognitionRequest {
        let request = SFSpeechAudioBufferRecognitionRequest()
        VoiceSpeech.configure(request, vocabulary: vocabulary, partials: true)
        return request
    }

    private func recognize(_ request: SFSpeechAudioBufferRecognitionRequest) {
        let segment = VoiceRecognition(recognizer: recognizer, isLive: true)
        current = segment
        recognizer.queue = .main
        segment.task = recognizer.recognitionTask(with: request) { @Sendable [weak self, weak segment] result, error in
            let update = VoiceSpeechUpdate(result: result, error: error)
            DispatchQueue.main.async { [weak self, weak segment] in
                guard let self, let segment, current === segment, segment.outcome == nil else { return }
                receive(update, segment)
            }
        }
    }

    private func receive(_ update: VoiceSpeechUpdate, _ segment: VoiceRecognition) {
        if let text = update.text, !text.isEmpty {
            let previous = segment.lastPartial
            segment.transcript.receive(text, stamps: update.stamps)
            if previous != segment.lastPartial { partial(vocabulary.restoreSpellings(in: joined(segment.lastPartial))) }
        }
        if update.isFinal && !segment.lastPartial.isEmpty {
            segment.complete(with: .success(segment.lastPartial))
        } else if let problem = update.failure ?? (update.isFinal ? .noSpeech : nil) {
            segment.complete(with: .failure(problem), cancelTask: true)
            guard !segment.isFinishing, !stopping else { return }
            if case .noSpeech = problem, started.duration(to: .now) > .seconds(2) {
                rotate(segment)
            } else {
                failure(problem.localizedDescription)
            }
            return
        } else {
            return
        }
        if !stopping && !segment.isFinishing { rotate(segment) }
    }

    func monitor(level: Float) {
        guard let current, !stopping, handoff == nil else { return }
        let elapsed = started.duration(to: .now)
        quietSamples = level < 0.15 ? quietSamples + 1 : 0
        if elapsed >= .seconds(50) || (elapsed >= .seconds(42) && quietSamples >= 3) {
            rotate(current)
        }
    }

    private func rotate(_ segment: VoiceRecognition) {
        guard !cancelled, handoff == nil, !stopping else { return }
        segment.isFinishing = true
        let next = makeRequest()
        capture.switchForwarding(to: .apple(next))
        started = .now
        quietSamples = 0
        handoff = Task { [weak self] in
            let text = (try? await segment.wait(upTo: .seconds(3))) ?? segment.lastPartial
            guard let self, !Task.isCancelled, !cancelled, current === segment else { return }
            completed = joined(text)
            if !completed.isEmpty { partial(vocabulary.restoreSpellings(in: completed)) }
            handoff = nil
            recognize(next)
        }
    }

    private func joined(_ next: String) -> String {
        if completed.isEmpty { return next }
        if next.isEmpty { return completed }
        return completed + " " + next
    }

    func finish() async throws -> String {
        guard !stopping else { throw VoiceEngineError.busy }
        stopping = true
        capture.finishForwarding()
        await handoff?.value
        try Task.checkCancellation()
        guard !cancelled, let current else { throw CancellationError() }
        current.isFinishing = true
        let tail: String
        do {
            tail = try await current.wait(upTo: .seconds(3))
        } catch {
            guard !cancelled, !Task.isCancelled else { throw CancellationError() }
            guard !current.lastPartial.isEmpty || !completed.isEmpty else { throw error }
            tail = current.lastPartial
        }
        try Task.checkCancellation()
        return vocabulary.restoreSpellings(in: joined(tail))
    }

    func cancel() {
        cancelled = true
        handoff?.cancel()
        handoff = nil
        capture.stopForwarding()
        current?.cancel()
        current = nil
    }
}
