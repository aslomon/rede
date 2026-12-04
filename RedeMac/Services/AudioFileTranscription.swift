import AVFoundation
import Foundation

enum AudioFileTranscriptionError: LocalizedError {
  case invalidAudio

  var errorDescription: String? {
    "Die Datei enthält kein lesbares Audio oder verwendet ein nicht unterstütztes Format."
  }
}

/// Imports user audio into a private, disposable audio file before handing it to the transcription pipeline.
enum AudioFileTranscription {
  enum Source: Sendable {
    case file(URL)
    case bytes(Data)
  }

  static func withPreparedAudio<Result: Sendable>(
    source: Source, enforceOnlineLimit: Bool,
    transcribe: @Sendable (URL) async throws -> Result
  ) async throws -> Result {
    try Task.checkCancellation()
    let manager = FileManager.default
    let folder = manager.temporaryDirectory
      .appendingPathComponent("rede-audio-\(UUID().uuidString)", isDirectory: true)
    try manager.createDirectory(at: folder, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    defer { try? manager.removeItem(at: folder) }

    let prepared = folder.appendingPathComponent(enforceOnlineLimit ? "audio.m4a" : "audio.caf")
    try prepare(source: source, in: folder, destination: prepared,
      enforceOnlineLimit: enforceOnlineLimit)
    try Task.checkCancellation()
    let result = try await transcribe(prepared)
    try Task.checkCancellation()
    return result
  }

  private static func prepare(
    source: Source, in folder: URL, destination: URL, enforceOnlineLimit: Bool
  ) throws {
    let sourceURL: URL
    switch source {
    case .file(let url):
      sourceURL = url
    case .bytes(let data):
      sourceURL = folder.appendingPathComponent("input.audio")
      try data.write(to: sourceURL)
    }

    guard sourceURL.isFileURL else { throw AudioFileTranscriptionError.invalidAudio }
    let scoped = sourceURL.startAccessingSecurityScopedResource()
    defer { if scoped { sourceURL.stopAccessingSecurityScopedResource() } }
    let values = try sourceURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
    guard values.isRegularFile == true, values.isSymbolicLink != true else {
      throw AudioFileTranscriptionError.invalidAudio
    }
    do {
      try encode(sourceURL, to: destination, enforceOnlineLimit: enforceOnlineLimit)
      try checkSize(of: destination, enforceOnlineLimit: enforceOnlineLimit)
    } catch is CancellationError {
      throw CancellationError()
    } catch TranscriptionError.fileTooLarge {
      throw TranscriptionError.fileTooLarge
    } catch {
      throw AudioFileTranscriptionError.invalidAudio
    }
  }

  private static func encode(
    _ source: URL, to destination: URL, enforceOnlineLimit: Bool
  ) throws {
    // AVAudioFile decodes a local file in bounded buffers and lets us write only its audio samples.
    let input = try AVAudioFile(forReading: source)
    let format = input.processingFormat
    guard input.length > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_768)
    else { throw AudioFileTranscriptionError.invalidAudio }

    let settings = enforceOnlineLimit ? [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVSampleRateKey: format.sampleRate,
      AVNumberOfChannelsKey: format.channelCount
    ] : format.settings
    let output = try AVAudioFile(forWriting: destination, settings: settings,
      commonFormat: format.commonFormat, interleaved: format.isInterleaved)

    while input.framePosition < input.length {
      try Task.checkCancellation()
      try input.read(into: buffer)
      guard buffer.frameLength > 0 else { throw AudioFileTranscriptionError.invalidAudio }
      try output.write(from: buffer)
      try checkSize(of: destination, enforceOnlineLimit: enforceOnlineLimit)
    }
  }

  private static func checkSize(of url: URL, enforceOnlineLimit: Bool) throws {
    guard enforceOnlineLimit else { return }
    // A fresh stat includes bytes appended by the encoder since the preceding buffer.
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    if let size = attributes[.size] as? Int,
      TranscriptionService.exceedsRemoteUploadLimit(byteCount: size)
    {
      throw TranscriptionError.fileTooLarge
    }
  }
}
