import Foundation

nonisolated enum VoiceEngineError: LocalizedError, Sendable {
    case simulator, usageDescription(String), speechPermission, microphonePermission
    case unsupportedLanguage, recognizerUnavailable, modelMissing, dictationDisabled
    case noMicrophone, audioSession, routeChanged, interrupted
    case notReady, notRecording, busy, invalidFile, noSpeech, timedOut, recognitionFailed

    var errorDescription: String? {
        switch self {
        case .simulator: "Die lokale Spracherkennung benötigt ein iPhone oder iPad."
        case .usageDescription(let key): "Der App fehlt die Berechtigungsbeschreibung (\(key))."
        case .speechPermission: "Die Spracherkennung ist nicht erlaubt. Prüfe den Zugriff in den iOS-Einstellungen."
        case .microphonePermission: "Der Mikrofonzugriff ist nicht erlaubt. Prüfe den Zugriff in den iOS-Einstellungen."
        case .unsupportedLanguage: "Für diese Sprache ist auf diesem Gerät keine lokale Spracherkennung verfügbar."
        case .recognizerUnavailable: "Die lokale Spracherkennung ist gerade nicht verfügbar."
        case .modelMissing: "Die Sprachdaten für die lokale Erkennung sind auf diesem Gerät noch nicht installiert."
        case .dictationDisabled: "Die iOS-Diktierfunktion ist deaktiviert. Prüfe die Tastatureinstellungen."
        case .noMicrophone: "Es ist kein verfügbares Mikrofon angeschlossen."
        case .audioSession: "Das Mikrofon konnte nicht gestartet werden. Versuche es erneut."
        case .routeChanged: "Das Audiogerät hat sich geändert. Starte die Aufnahme erneut."
        case .interrupted: "Die Mikrofonaufnahme wurde unterbrochen. Starte die Aufnahme erneut."
        case .notReady: "Das Mikrofon ist noch nicht bereit."
        case .notRecording: "Es gibt kein aktives Diktat."
        case .busy: "Eine Spracherkennung wird bereits vorbereitet oder ausgeführt."
        case .invalidFile: "Die Audiodatei muss lokal verfügbar und lesbar sein."
        case .noSpeech: "Es wurde keine Sprache erkannt."
        case .timedOut: "Die lokale Spracherkennung hat nicht rechtzeitig ein Ergebnis geliefert."
        case .recognitionFailed: "Die lokale Spracherkennung konnte das Audio nicht verarbeiten."
        }
    }

    static func recognitionFailure(_ error: Error) -> Self {
        let error = error as NSError
        return switch (error.domain, error.code) {
        case ("kLSRErrorDomain", 102): .modelMissing
        case ("kLSRErrorDomain", 201): .dictationDisabled
        case ("kLSRErrorDomain", 300), ("kAFAssistantErrorDomain", 1101), ("kAFAssistantErrorDomain", 1107):
            .recognizerUnavailable
        case ("kAFAssistantErrorDomain", 1100): .busy
        case ("kAFAssistantErrorDomain", 1110): .noSpeech
        case ("kAFAssistantErrorDomain", 1700): .speechPermission
        default: .recognitionFailed
        }
    }
}
