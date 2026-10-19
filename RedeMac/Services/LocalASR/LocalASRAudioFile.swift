import AVFoundation

/// Bounded file replay. It does not claim native batch semantics or microphone latency.
enum LocalASRAudioFile {
    static func replay(_ url: URL, into stream: any LocalASRLiveStream) async throws -> String {
        let drain = Task { for try await _ in stream.events {} }
        defer { drain.cancel() }
        do {
            let file = try AVAudioFile(forReading: url)
            let converter = try LivePCMConverter(inputFormat: file.processingFormat, outputSampleRate: 16_000)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) else {
                throw LocalASRFailure.invalidAudio
            }
            while file.framePosition < file.length {
                try Task.checkCancellation()
                try file.read(into: buffer)
                let pcm = try converter.convert(buffer)
                if !pcm.isEmpty { try await stream.feed(chunk(pcm, sampleRate: 16_000)) }
            }
            let tail = try converter.convert(nil)
            if !tail.isEmpty { try await stream.feed(chunk(tail, sampleRate: 16_000)) }
            let text = try await stream.finish()
            _ = try await drain.value
            return text
        } catch {
            await stream.cancel()
            throw error
        }
    }

    static func chunk(_ data: Data, sampleRate: Int) -> LocalASRAudioChunk {
        let samples = data.withUnsafeBytes { raw in
            stride(from: 0, to: data.count - 1, by: 2).map { offset in
                Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: Int16.self))) / 32768
            }
        }
        return .init(samples: samples, sampleRate: sampleRate)
    }
}
