import Foundation

enum LocalTranscriptionReadiness {
  /// Installed but unverified assets can take the existing bounded offline file-verification path.
  /// An unavailable selected engine may fall back only to an already installed Whisper model.
  static func canTranscribe(
    selection: LocalASRSelection?, readiness: LocalASRReadiness, whisperInstalled: Bool
  ) -> Bool {
    if whisperInstalled { return true }
    guard let selection, LocalASRCatalog.model(for: selection) != nil else { return false }
    return readiness.canTranscribe || readiness.state == .notVerified
  }
}
