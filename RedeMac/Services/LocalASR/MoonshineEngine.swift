import Foundation
import Moonshine

actor MoonshineEngine: LocalASREngine {
    private let store: LocalASRStore
    private let model = LocalASRCatalog.moonshineGermanSmall

    init(store: LocalASRStore = .default) { self.store = store }

    func readiness(_ configuration: LocalASRConfiguration) async -> LocalASRReadiness {
        guard Self.supports(configuration.language) else { return .init(state: .unavailable) }
        do {
            let installation = try store.validatedInstallation(for: model, build: build)
            guard let record = installation.verification else { return .init(state: .notVerified) }
            return .init(state: .ready, finalTextTrusted: record.finalTextTrusted)
        } catch {
            return .init(state: .needsDownload)
        }
    }

    func prepare(_ configuration: LocalASRConfiguration) async throws {
        let stream = try await makeLiveStream(configuration)
        await stream.cancel()
        try store.markVerified(model, build: build,
                               finalTextTrusted: LocalASRQuality.moonshineFinalTextTrusted)
    }

    func makeLiveStream(_ configuration: LocalASRConfiguration) async throws -> any LocalASRLiveStream {
        try Task.checkCancellation()
        guard Self.supports(configuration.language) else { throw LocalASRFailure.unsupported }
        guard try store.isInstalled(model) else { throw LocalASRFailure.assetsMissing }
        return try MoonshineStream(modelURL: store.modelDirectory(for: model))
    }

    func transcribeFile(url: URL, language: String, terms: [String]) async throws -> String {
        let stream = try await makeLiveStream(.init(language: language, terms: terms))
        return try await LocalASRAudioFile.replay(url, into: stream)
    }

    func makeVerifiedLiveStream(_ configuration: LocalASRConfiguration) async throws -> any LocalASRLiveStream {
        try openVerifiedStream(configuration)
    }

    func transcribeVerifiedFile(url: URL, language: String, terms: [String]) async throws -> String {
        let configuration = LocalASRConfiguration(language: language, terms: terms)
        let stream: MoonshineStream
        do {
            stream = try openVerifiedStream(configuration)
        } catch LocalASRFailure.notVerified {
            // A stale receipt can be renewed through the existing bounded offline path.
            try await LocalASROfflineVerification.verify(engine: self, configuration: configuration)
            stream = try openVerifiedStream(configuration)
        }
        return try await LocalASRAudioFile.replay(url, into: stream)
    }

    private func openVerifiedStream(_ configuration: LocalASRConfiguration) throws -> MoonshineStream {
        try Task.checkCancellation()
        guard Self.supports(configuration.language) else { throw LocalASRFailure.unsupported }
        let directory = try store.verifiedModelDirectory(for: model, build: build)
        return try MoonshineStream(modelURL: directory)
    }

    private var build: String { "\(LocalASRBuild.current)/moonshine-\(LocalASRCatalog.moonshineSDKVersion)" }

    private static func supports(_ language: String) -> Bool {
        language.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first == "de"
    }
}

actor MoonshineStream: LocalASRLiveStream {
    nonisolated let events: AsyncThrowingStream<LocalASREvent, Error>
    private let continuation: AsyncThrowingStream<LocalASREvent, Error>.Continuation
    private let transcriber: Int32
    private let stream: Int32
    private var closed = false
    private var finalText: String?
    private var completed = Set<UInt64>()
    private var previousPartial = ""
    private var currentText = ""

    init(modelURL: URL) throws {
        let pair = AsyncThrowingStream<LocalASREvent, Error>.makeStream(bufferingPolicy: .bufferingOldest(64))
        events = pair.stream
        continuation = pair.continuation
        let handle = moonshine_load_transcriber_from_files(modelURL.path,
            UInt32(MOONSHINE_MODEL_ARCH_SMALL_STREAMING), nil, 0, Int32(MOONSHINE_HEADER_VERSION))
        try Self.check(handle)
        let stream = moonshine_create_stream(handle, 0)
        guard stream >= 0 else { moonshine_free_transcriber(handle); throw LocalASRFailure.engineFailed }
        do { try Self.check(moonshine_start_stream(handle, stream)) } catch {
            _ = moonshine_free_stream(handle, stream); moonshine_free_transcriber(handle); throw error
        }
        self.transcriber = handle
        self.stream = stream
    }

    deinit {
        if !closed { _ = moonshine_free_stream(transcriber, stream); moonshine_free_transcriber(transcriber) }
        continuation.finish()
    }

    func feed(_ chunk: LocalASRAudioChunk) throws {
        try Task.checkCancellation()
        guard !closed else { throw CancellationError() }
        guard chunk.sampleRate == 16_000, chunk.samples.count <= 80_000,
              chunk.samples.allSatisfy({ $0.isFinite && abs($0) <= 1 }) else { throw LocalASRFailure.invalidAudio }
        try Self.check(moonshine_transcribe_add_audio_to_stream(transcriber, stream, chunk.samples,
                                                              UInt64(chunk.samples.count), 16_000, 0))
        try update()
    }

    func finish() throws -> String {
        if let finalText { return finalText }
        guard !closed else { throw CancellationError() }
        try Task.checkCancellation()
        try Self.check(moonshine_stop_stream(transcriber, stream))
        try update()
        let text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { cancel(); throw LocalASRFailure.noSpeech }
        finalText = text
        cancel()
        return text
    }

    func cancel() {
        guard !closed else { return }
        closed = true
        _ = moonshine_free_stream(transcriber, stream)
        moonshine_free_transcriber(transcriber)
        continuation.finish()
    }

    private func update() throws {
        var transcript: UnsafeMutablePointer<transcript_t>?
        try Self.check(moonshine_transcribe_stream(transcriber, stream, 0, &transcript))
        guard let transcript, let lines = transcript.pointee.lines else { return }
        var all: [String] = [], provisional: [String] = []
        for index in 0..<Int(transcript.pointee.line_count) {
            let line = lines[index]
            guard let pointer = line.text else { throw LocalASRFailure.engineFailed }
            let text = String(cString: pointer).trimmingCharacters(in: .whitespacesAndNewlines)
            all.append(text)
            if line.is_complete != 0 {
                if completed.insert(line.id).inserted { try emit(.final(text)) }
            } else { provisional.append(text) }
        }
        currentText = all.joined(separator: " ")
        let partial = provisional.joined(separator: " ")
        if partial != previousPartial { previousPartial = partial; try emit(.partial(partial)) }
    }

    private func emit(_ event: LocalASREvent) throws {
        if case .dropped = continuation.yield(event) {
            continuation.finish(throwing: LocalASRFailure.overflow)
            throw LocalASRFailure.overflow
        }
    }

    private static func check(_ code: Int32) throws {
        if code < 0 { throw LocalASRFailure.engineFailed }
    }
}
