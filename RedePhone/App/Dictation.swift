import Foundation
import Observation

@MainActor @Observable
final class Dictation {
    enum Phase { case idle, preparing, listening, finishing, importing }
    private(set) var phase: Phase = .idle
    private(set) var partial = ""
    private(set) var levels: [CGFloat] = []
    private(set) var status = VoiceStatus()
    private(set) var recordingSince = Date()
    var problem: String?
    var onResult: (String) -> Void = { _ in }
    private let voice = VoiceEngine()
    private var preferences = WritingPreferences()
    private var job: Task<Void, Never>?
    private var watch: Task<Void, Never>?
    private var previous: Date?
    private var recoverInApp = false
    var onKeyboardText: (String, WritingMode, Bool) -> Void = { _, _, _ in }
    private var activeID = UUID()

    var armed: Bool { status.phase != .off }
    var dedicated: Bool { !armed && phase != .idle }
    var recording: Bool { phase == .listening }

    init() {
        voice.onPartial = { [weak self] text in
            guard let self, recording else { return }
            partial = text
            if armed {
                status.text = String(text.suffix(100))
                publish()
            }
        }
        voice.onFailure = { [weak self] message in self?.fail(message) }
        publish()
    }

    func prepare(_ settings: WritingPreferences, forKeyboard: Bool) {
        guard !armed, phase == .idle else { return }
        preferences = settings
        problem = nil
        phase = .preparing
        launch { [self] in
            try await voice.prepare(language: settings.keyboard.language, words: settings.keyboard.terms)
            try Task.checkCancellation()
            if forKeyboard {
                phase = .idle
                status = VoiceStatus(phase: .ready, expires: Date().addingTimeInterval(
                    TimeInterval(settings.readinessMinutes * 60)))
                publish()
            } else {
                try begin()
            }
            startMonitoring()
        }
    }

    func transcribe(_ file: URL, settings: WritingPreferences) {
        guard !armed, phase == .idle else { return }
        phase = .importing
        launch { [self] in
            let granted = file.startAccessingSecurityScopedResource()
            defer { if granted { file.stopAccessingSecurityScopedResource() } }
            let text = try await voice.transcribe(file: file, language: settings.keyboard.language,
                                                  words: settings.keyboard.terms)
            try Task.checkCancellation()
            phase = .idle
            onResult(settings.applyDictionary(text))
        }
    }

    func begin() throws {
        try voice.start()
        partial = ""
        levels = []
        recordingSince = Date()
        phase = .listening
        if armed {
            status.phase = .listening
            publish()
        }
    }

    func finish() {
        guard recording else { return }
        phase = .finishing
        if armed {
            status.phase = .finishing
            publish()
        }
        launch { [self] in
            let text = try await voice.finish()
            try Task.checkCancellation()
            let corrected = preferences.applyDictionary(text)
            if armed, status.request != nil {
                try await deliver(corrected)
            } else {
                stop()
                onResult(corrected)
            }
        }
    }

    /// A keyboard command can request a local rewrite of its own speech, never a network request.
    private func deliver(_ transcript: String) async throws {
        let mode = status.mode
        var output = transcript
        if mode != .dictation {
            var local = preferences
            local.online = false
            let instruction = local.instruction(for: mode)
            let service = RewriteService(preferences: local)
            do {
                let draft = try await service.rewrite(transcript, instruction: instruction, alternate: false)
                output = draft.text
            } catch {
                try Task.checkCancellation()
                // If the local model is unavailable, the keyboard offers the transcript explicitly.
                output = transcript
            }
        }
        try Task.checkCancellation()
        phase = .idle
        status.phase = .result
        status.text = output
        status.original = output == transcript ? nil : transcript
        partial = ""
        if recoverInApp || status.expires <= Date() {
            completeKeyboardResult(recover: true)
        } else {
            publish()
        }
    }

    func stop() {
        recoverInApp = false
        activeID = UUID()
        watch?.cancel()
        job?.cancel()
        voice.close()
        partial = ""
        levels = []
        phase = .idle
        status = VoiceStatus()
        publish()
    }

    private func launch(_ work: @escaping @MainActor () async throws -> Void) {
        let id = UUID()
        activeID = id
        job = Task { [weak self] in
            do { try await work() } catch {
                guard let self, activeID == id else { return }
                fail(error.localizedDescription)
            }
        }
    }

    private func fail(_ message: String) {
        let failed = status
        stop()
        problem = message
        if let request = failed.request {
            let error = VoiceStatus(session: failed.session, request: request, phase: .failed,
                                    text: message, expires: Date().addingTimeInterval(3), heartbeat: Date())
            do { try VoiceLink.write(error, to: .status) } catch { problem = "verbindung zur tastatur fehlgeschlagen." }
        }
    }

    private func publish() {
        status.heartbeat = Date()
        do { try VoiceLink.write(status, to: .status) } catch {
            if armed { stop(); problem = "gemeinsamer speicher nicht verfügbar." }
        }
    }

    private func startMonitoring() {
        watch?.cancel()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(130))
                guard !Task.isCancelled, let self else { return }
                if recording {
                    if !armed {
                        levels = Array(levels.suffix(37)) + [CGFloat(voice.level)]
                    }
                    if -recordingSince.timeIntervalSinceNow >= 55 { finish() }
                }
                guard armed else { continue }
                if let control: VoiceControl = VoiceLink.read(.control) { receive(control) }
                guard armed else { return }
                if status.expires <= Date() { expireReadiness() }
                if armed && -status.heartbeat.timeIntervalSinceNow >= 1 { publish() }
            }
        }
    }

    private func receive(_ control: VoiceControl) {
        guard control.session == status.session, control.created != previous,
              abs(control.created.timeIntervalSinceNow) < 3 else { return }
        previous = control.created
        if control.operation == .start {
            guard status.phase == .ready, phase == .idle, status.expires > Date() else { return }
            status.mode = control.mode
            status.request = control.id
            do { try begin() } catch { fail(error.localizedDescription) }
            return
        }
        guard control.id == status.request else { return }
        execute(control.operation)
    }

    private func execute(_ operation: VoiceControl.Operation) {
        switch operation {
        case .finish: finish()
        case .consume: completeKeyboardResult(recover: false)
        case .recover:
            recoverInApp = true
            if recording { finish() }
            if status.phase == .result { completeKeyboardResult(recover: true) }
        case .close: stop()
        case .cancel:
            activeID = UUID()
            job?.cancel()
            voice.cancelUtterance()
            if voice.isReady { readyAgain() } else { stop() }
        case .start: break
        }
    }

    private func expireReadiness() {
        if recording { finish() }
        switch status.phase {
        case .finishing:
            voice.endCapture()
        case .result:
            completeKeyboardResult(recover: true)
        default:
            stop()
        }
    }

    private func completeKeyboardResult(recover: Bool) {
        guard status.phase == .result else { return }
        onKeyboardText(status.text, status.mode, recover)
        guard status.expires <= Date() else { readyAgain(); return }
        let completed = status
        stop()
        if recover {
            let response = VoiceStatus(session: completed.session, request: completed.request, phase: .returned,
                                       expires: Date().addingTimeInterval(4), heartbeat: Date())
            do { try VoiceLink.write(response, to: .status) } catch { problem = "tastatur nicht erreichbar." }
        }
    }

    private func readyAgain() {
        recoverInApp = false
        phase = .idle
        partial = ""
        status.request = nil
        status.mode = .dictation
        status.original = nil
        status.text = ""
        status.phase = .ready
        publish()
    }
}
