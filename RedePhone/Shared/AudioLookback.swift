import AVFoundation

/// Owned by one microphone. The native tap serializes access with its existing lock.
/// WebKit delivers on the main actor. No audio crosses the app group boundary.
nonisolated final class AudioLookback {
    static let seconds = 2.0
    static var now: TimeInterval { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }

    private var storage: AVAudioPCMBuffer?
    private var cursor = 0
    private var count = 0
    private var end: TimeInterval?
    private var start: TimeInterval = 0
    private(set) var id: UUID?

    func arm(_ window: UUID?, at time: TimeInterval = AudioLookback.now) {
        guard id != window else { return }
        clear()
        start = time
        id = window
    }

    private func clear() {
        storage = nil
        count = 0
        cursor = 0
        end = nil
    }

    func append(_ buffer: AVAudioPCMBuffer, startingAt time: TimeInterval) {
        let rate = buffer.format.sampleRate
        guard id != nil, time.isFinite, time >= start, (8000...192000).contains(rate),
              buffer.frameLength > 0, let input = buffer.floatChannelData?[0] else { return }
        if storage?.format.sampleRate != rate || end.map({ abs(time - $0) > 0.25 }) == true {
            clear()
        }
        let limit = Int(rate * Self.seconds)
        if storage == nil, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) {
            storage = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(limit))
        }
        guard let output = storage?.floatChannelData?[0] else { return }
        let length = Int(buffer.frameLength)
        let kept = min(length, limit)
        let from = length - kept
        let first = min(limit - cursor, kept)
        if buffer.stride == 1 {
            (output + cursor).update(from: input + from, count: first)
            if kept > first { output.update(from: input + from + first, count: kept - first) }
        } else {
            for index in 0..<kept { output[(cursor + index) % limit] = input[(from + index) * buffer.stride] }
        }
        cursor = (cursor + kept) % limit
        count = min(limit, count + kept)
        end = time + Double(length) / rate
    }

    /// Consume once. A new keyboard, new field, cancelled pull or revoked permission invalidates the window.
    func take(_ window: UUID?, at time: TimeInterval = AudioLookback.now) -> AVAudioPCMBuffer? {
        defer { arm(nil) }
        guard let window, id == window, let end, let storage, let samples = storage.floatChannelData?[0],
              time.isFinite, abs(time - end) < 0.5 else { return nil }
        let limit = Int(storage.frameCapacity)
        let elapsed = max(0, time - end)
        let frames = min(count, limit - Int((elapsed * storage.format.sampleRate).rounded()))
        guard frames > 0,
              let copy = AVAudioPCMBuffer(pcmFormat: storage.format, frameCapacity: AVAudioFrameCount(frames)),
              let destination = copy.floatChannelData?[0] else { return nil }
        let from = (cursor + limit - frames) % limit
        let first = min(limit - from, frames)
        destination.update(from: samples + from, count: first)
        if frames > first { (destination + first).update(from: samples, count: frames - first) }
        copy.frameLength = AVAudioFrameCount(frames)
        return copy
    }
}
