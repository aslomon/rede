import Foundation

extension VoiceEngine {
    func importAudio(_ file: URL, settings: WritingPreferences, cloud: CloudPermit?) async throws -> String {
        if let cloud {
            let text = try await OnlineTranscriber.transcribe(file: file, language: settings.keyboard.language,
                                                             key: cloud.key, allowed: cloud.allowed)
            guard !text.isEmpty else { throw VoiceEngineError.noSpeech }
            return text
        }
        return try await transcribe(file: file, language: settings.keyboard.language, words: settings.keyboard.terms)
    }
}
