import AVFoundation
import Foundation
import Speech

@MainActor
final class VoicePermissionSetup {
    private var waiter: CheckedContinuation<Bool, Error>?
    private var cancelled = false

    func authorizeSpeech() async throws {
        try checkCancellation()
        try checkUsageDescription("NSSpeechRecognitionUsageDescription")
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return
        case .notDetermined:
            let authorized = try await request { callback in
                SFSpeechRecognizer.requestAuthorization { @Sendable status in callback(status == .authorized) }
            }
            guard authorized else { throw VoiceEngineError.speechPermission }
        default: throw VoiceEngineError.speechPermission
        }
    }

    func authorizeMicrophone() async throws {
        try checkCancellation()
        try checkUsageDescription("NSMicrophoneUsageDescription")
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return
        case .undetermined:
            let granted = try await request { callback in
                AVAudioApplication.requestRecordPermission(completionHandler: callback)
            }
            guard granted else { throw VoiceEngineError.microphonePermission }
        default: throw VoiceEngineError.microphonePermission
        }
    }

    func checkCancellation() throws {
        if cancelled { throw CancellationError() }
        try Task.checkCancellation()
    }

    func cancel() {
        cancelled = true
        resolve(.failure(CancellationError()))
    }

    private func checkUsageDescription(_ key: String) throws {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw VoiceEngineError.usageDescription(key)
        }
    }

    private func request(
        _ prompt: (@escaping @Sendable (Bool) -> Void) -> Void
    ) async throws -> Bool {
        try checkCancellation()
        let granted = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiter = continuation
                prompt { [weak self] granted in
                    DispatchQueue.main.async { [weak self] in self?.resolve(.success(granted)) }
                }
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.cancel() }
        }
        try checkCancellation()
        return granted
    }

    private func resolve(_ result: Result<Bool, Error>) {
        let continuation = waiter
        waiter = nil
        continuation?.resume(with: result)
    }
}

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
