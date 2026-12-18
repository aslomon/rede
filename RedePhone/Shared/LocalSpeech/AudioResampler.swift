import AVFoundation

/// Converts incoming mono Float32 buffers at any sample rate into the format the
/// analyzer asked for. Streaming: keeps converter state between buffers and
/// recreates the converter if the source format changes mid-stream.
/// Not thread-safe; used from the main actor only.
final class AudioResampler {
    private let targetFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var sourceFormat: AVAudioFormat?

    init(targetFormat: AVAudioFormat) { self.targetFormat = targetFormat }

    /// Converts `buffer`. Returns buffers in target format (possibly empty while
    /// the converter is still priming). Throws on converter creation or conversion failure.
    func convert(_ buffer: AVAudioPCMBuffer) throws -> [AVAudioPCMBuffer] {
        guard buffer.frameLength > 0 else { return [] }
        var output: [AVAudioPCMBuffer] = []
        if let sourceFormat, sourceFormat != buffer.format { output += try flush() }
        if sourceFormat == nil { try configure(for: buffer.format) }
        guard let converter else { return output + [buffer] }  // already in target format
        return output + (try run(converter, input: buffer))
    }

    /// Flushes samples the converter still holds and resets it. Call at end of input.
    func flush() throws -> [AVAudioPCMBuffer] {
        defer { converter = nil; sourceFormat = nil }
        guard let converter else { return [] }
        return try run(converter, input: nil)
    }

    // MARK: - Private

    private func configure(for format: AVAudioFormat) throws {
        sourceFormat = format
        guard format != targetFormat else { converter = nil; return }
        guard let made = AVAudioConverter(from: format, to: targetFormat) else {
            sourceFormat = nil
            throw LocalAnalyzerError.conversionFailed("No converter from \(format) to \(targetFormat)")
        }
        made.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        converter = made
    }

    /// `input == nil` signals end of stream so the converter emits its tail.
    private func run(_ converter: AVAudioConverter, input: AVAudioPCMBuffer?) throws -> [AVAudioPCMBuffer] {
        let ratio = targetFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(input?.frameLength ?? 0) * ratio) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            throw LocalAnalyzerError.conversionFailed("Cannot allocate \(capacity) output frames")
        }
        let feed = InputFeed(input)
        var conversionError: NSError?
        let status = converter.convert(to: out, error: &conversionError) { _, inputStatus in
            feed.next(status: inputStatus)
        }
        if status == .error {
            throw LocalAnalyzerError.conversionFailed(conversionError?.localizedDescription ?? "unknown")
        }
        return out.frameLength > 0 ? [out] : []
    }
}

/// Hands one buffer to AVAudioConverter's pull block, then reports "no data now"
/// (or end of stream when there is no input). The block runs synchronously inside
/// `convert`, so the unchecked Sendable conformance only silences the SDK's
/// `@Sendable` block annotation; nothing runs concurrently.
private final class InputFeed: @unchecked Sendable {
    private var buffer: AVAudioPCMBuffer?
    private let isEndOfStream: Bool

    init(_ buffer: AVAudioPCMBuffer?) {
        self.buffer = buffer
        isEndOfStream = buffer == nil
    }

    func next(status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        guard let pending = buffer else {
            status.pointee = isEndOfStream ? .endOfStream : .noDataNow
            return nil
        }
        buffer = nil
        status.pointee = .haveData
        return pending
    }
}
