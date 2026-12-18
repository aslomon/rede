import AVFoundation
import Speech

/// Audio taps reuse their buffers. Only a fresh, immutable mono copy crosses to the consumer.
struct LiveSample: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer

    init?(_ source: AVAudioPCMBuffer) {
        guard let input = source.floatChannelData?[0],
              let format = AVAudioFormat(standardFormatWithSampleRate: source.format.sampleRate, channels: 1),
              let owned = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: source.frameLength),
              let output = owned.floatChannelData?[0] else { return nil }
        owned.frameLength = source.frameLength
        if source.stride == 1 {
            output.update(from: input, count: Int(source.frameLength))
        } else {
            for index in 0..<Int(source.frameLength) { output[index] = input[index * source.stride] }
        }
        buffer = owned
    }
}

enum SpeechSink {
    case apple(SFSpeechAudioBufferRecognitionRequest)
    case feed(AsyncThrowingStream<LiveSample, Error>.Continuation)

    func append(_ buffer: AVAudioPCMBuffer) {
        switch self {
        case .apple(let request): request.append(buffer)
        case .feed(let pipe):
            guard let copy = LiveSample(buffer), case .enqueued = pipe.yield(copy) else {
                pipe.finish(throwing: VoiceEngineError.recognitionFailed)
                return
            }
        }
    }

    func endAudio() {
        switch self {
        case .apple(let request): request.endAudio()
        case .feed(let pipe): pipe.finish()
        }
    }
}

/// The legacy recognizer rotates short tasks, but the upstream stream stays open throughout.
@MainActor private final class LegacyFeed: SpeechStream {
    var sink: SpeechSink?
    func beginForwarding(to request: SpeechSink) { sink = request }
    func switchForwarding(to request: SpeechSink) { sink?.endAudio(); sink = request }
    func finishForwarding() { sink?.endAudio(); sink = nil }
    func stopForwarding() { sink = nil }
}

@MainActor final class LiveSpeech {
    private let capture: any SpeechStream
    private let legacy = LegacyFeed()
    private var fallback: ContinuousSpeech?
    private var analyzer: LocalAnalyzer?
    private var online: OnlineTranscriber?
    private var draining: Task<Void, Error>?
    private var closed = false
    private var finishing = false
    private let pipe = AsyncThrowingStream<LiveSample, Error>.makeStream(bufferingPolicy: .bufferingOldest(192))

    init(language: String, words: [String], cloud: CloudPermit?, capture: any SpeechStream,
         partial: @escaping (String) -> Void, failure: @escaping (String) -> Void) {
        self.capture = capture
        capture.beginForwarding(to: .feed(pipe.continuation))
        let stream = pipe.stream
        draining = Task { [weak self] in
            do {
                let installed = cloud == nil ? await LocalAnalyzer.available(language: language) : false
                try Task.checkCancellation()
                try self?.select(language, words, installed, cloud, (partial, failure))
                for try await sample in stream {
                    try Task.checkCancellation()
                    guard let self, !closed else { return }
                    online?.append(sample.buffer)
                    analyzer?.append(sample.buffer)
                    legacy.sink?.append(sample.buffer)
                }
            } catch {
                if let self, !closed, !finishing, !Task.isCancelled { failure(error.localizedDescription) }
                throw error
            }
        }
    }

    private func select(_ language: String, _ words: [String], _ installed: Bool, _ cloud: CloudPermit?,
                        _ callbacks: ((String) -> Void, (String) -> Void)) throws {
        let (partial, failure) = callbacks
        if let cloud {
            online = OnlineTranscriber(language: language, key: cloud.key, allowed: cloud.allowed,
                                       onPartial: partial, onFailure: { failure("OpenAI-diktat unterbrochen.") })
        } else if installed {
            analyzer = LocalAnalyzer(language: language, words: words, onPartial: partial,
                                     onFailure: { failure("lokales diktat unterbrochen.") })
        } else {
            let recognizer = try VoiceSpeech.recognizer(language: language)
            fallback = ContinuousSpeech(recognizer: recognizer, words: words, capture: legacy,
                                        partial: partial, failure: failure)
        }
    }

    func monitor(level: Float) { fallback?.monitor(level: level) }

    func finish() async throws -> String {
        guard !closed, !finishing else { throw VoiceEngineError.notRecording }
        finishing = true
        capture.finishForwarding()
        defer { cancel() }
        try await draining?.value
        try Task.checkCancellation()
        let text: String
        if let online {
            text = try await online.finish()
        } else if let analyzer {
            text = try await analyzer.finish()
        } else if let fallback {
            text = try await fallback.finish()
        } else { throw VoiceEngineError.notRecording }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw VoiceEngineError.noSpeech }
        return text
    }

    func cancel() {
        guard !closed else { return }
        closed = true
        capture.stopForwarding()
        pipe.continuation.finish()
        draining?.cancel()
        analyzer?.cancel()
        online?.cancel()
        fallback?.cancel()
    }
}
