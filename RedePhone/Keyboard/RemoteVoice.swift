import Foundation
import Observation

@MainActor @Observable
final class RemoteVoice {
    var onResult: () -> Void = {}
    private var finishPending = false
    private var mode = WritingMode.dictation
    private var alternative: String?
    private(set) var otherVersion: String?
    var changed: () -> Void = {}
    private(set) var message = ""
    private(set) var offer = ""
    private(set) var recording = false
    var visible: Bool { recording || !message.isEmpty || !offer.isEmpty }
    private var request: UUID?
    private var document: UUID?
    private var session: UUID?
    private var monitor: Task<Void, Never>?
    private var finishing = false

    func toggle(access: Bool, document: UUID, mode: WritingMode) {
        guard access else { return notice("für diktat vollzugriff erlauben") }
        if recording {
            guard !finishing else { return }
            finishing = true
            message = "wird übernommen …"
            send(.finish)
            return
        }
        guard request == nil else { return }
        guard let status: VoiceStatus = VoiceLink.read(.status), status.current else {
            return notice("in rede „für andere apps“ starten")
        }
        guard status.phase == .ready else { return notice("rede ist noch beschäftigt") }
        self.document = document
        self.mode = mode
        request = UUID()
        session = status.session
        message = "starte …"
        changed()
        send(.start)
        guard request != nil else { return }
        monitor = Task { [weak self] in
            let started = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled, self?.step(since: started) == true else { break }
            }
        }
    }

    func finishWhenReady() {
        guard request != nil, !finishing, offer.isEmpty else { return }
        if recording {
            finishing = true
            message = "wird eingefügt …"
            send(.finish)
        } else { finishPending = true }
    }

    private func step(since start: Date) -> Bool {
        guard let state: VoiceStatus = VoiceLink.read(.status), state.session == session, state.current else {
            notice("bereitschaft beendet")
            return false
        }
        guard state.request == request else {
            if -start.timeIntervalSinceNow < 3 { return true }
            notice("bitte rede öffnen")
            return false
        }
        return render(state)
    }

    private func render(_ state: VoiceStatus) -> Bool {
        switch state.phase {
        case .listening:
            recording = true
            if finishPending { finishWhenReady() }
            if !finishing { message = state.text.isEmpty ? "ich höre zu …" : state.text }
        case .finishing: message = "einen moment …"
        case .result:
            recording = false
            if offer.isEmpty { preview(state) }
        case .returned: notice("bereitschaft beendet. dein diktat liegt in rede."); return false
        case .failed: notice(state.text); return false
        default: notice("bereitschaft beendet"); return false
        }
        changed()
        return true
    }

    private func preview(_ state: VoiceStatus) {
        message = ""
        offer = state.text
        if let original = state.original {
            alternative = original
            otherVersion = "original"
        } else if state.mode == .dictation {
            onResult()
        } else {
            message = "nur diktat verfügbar"
        }
    }

    func toggleOriginal() {
        guard let alternative else { return }
        self.alternative = offer
        offer = alternative
        otherVersion = otherVersion == "original" ? "vorschlag" : "original"
    }

    func consume(in active: UUID) -> String? {
        guard !offer.isEmpty, active == document, let state: VoiceStatus = VoiceLink.read(.status),
              state.session == session, state.request == request, state.current, state.phase == .result else {
            detach()
            notice("textfeld gewechselt")
            return nil
        }
        let text = offer
        send(.consume)
        reset()
        return text
    }

    private func send(_ operation: VoiceControl.Operation) {
        guard let request, let session else { return }
        do {
            let command = VoiceControl(id: request, session: session, operation: operation, mode: mode)
            try VoiceLink.write(command, to: .control)
        } catch { notice("bitte vollzugriff prüfen") }
    }

    func detach() {
        if request != nil { send(.recover) }
        reset()
    }

    func leave() {
        if request != nil { send(.cancel) }
        reset()
    }

    private func notice(_ text: String) {
        reset()
        message = text
        changed()
    }

    private func reset() {
        monitor?.cancel()
        request = nil
        document = nil
        session = nil
        message = ""
        offer = ""
        alternative = nil
        otherVersion = nil
        finishPending = false
        finishing = false
        recording = false
        changed()
    }
}
