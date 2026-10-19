@preconcurrency import AVFoundation
#if canImport(Speech)
import Speech

@available(macOS 26, *)
actor AppleSpeechStream: LocalASRLiveStream {
    nonisolated let events: AsyncThrowingStream<LocalASREvent, Error>
    private let continuation: AsyncThrowingStream<LocalASREvent, Error>.Continuation
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let analyzer: SpeechAnalyzer
    private let converter: AVAudioConverter
    private let inputFormat: AVAudioFormat
    private let outputFormat: AVAudioFormat
    private var resultsTask: Task<Void, Never>?
    private var text = ""
    private var terminalError: Error?
    private var closed = false
    private var finalText: String?

    init(module: SpeechTranscriber, terms: [String] = []) async throws {
        let output = AsyncThrowingStream<LocalASREvent, Error>.makeStream(bufferingPolicy: .bufferingOldest(64))
        events = output.stream
        continuation = output.continuation
        let source = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingOldest(50))
        input = source.continuation
        analyzer = SpeechAnalyzer(modules: [module])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]),
              let pcm = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000,
                                      channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: pcm, to: format) else { throw LocalASRFailure.invalidAudio }
        inputFormat = pcm
        outputFormat = format
        self.converter = converter
        do {
            // Apple documents phrase conditioning for DictationTranscriber. For
            // SpeechTranscriber this context is best effort, not a promised capability.
            if !terms.isEmpty {
                let context = AnalysisContext()
                context.contextualStrings[.general] = Self.contextTerms(terms)
                try await analyzer.setContext(context)
            }
            try await analyzer.prepareToAnalyze(in: format)
            try await analyzer.start(inputSequence: source.stream)
        } catch { source.continuation.finish(); await analyzer.cancelAndFinishNow(); throw error }
        resultsTask = Task { [weak self, module] in
            do {
                for try await result in module.results {
                    try Task.checkCancellation()
                    await self?.accept(String(result.text.characters), final: result.isFinal)
                }
            } catch { await self?.failed(error) }
        }
    }

    static func contextTerms(_ terms: [String]) -> [String] {
        var result: [String] = []
        for term in terms {
            let clean = String(term.unicodeScalars.filter {
                !CharacterSet.controlCharacters.contains($0)
            }.prefix(120)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty, !result.contains(clean) { result.append(clean) }
            if result.count == 100 { break }
        }
        return result
    }

    func feed(_ chunk: LocalASRAudioChunk) throws {
        try Task.checkCancellation()
        guard !closed else { throw CancellationError() }
        guard chunk.sampleRate == 16_000, chunk.samples.count <= 80_000,
              chunk.samples.allSatisfy({ $0.isFinite && abs($0) <= 1 }),
              let buffer = AVAudioPCMBuffer(pcmFormat: inputFormat,
                                            frameCapacity: AVAudioFrameCount(chunk.samples.count)) else {
            throw LocalASRFailure.invalidAudio
        }
        buffer.frameLength = buffer.frameCapacity
        chunk.samples.withUnsafeBufferPointer { samples in
            if let source = samples.baseAddress, let target = buffer.floatChannelData?[0] {
                target.update(from: source, count: samples.count)
            }
        }
        try convert(buffer)
    }

    func finish() async throws -> String {
        if let finalText { return finalText }
        guard !closed else { throw CancellationError() }
        try convert(nil)
        input.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        await resultsTask?.value
        try Task.checkCancellation()
        guard !closed else { throw CancellationError() }
        if let terminalError { throw terminalError }
        let result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else { await cancel(); throw LocalASRFailure.noSpeech }
        finalText = result
        closed = true
        continuation.finish()
        return result
    }

    func cancel() async {
        guard !closed else { return }
        closed = true
        input.finish()
        resultsTask?.cancel()
        await analyzer.cancelAndFinishNow()
        continuation.finish()
    }

    private func convert(_ buffer: AVAudioPCMBuffer?) throws {
        let frames = ceil(Double(buffer?.frameLength ?? 0) * outputFormat.sampleRate / 16_000) + 256
        let capacity = AVAudioFrameCount(max(1024, frames))
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else {
            throw LocalASRFailure.invalidAudio
        }
        var supplied = false, error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            if let buffer, !supplied { supplied = true; state.pointee = .haveData; return buffer }
            state.pointee = buffer == nil ? .endOfStream : .noDataNow
            return nil
        }
        guard error == nil, status != .error else { throw LocalASRFailure.invalidAudio }
        if output.frameLength > 0, case .dropped = input.yield(AnalyzerInput(buffer: output)) {
            throw LocalASRFailure.overflow
        }
    }

    private func accept(_ value: String, final: Bool) {
        guard !closed else { return }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if final { text = [text, trimmed].filter { !$0.isEmpty }.joined(separator: " ") }
        if case .dropped = continuation.yield(final ? .final(trimmed) : .partial(trimmed)) {
            failed(LocalASRFailure.overflow)
        }
    }

    private func failed(_ error: Error) {
        terminalError = error
        continuation.finish(throwing: error)
    }
}
#endif
