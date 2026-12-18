import AVFoundation
import Foundation
import Speech

@MainActor
final class VoicePermissionSetup {
    static var granted: Bool {
        AVAudioApplication.shared.recordPermission == .granted &&
            (CloudPermit.currentID != nil || SFSpeechRecognizer.authorizationStatus() == .authorized)
    }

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
