import UIKit

/// Allow the host to finalize speech and deliver the result after the microphone closes.
/// Background execution is bounded by both iOS and the result acknowledgement window.
@MainActor
final class VoiceHandoff {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    func begin(expired: @escaping @MainActor () -> Void) {
        guard identifier == .invalid else { return }
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Finish keyboard dictation") { [weak self] in
            self?.end()
            expired()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        let previous = identifier
        identifier = .invalid
        UIApplication.shared.endBackgroundTask(previous)
    }
}

extension Dictation {
    var keepsScreenAwake: Bool {
        !armed && (phase == .listening || phase == .finishing)
    }

    var acknowledged: Bool {
        guard let command: VoiceControl = VoiceLink.read(.control) else { return false }
        return isAcknowledgement(command)
    }

    func isAcknowledgement(_ command: VoiceControl) -> Bool {
        status.phase == .result && command.session == status.session &&
            command.id == status.request && (command.operation == .consume || command.operation == .cancel)
    }

    func drainResult() {
        guard let resultGrace else {
            handoff.begin { [weak self] in self?.interrupt() }
            self.resultGrace = Date().addingTimeInterval(30)
            voice.endCapture()
            return
        }
        guard resultGrace <= Date() else { return }
        if status.phase == .result {
            completeKeyboardResult(recover: !acknowledged)
        } else {
            interrupt()
        }
    }

    func completeKeyboardResult(recover: Bool, selected: SpeechVersion? = nil) {
        guard status.phase == .result else { return }
        let generated = selected != .original && status.original != nil
        onKeyboardText(status.value(for: selected), selected == .original ? .dictation : status.mode,
                       recover, generated)
        guard status.expires <= Date() else { readyAgain(); return }
        let completed = status
        stop()
        if recover {
            let response = VoiceStatus(session: completed.session, request: completed.request, phase: .returned,
                                       expires: Date().addingTimeInterval(4), heartbeat: Date())
            do { try VoiceLink.write(response, to: .status) } catch { problem = "tastatur nicht erreichbar." }
        }
    }
}
