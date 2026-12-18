import Foundation

/// One-shot upload of a user-selected file to /v1/audio/transcriptions (gpt-transcribe).
/// Nothing is written to disk; no retries (each request is billable).
enum FileSpeechUploader {
  private static let maxFileBytes = 26_214_400
  private static let mimeTypes = [
    "flac": "audio/flac", "mp3": "audio/mpeg", "mp4": "audio/mp4", "mpeg": "audio/mpeg",
    "mpga": "audio/mpeg", "m4a": "audio/mp4", "ogg": "audio/ogg", "wav": "audio/wav",
    "webm": "audio/webm"
  ]

  private struct Response: Decodable { let text: String }

  @concurrent
  static func transcribe(
    file: URL, language: String, key: String, allowed: @escaping @Sendable () -> Bool
  ) async throws -> String {
    guard allowed() else { throw OnlineTranscriberError.consentWithdrawn }
    guard let key = SpeechEndpoint.validatedKey(key) else {
      throw OnlineTranscriberError.invalidKey
    }
    let ext = file.pathExtension.lowercased()
    guard let mime = mimeTypes[ext] else { throw OnlineTranscriberError.unsupportedFile }
    let audio = try readAudio(file)
    let boundary = "cloudspeech-\(UUID().uuidString)"
    let body = multipartBody(
      audio: audio, mime: mime, ext: ext, boundary: boundary,
      languageCode: SpeechEndpoint.languageCode(language)
    )
    var request = URLRequest(url: SpeechEndpoint.transcriptionURL)
    request.httpMethod = "POST"
    request.timeoutInterval = 300
    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    request.setValue(
      "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    guard allowed() else { throw OnlineTranscriberError.consentWithdrawn }
    return try await send(request, body: body, allowed: allowed)
  }

  private static func readAudio(_ file: URL) throws -> Data {
    let scoped = file.startAccessingSecurityScopedResource()
    defer { if scoped { file.stopAccessingSecurityScopedResource() } }
    let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard values?.isRegularFile == true, let size = values?.fileSize else {
      throw OnlineTranscriberError.fileUnreadable
    }
    guard size <= maxFileBytes else { throw OnlineTranscriberError.fileTooLarge }
    guard let data = try? Data(contentsOf: file, options: .mappedIfSafe), data.count <= maxFileBytes
    else {
      throw OnlineTranscriberError.fileUnreadable
    }
    return data
  }

  private static func send(
    _ request: URLRequest, body: Data, allowed: @escaping @Sendable () -> Bool
  ) async throws -> String {
    let session = URLSession(
      configuration: SpeechEndpoint.ephemeralConfiguration(requestTimeout: 300))
    defer { session.invalidateAndCancel() }
    let delegate = SpeechTaskDelegate(allowed: allowed)
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.upload(for: request, from: body, delegate: delegate)
    } catch {
      if delegate.wasWithdrawn { throw OnlineTranscriberError.consentWithdrawn }
      switch (error as? URLError)?.code {
      case .cancelled: throw OnlineTranscriberError.cancelled
      case .timedOut: throw OnlineTranscriberError.timedOut
      default: throw OnlineTranscriberError.network
      }
    }
    // Foundation returns the HTTP status only via URLResponse.
    guard let http = response as? HTTPURLResponse else {
      throw OnlineTranscriberError.protocolFailure
    }
    guard http.statusCode == 200 else { throw SpeechEndpoint.error(forStatus: http.statusCode) }
    guard let result = try? JSONDecoder().decode(Response.self, from: data) else {
      throw OnlineTranscriberError.protocolFailure
    }
    return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func multipartBody(
    audio: Data, mime: String, ext: String, boundary: String, languageCode: String?
  ) -> Data {
    var body = Data()
    func field(_ name: String, _ value: String) {
      body.append(
        Data(
          "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"
            .utf8))
    }
    field("model", SpeechEndpoint.fileModel)
    if let languageCode { field("languages[]", languageCode) }
    body.append(
      Data(
        ("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"audio.\(ext)\"\r\n"
          + "Content-Type: \(mime)\r\n\r\n").utf8))
    body.append(audio)
    body.append(Data("\r\n--\(boundary)--\r\n".utf8))
    return body
  }
}
