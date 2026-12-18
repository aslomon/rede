import Foundation

extension Dictation: SpeechSource {
    var display: SpeechDisplay? {
        guard !armed, !preparingStandby else { return nil }
        switch phase {
        case .preparing: return SpeechDisplay(phase: .starting)
        case .listening: return SpeechDisplay(phase: .listening, transcript: partial,
                                              since: recordingSince, level: level)
        case .finishing: return SpeechDisplay(phase: .finishing, transcript: partial)
        case .idle, .importing: return nil
        }
    }
}
