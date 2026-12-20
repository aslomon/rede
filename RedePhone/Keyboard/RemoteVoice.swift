import Foundation
import Observation
import Speech

@MainActor @Observable
final class RemoteVoice: SpeechSource {
    private(set) var direct: DirectDictation?
    private var level: CGFloat = 0
    let capture = KeyboardCapture()
    var inputStream: MicrophoneStream? { direct?.stream ?? capture.prepared }
    var idle: Bool { request == nil && guide == nil && offer.isEmpty }

    private var completion: Task<Void, Never>?
    private var localDraft: VoiceStatus?
    private var savedChoice = SpeechVersion.first
    var hasDraft: Bool { localDraft != nil && request == nil && offer.isEmpty }

    func restore(in field: UUID) {
        guard hasDraft, let localDraft else { return }
        document = field
        preview.show(localDraft)
        preview.selected = savedChoice
        self.localDraft = nil
        message = "letztes diktat"
        changed()
    }
    var onResult: () -> Void = {}
    private var finishPending = false
    private var mode = WritingMode.dictation
    private var cloudID: UUID?
    private var field = WritingDestination.standard
    let preview = SpeechPreview()
    private var variants = false
    private(set) var guide: MicrophoneGuide?
    var offer: String { preview.text }
    var changed: () -> Void = {}
    private(set) var message = ""
    private(set) var recording = false
    private var startedAt: Date?
    private var transcript = ""
    var display: SpeechDisplay? {
        guard request != nil, offer.isEmpty else { return nil }
        if finishing { return SpeechDisplay(phase: .finishing, transcript: transcript) }
        guard recording else { return SpeechDisplay(phase: .starting) }
        return SpeechDisplay(phase: .listening, transcript: transcript, since: startedAt, level: level)
    }
    private var request: UUID?
    private var document: UUID?
    private var session: UUID?
    private var monitor: Task<Void, Never>?
    private var finishing = false

    func configure(_ options: KeyboardOptions) {
        mode = options.mode
        variants = options.variants
        if session != nil && recording && !finishing { send(.configure) }
    }

    func requireAccess() { help(.fullAccess) }

    func toggle(document: UUID, options: KeyboardOptions, cloudID: UUID?,
                field: WritingDestination, released: Bool) {
        if recording { return finishWhenReady() }
        guard request == nil else { return }
        self.document = document
        self.cloudID = cloudID
        self.field = field
        configure(options)
        request = UUID()
        message = ""
        guide = nil
        guard let status: VoiceStatus = VoiceLink.read(.status), status.current else {
            return startDirect(options, document: document, released: released)
        }
        guard status.phase == .ready else { return notice("rede ist noch beschäftigt") }
        session = status.session
        changed()
        let window = capture.takeHost(session: status.session, document: document, released: released)
        send(.start, window: window)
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
            if let direct { finishDirect(direct) } else { send(.finish) }
        } else if direct != nil {
            leave()
        } else { finishPending = true }
    }

    private func step(since start: Date) -> Bool {
        guard let state: VoiceStatus = VoiceLink.read(.status), state.session == session, state.current else {
            notice("tastatur-mikrofon aus")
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
            confirmStart(state.startedAt)
            if !finishing { transcript = state.text; level = state.level ?? 0 }
        case .finishing: finishing = true
        case .result:
            recording = false
            if offer.isEmpty { preview(state) }
        case .returned: notice("tastatur-mikrofon aus. dein diktat liegt in rede."); return false
        case .failed: notice(state.text); return false
        default: notice("tastatur-mikrofon aus"); return false
        }
        changed()
        return true
    }

    private func confirmStart(_ date: Date?) {
        guard !recording else { return }
        recording = true
        startedAt = date ?? Date()
        if finishPending { finishWhenReady() } else if session != nil { send(.configure) }
    }

}

extension RemoteVoice {
    private func startDirect(_ options: KeyboardOptions, document: UUID, released: Bool) {
        guard MicrophoneStream.authorized,
              cloudID != nil || SFSpeechRecognizer.authorizationStatus() == .authorized else {
            return help(.permissions)
        }
        let cloud: CloudPermit?
        do {
            cloud = try CloudPermit.resolve(cloudID)
        } catch { return notice(error.localizedDescription) }
        let prepared = capture.takeDirect(document: document, released: released)
        guard let direct = DirectDictation(options: options, prepared: prepared, cloud: cloud, field: field) else {
            return help(.start)
        }
        self.direct = direct
        direct.stream.onLevel = { [weak self] sample in self?.level = sample }
        direct.onReady = { [weak self] in self?.confirmStart(nil) }
        direct.onPartial = { [weak self] in self?.transcript = $0 }
        direct.onFailure = { [weak self] in self?.directFailed() }
        direct.onLimit = { [weak self] in self?.finishWhenReady() }
        changed()
    }

    private func finishDirect(_ source: DirectDictation) {
        completion = Task { [weak self] in
            guard let self else { return }
            do {
                let state = try await source.finish(mode: mode, variants: variants)
                guard !Task.isCancelled, direct === source else { return }
                recording = false
                source.close()
                preview(state)
                changed()
            } catch {
                guard !Task.isCancelled, direct === source else { return }
                if transcript.isEmpty && source.stream.lastBuffer != nil
                    && (cloudID == nil || error is VoiceEngineError) {
                    notice("nichts erkannt · bitte erneut sprechen")
                } else { directFailed() }
            }
        }
    }

    private func directFailed() {
        guard let direct, offer.isEmpty else { return }
        if transcript.isEmpty, direct.stream.lastBuffer == nil { return help(.start) }
        if transcript.isEmpty, cloudID != nil { return notice("OpenAI nicht erreichbar · schlüssel und netz prüfen") }
        guard !transcript.isEmpty else { return help(.start) }
        recording = false
        direct.close()
        preview.show(VoiceStatus(phase: .result, text: transcript))
        message = "aufnahme unterbrochen"
        changed()
    }

    private func preview(_ state: VoiceStatus) {
        message = state.notice ?? ""
        preview.show(state)
        if state.mode == .dictation && state.original == nil { onResult() }
    }

    private func help(_ reason: MicrophoneGuide) {
        reset()
        guide = reason
        changed()
    }

    func moved() {
        let local = session == nil
        detach()
        notice(local ? "textfeld geändert · diktat prüfen" : "textfeld geändert · diktat liegt in rede")
    }

    func consume(in active: UUID) -> String? {
        guard !offer.isEmpty, active == document else { moved(); return nil }
        if direct == nil && session != nil {
            guard let state: VoiceStatus = VoiceLink.read(.status), state.session == session,
                  state.request == request, state.current, state.phase == .result else {
                detach()
                notice("tastatur-mikrofon aus")
                return nil
            }
        }
        let text = offer
        send(.consume)
        reset()
        return text
    }

    private func send(_ operation: VoiceControl.Operation, window: UUID? = nil) {
        guard let request, let session else { return }
        do {
            let command = VoiceControl(id: request, session: session, operation: operation, mode: mode,
                                       variants: variants, cloudID: cloudID, destination: field,
                                       selected: preview.selected, window: window)
            try VoiceLink.write(command, to: .control)
        } catch { notice("bitte vollzugriff prüfen") }
    }

    func settingsUnavailable() {
        guard request == nil else { return }
        notice("änderungen nur für diese sitzung")
    }

    func detach() {
        if direct != nil || session == nil && !offer.isEmpty {
            if !offer.isEmpty {
                localDraft = VoiceStatus(phase: .result, text: preview.values[.first] ?? offer,
                                         original: preview.values[.original], alternate: preview.values[.second],
                                         mode: preview.mode)
                savedChoice = preview.selected
            } else if !transcript.isEmpty {
                localDraft = VoiceStatus(phase: .result, text: transcript)
                savedChoice = .first
            }
        }
        capture.discard()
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
        capture.discard()
        level = 0
        direct?.close()
        direct = nil
        completion?.cancel()
        completion = nil
        monitor?.cancel()
        request = nil
        startedAt = nil
        transcript = ""
        document = nil
        session = nil
        cloudID = nil
        message = ""
        preview.values = [:]
        guide = nil
        finishPending = false
        finishing = false
        recording = false
        changed()
    }
}
