import Foundation

/// The same approved factual failure copy as LocalASRSettingsCopy, without importing the UI layer.
enum LocalASRWorkflowFailure {
  // An exhaustive typed-error copy table is intentionally a single switch.
  // swiftlint:disable:next cyclomatic_complexity
  static func message(_ failure: LocalASRFailure) -> String {
    switch failure {
    case .noSpeech: return TranscriptionQualityService.noSpeechMessage
    case .unsupported: return "wird auf diesem Mac nicht unterstützt."
    case .assetsMissing: return "die modelldateien fehlen noch — lade sie zuerst."
    case .notVerified: return "noch nicht geprüft — tippe auf „prüfen“."
    case .integrity: return "die dateien haben die prüfung nicht bestanden."
    case .invalidAudio: return "die aufnahme ließ sich nicht lesen."
    case .engineFailed: return "die engine hat einen fehler gemeldet."
    case .overflow: return "die engine kam mit der audiomenge nicht mit."
    case .timeout: return "die engine hat zu lange gebraucht."
    case .cancelled: return "abgebrochen."
    case .downloadStatus(let status): return "der download-server antwortete mit status \(status)."
    }
  }
}
