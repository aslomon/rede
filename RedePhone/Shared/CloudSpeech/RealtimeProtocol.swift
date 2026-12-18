import Foundation

enum Outbound {
  case audio(Data)
  case commit
}

/// Seam for the websocket so the integrator can drive the transcriber with mock events.
protocol RealtimeSocket: AnyObject, Sendable {
  func connect()
  func send(_ text: String) async throws(OnlineTranscriberError)
  func receive() async throws(OnlineTranscriberError) -> String
  func ping() async throws(OnlineTranscriberError)
  func close()
}

enum RealtimeWire {
  private static let encoder = JSONEncoder()
  private static let decoder = JSONDecoder()

  static func sessionUpdate(languageCode: String?) -> String? {
    encode(SessionUpdate(languageCode: languageCode))
  }

  static func frame(_ outbound: Outbound) -> String? {
    switch outbound {
    case .audio(let pcm): encode(AudioAppend(audio: pcm.base64EncodedString()))
    case .commit: encode(CommitEvent())
    }
  }

  static func decode(_ text: String) -> ServerEvent? {
    try? decoder.decode(ServerEvent.self, from: Data(text.utf8))
  }

  private static func encode(_ value: some Encodable) -> String? {
    guard let data = try? encoder.encode(value) else { return nil }
    return String(data: data, encoding: .utf8)
  }
}

private struct AudioAppend: Encodable {
  let type = "input_audio_buffer.append"
  let audio: String
}

private struct CommitEvent: Encodable {
  let type = "input_audio_buffer.commit"
}

/// session.update for a transcription session: PCM16 24 kHz, gpt-live-transcribe, turn detection off.
private struct SessionUpdate: Encodable {
  let type = "session.update"
  let session: Session

  init(languageCode: String?) {
    session = Session(languageCode: languageCode)
  }

  struct Session: Encodable {
    let type = "transcription"
    let audio: Audio

    init(languageCode: String?) {
      audio = Audio(input: Input(languageCode: languageCode))
    }
  }

  struct Audio: Encodable { let input: Input }

  enum AudioKeys: String, CodingKey {
      case format, transcription
      case turnDetection = "turn_detection"
    }

  struct Input: Encodable {
    let format = Format()
    let transcription: Transcription

    init(languageCode: String?) {
      transcription = Transcription(languages: languageCode.map { [$0] })
    }

    func encode(to encoder: Encoder) throws {
      var container = encoder.container(keyedBy: AudioKeys.self)
      try container.encode(format, forKey: .format)
      try container.encode(transcription, forKey: .transcription)
      try container.encodeNil(forKey: .turnDetection)
    }
  }

  struct Format: Encodable {
    let type = "audio/pcm"
    let rate = 24_000
  }

  struct Transcription: Encodable {
    let model = SpeechEndpoint.liveModel
    let languages: [String]?
  }
}

/// Only the fields we use. Error messages are deliberately not decoded, so they can never be logged.
struct ServerEvent: Decodable {
  let type: String
  let itemID: String?
  let delta: String?
  let transcript: String?
  let errorCode: String?

  private enum CodingKeys: String, CodingKey {
    case type, delta, transcript, error
    case itemID = "item_id"
  }

  private enum ErrorKeys: String, CodingKey { case code, type }
  private struct ErrorBody: Decodable {
    let code: String?
    let type: String?

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: ErrorKeys.self)
      code = try? container.decode(String.self, forKey: .code)
      type = try? container.decode(String.self, forKey: .type)
    }
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    type = try container.decode(String.self, forKey: .type)
    itemID = try? container.decode(String.self, forKey: .itemID)
    delta = try? container.decode(String.self, forKey: .delta)
    transcript = try? container.decode(String.self, forKey: .transcript)
    let body = try? container.decode(ErrorBody.self, forKey: .error)
    errorCode = (body?.code ?? body?.type)?.lowercased()
  }
}
