import Foundation

/// Client-side turn detection for gpt-live-transcribe, which has no server VAD.
/// Consumes 24 kHz mono PCM16 chunks and decides what is sent and when a turn is committed.
/// The first energy trigger sends up to half a second of pre-roll. Background noise
/// can trigger a turn too, so keep estimating the floor even during an open turn.
struct SpeechSegmenter {
  enum Action: Equatable {
    case audio(Data)
    case commit
  }

  private enum Phase { case idle, speaking }

  static let bytesPerSecond = 48_000
  static let minimumCommitBytes = 4_800  // API needs >= 100 ms per commit
  private static let prerollBytes = 24_000  // 0.5 s kept while idle
  private static let endOfSpeechBytes = 33_600  // 0.7 s of silence ends a turn
  private static let softCapBytes = 20 * bytesPerSecond
  private static let softCapPauseBytes = 12_000  // after 20 s, a 250 ms pause is enough
  private static let hardCapBytes = 28 * bytesPerSecond
  private static let minimumThreshold: Float = 0.006

  private var phase = Phase.idle
  private var preroll: [Data] = []
  private var prerollTotal = 0
  private var floorEstimate = BackgroundLevel()
  private var segmentBytes = 0
  private var trailingSilenceBytes = 0

  mutating func push(_ pcm: Data) -> [Action] {
    guard !pcm.isEmpty else { return [] }
    let level = Self.rms(pcm)
    let threshold = floorEstimate.threshold(level: level, bytes: pcm.count)
    let isSpeech = level > max(Self.minimumThreshold, threshold)
    switch phase {
    case .idle: return pushIdle(pcm, isSpeech: isSpeech)
    case .speaking: return pushSpeaking(pcm, isSpeech: isSpeech)
    }
  }

  /// Ends the current turn (if any) and returns what must still be sent.
  mutating func flush() -> [Action] {
    defer { reset() }
    guard phase == .speaking else { return [] }
    var actions: [Action] = []
    if segmentBytes < Self.minimumCommitBytes {
      actions.append(.audio(Data(count: Self.minimumCommitBytes - segmentBytes)))
    }
    actions.append(.commit)
    return actions
  }

  private mutating func pushIdle(_ pcm: Data, isSpeech: Bool) -> [Action] {
    guard isSpeech else {
      preroll.append(pcm)
      prerollTotal += pcm.count
      while let first = preroll.first, prerollTotal - first.count >= Self.prerollBytes {
        prerollTotal -= first.count
        preroll.removeFirst()
      }
      return []
    }
    let actions = preroll.map(Action.audio) + [.audio(pcm)]
    segmentBytes = prerollTotal + pcm.count
    trailingSilenceBytes = 0
    preroll = []
    prerollTotal = 0
    phase = .speaking
    return actions
  }

  private mutating func pushSpeaking(_ pcm: Data, isSpeech: Bool) -> [Action] {
    segmentBytes += pcm.count
    trailingSilenceBytes = isSpeech ? 0 : trailingSilenceBytes + pcm.count
    var actions: [Action] = [.audio(pcm)]
    let softCut =
      segmentBytes >= Self.softCapBytes && trailingSilenceBytes >= Self.softCapPauseBytes
    if trailingSilenceBytes >= Self.endOfSpeechBytes || softCut || segmentBytes >= Self.hardCapBytes {
      actions.append(.commit)
      reset()
    }
    return actions
  }

  private mutating func reset() {
    phase = .idle
    segmentBytes = 0
    trailingSilenceBytes = 0
    preroll = []
    prerollTotal = 0
  }

  /// Use the lower envelope of about two seconds of audio. The quietest buckets
  /// follow a falling floor immediately. The cap keeps loud vowels above the gate.
  private struct BackgroundLevel {
    private var minima: [Float] = []
    private var low = Float.infinity
    private var count = 0
    private var gate: Float = 0

    mutating func threshold(level: Float, bytes: Int) -> Float {
      low = min(low, level)
      count += bytes
      if count >= SpeechSegmenter.bytesPerSecond / 10 {
        minima.append(low)
        low = .infinity
        count = 0
        if minima.count > 18 { minima.removeFirst() }
        if minima.count == 18 {
          gate = min(0.045, minima.sorted()[1] * 1.55)
        }
      }
      return gate
    }
  }

  static func rms(_ pcm: Data) -> Float {
    let count = pcm.count / MemoryLayout<Int16>.size
    guard count > 0 else { return 0 }
    let sumOfSquares = pcm.withUnsafeBytes { raw -> Float in
      var sum: Float = 0
      for index in 0..<count {
        let sample = Float(raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self)) / 32_768
        sum += sample * sample
      }
      return sum
    }
    return (sumOfSquares / Float(count)).squareRoot()
  }
}
