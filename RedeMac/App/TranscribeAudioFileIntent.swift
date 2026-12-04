import AppIntents
import Foundation
import UniformTypeIdentifiers

struct TranscribeAudioFileIntent: AppIntent {
  static let title: LocalizedStringResource = "Audiodatei transkribieren"
  static let description = IntentDescription(
    "Gibt den gesprochenen Inhalt einer Audiodatei als Text zurück. Verwendet den in rede eingestellten lokalen oder Online-Modus.")

  @Parameter(title: "Audiodatei")
  var audioFile: IntentFile

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$audioFile) transkribieren")
  }

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> {
    let text: String
    if let url = audioFile.fileURL {
      text = try await AppState.shared.transcribeAudioFile(.file(url))
    } else if #available(macOS 15, *) {
      text = try await audioFile.withFile(
        contentType: audioFile.type ?? .audio, allowOpenInPlace: true
      ) { url, _ in
        try await AppState.shared.transcribeAudioFile(.file(url))
      }
    } else {
      // On macOS 14, only already in-memory inputs reach this branch.
      text = try await AppState.shared.transcribeAudioFile(.bytes(audioFile.data))
    }
    return .result(value: text)
  }
}
