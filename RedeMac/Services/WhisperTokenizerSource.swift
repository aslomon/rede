import CryptoKit
import Foundation

struct WhisperTokenizerSource {
  let repository: String
  let revision: String
  let checksums: [String]

  static func source(for modelName: String) -> Self? {
    guard let repository = LocalWhisperTokenizer.repository(modelName) else { return nil }
    return source(repository: repository)
  }

  static func source(repository: String) -> Self? {
    switch repository {
    case "openai/whisper-small":
      return Self(
        repository: "openai/whisper-small", revision: "973afd24965f72e36ca33b3055d56a652f456b4d",
        checksums: [
          "27fc476bfe7f17299480be2273fc0608e4d5a99aba2ab5dec5374b4482d1a566",
          "2a4c4281cf9f51ac6ccc406fdc711a087afe6530f671fa7b80953edc498275ce",
        ])
    case "openai/whisper-large-v3":
      return Self(
        repository: "openai/whisper-large-v3", revision: "06f233fe06e710322aca913c1bc4249a0d71fce1",
        checksums: [
          "6d8cbd7cd0d8d5815e478dac67b85a26bbe77c1f5e0c6d76d1ce2abc0e5f21ca",
          "844b642c73a91359722f47b35705f7174686df33d252695d8572cf9ac03a6389",
        ])
    default:
      return nil
    }
  }

  func download(
    into folder: URL, fetch: (URL) async throws -> (Data, URLResponse) = { url in
      try await URLSession.shared.data(from: url)
    }
  ) async throws {
    for (filename, checksum) in zip(LocalWhisperTokenizer.filenames, checksums) {
      let url = URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)/\(filename)")!
      let (data, response) = try await fetch(url)
      guard let response = response as? HTTPURLResponse, response.statusCode == 200,
        SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == checksum
      else {
        throw LocalTranscriptionError.tokenizerDownloadInvalid(repository)
      }
      try data.write(to: folder.appendingPathComponent(filename), options: .atomic)
    }
  }
}
