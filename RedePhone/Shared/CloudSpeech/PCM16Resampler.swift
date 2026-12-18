import AVFoundation
import Foundation

/// Hands one buffer to AVAudioConverter exactly once per convert call.
private final class SingleBufferFeed: @unchecked Sendable {
  private let buffer: AVAudioPCMBuffer
  private var supplied = false

  init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }

  func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
    if supplied {
      status.pointee = .noDataNow
      return nil
    }
    supplied = true
    status.pointee = .haveData
    return buffer
  }
}

/// Streaming converter: any PCM input -> mono 24 kHz little-endian PCM16 (what the API expects).
/// The converter keeps its filter state between calls, so buffer boundaries stay seamless.
struct PCM16Resampler {
  static let sampleRate = 24_000.0
  private var converter: AVAudioConverter?
  private var inputFormat: AVAudioFormat?

  private static let outputFormat = AVAudioFormat(
    commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true
  )

  mutating func convert(_ buffer: AVAudioPCMBuffer) -> Data? {
    guard buffer.frameLength > 0 else { return Data() }
    guard let outputFormat = Self.outputFormat,
      let converter = converter(for: buffer.format, to: outputFormat)
    else { return nil }
    let ratio = Self.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
    guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else {
      return nil
    }
    let feed = SingleBufferFeed(buffer)
    var conversionError: NSError?
    let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
      feed.next(inputStatus)
    }
    guard status != .error, conversionError == nil,
      let samples = output.int16ChannelData?[0]
    else { return nil }
    return Data(bytes: samples, count: Int(output.frameLength) * MemoryLayout<Int16>.size)
  }

  private mutating func converter(for format: AVAudioFormat, to output: AVAudioFormat)
    -> AVAudioConverter? {
    if let converter, inputFormat == format { return converter }
    guard format.sampleRate > 0, let fresh = AVAudioConverter(from: format, to: output) else {
      return nil
    }
    converter = fresh
    inputFormat = format
    return fresh
  }
}
