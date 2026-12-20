import Foundation
import Observation

@MainActor @Observable
final class Dictation {
    enum Phase { case idle, preparing, listening, finishing, importing }
    private(set) var phase: Phase = .idle
    private var requestedStandby = false
    private var started = ContinuousClock.now
    var resultGrace: Date?
    static let maximumDuration: Duration = .seconds(15 * 60)
    private(set) var partial = ""
    private(set) var level: CGFloat = 0
    var currentInstructions: (() -> [String: String])?
    private(set) var status = VoiceStatus()
    private(set) var recordingSince = Date()
    var problem: String?
    var onResult: (String, CloudPermit?) -> Void = { _, _ in }
    private var cloud: CloudPermit?
    private var field = WritingDestination.standard
    let voice = VoiceEngine()
    var editorWindow: UUID?
    var editorGrant: UUID?
    let handoff = VoiceHandoff()
    private var preferences = WritingPreferences()
    private var job: Task<Void, Never>?
    private var watch: Task<Void, Never>?
    private var previous: Date?
    private var recoverInApp = false
    var onKeyboardText: (String, WritingMode, Bool, Bool) -> Void = { _, _, _, _ in }
    private var activeID = UUID()

    var armed: Bool { status.phase != .off }
    var dedicated: Bool { !armed && phase != .idle }
    var recording: Bool { phase == .listening }
    var preparingStandby: Bool { phase == .preparing && requestedStandby }

    init() {
        voice.onPartial = { [weak self] text in
            guard let self, recording else { return }
            partial = text
            if armed {
                status.text = text
                publish()
            }
        }
        voice.onFailure = { [weak self] message in self?.captureFailed(message) }
        publish()
    }
    func prepare(_ settings: WritingPreferences, forKeyboard: Bool, cloudID: UUID? = nil) {
        guard !armed, phase == .idle else { return }
        endEditorWindow()
        requestedStandby = forKeyboard
        preferences = settings
        problem = nil
        phase = .preparing
        launch { [self] in
            try await voice.prepare(language: settings.keyboard.language, words: settings.keyboard.terms,
                                    local: cloudID == nil)
            try Task.checkCancellation()
            if forKeyboard {
                phase = .idle
                status = VoiceStatus(phase: .ready, expires: Date().addingTimeInterval(
                    TimeInterval(settings.readinessMinutes * 60)))
                publish()
            } else {
                try begin(cloudID, field: .standard)
            }
            startMonitoring()
        }
    }
    func transcribe(_ file: URL, settings: WritingPreferences, cloudID: UUID?) {
        guard !armed, phase == .idle else { return }
        endEditorWindow()
        phase = .importing
        launch { [self] in
            let granted = file.startAccessingSecurityScopedResource()
            defer { if granted { file.stopAccessingSecurityScopedResource() } }
            let provider = try CloudPermit.resolve(cloudID)
            let text = try await voice.importAudio(file, settings: settings, cloud: provider)
            try Task.checkCancellation()
            phase = .idle
            onResult(settings.applyDictionary(text), provider)
        }
    }
    func takeEditorSession(_ settings: WritingPreferences) {
        preferences = settings
        if armed {
            status = VoiceStatus()
            publish()
        }
    }

    func begin(_ cloudID: UUID?, field: WritingDestination, window: UUID? = nil) throws {
        self.field = field
        cloud = try CloudPermit.resolve(cloudID)
        try voice.start(cloud: cloud, window: window)
        partial = ""
        level = 0
        recordingSince = Date()
        started = .now
        phase = .listening
        if armed {
            status.startedAt = recordingSince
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
            partial = corrected
            if armed, status.request != nil {
                try await deliver(corrected)
            } else {
                let provider = cloud
                stop()
                onResult(corrected, provider)
            }
        }
    }
    private func deliver(_ transcript: String) async throws {
        if let currentInstructions { preferences.instructions = currentInstructions() }
        let result = try await KeyboardResult.make(transcript, status: status, settings: preferences,
                                                   cloud: cloud, field: field)
        try Task.checkCancellation()
        phase = .idle
        status.phase = .result
        status.mode = result.mode
        status.text = result.text
        status.original = result.original
        status.alternate = result.alternate
        status.notice = result.notice
        partial = ""
        if recoverInApp { completeKeyboardResult(recover: true); return }
        if status.expires <= Date() { drainResult() }
        publish()
    }
    func stop() {
        editorWindow = nil
        editorGrant = nil
        recoverInApp = false
        cloud = nil
        activeID = UUID()
        resultGrace = nil
        watch?.cancel()
        job?.cancel()
        handoff.end()
        voice.close()
        partial = ""
        level = 0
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
    func interrupt() {
        let draft = status.phase == .result ? status.text : partial
        let mode = status.phase == .result ? status.mode : .dictation
        let consumed = acknowledged
        let generated = status.phase == .result && status.original != nil
        stop()
        if !consumed && !draft.isEmpty { onKeyboardText(draft, mode, true, generated) }
    }
    private func captureFailed(_ message: String) {
        if editorWindow != nil && phase == .idle { stop() } else { fail(message) }
    }
    private func fail(_ message: String) {
        let failed = status
        let draft = partial
        stop()
        if !draft.isEmpty { onKeyboardText(draft, .dictation, true, false) }
        problem = draft.isEmpty ? message : message + " der bisherige text liegt in rede."
        if let request = failed.request {
            let error = VoiceStatus(session: failed.session, request: request, phase: .failed,
                                    text: message, expires: Date().addingTimeInterval(3), heartbeat: Date())
            do { try VoiceLink.write(error, to: .status) } catch { problem = "verbindung zur tastatur fehlgeschlagen." }
        }
    }
    private func publish() {
        status.heartbeat = Date()
        do { try VoiceLink.write(status, to: .status) } catch {
            if armed { interrupt(); problem = "gemeinsamer speicher nicht verfügbar." }
        }
    }

}

@MainActor
extension Dictation {
    func startMonitoring() {
        watch?.cancel()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(130))
                guard !Task.isCancelled, let self else { return }
                if recording {
                    if started.duration(to: .now) >= Self.maximumDuration {
                        finish()
                    } else {
                        level = voice.sample()
                        if armed { status.level = level }
                    }
                }
                guard armed else { continue }
                if let control: VoiceControl = VoiceLink.read(.control) { receive(control) }
                refreshWindow()
                guard armed else { return }
                if status.expires <= Date() { expireReadiness() }
                let interval = recording ? 0.24 : 1.0
                if armed && -status.heartbeat.timeIntervalSinceNow >= interval { publish() }
            }
        }
    }
    private func refreshWindow() {
        guard status.phase == .ready, editorWindow == nil else { return }
        let window = VisibleKeyboard.current(for: status.session)
        guard status.buffering != window else { return }
        voice.buffer(window)
        status.buffering = window
        publish()
    }

    private func receive(_ control: VoiceControl) {
        guard control.session == status.session, control.created != previous,
              abs(control.created.timeIntervalSinceNow) < 3 || isAcknowledgement(control) else { return }
        previous = control.created
        if control.operation == .start {
            guard status.phase == .ready, phase == .idle, status.expires > Date() else { return }
            status.mode = control.mode
            status.wantsVariants = control.variants
            status.request = control.id
            do {
                let confirmed = control.window == VisibleKeyboard.current(for: status.session)
                status.buffering = nil
                try begin(control.cloudID, field: control.destination ?? .standard,
                          window: confirmed ? control.window : nil)
            } catch { fail(error.localizedDescription) }
            return
        }
        guard control.id == status.request else { return }
        if recording && (control.operation == .configure || control.operation == .finish) {
            status.mode = control.mode
            status.wantsVariants = control.variants
        }
        execute(control)
    }
    private func execute(_ control: VoiceControl) {
        switch control.operation {
        case .finish: finish()
        case .consume: completeKeyboardResult(recover: false, selected: control.selected)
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
        case .start, .configure: break
        }
    }
    private func expireReadiness() {
        switch status.phase {
        case .listening: return
        case .finishing, .result: drainResult()
        default:
            stop()
        }
    }
    func readyAgain() {
        handoff.end()
        resultGrace = nil
        recoverInApp = false
        cloud = nil
        phase = .idle
        partial = ""
        status = VoiceStatus(session: status.session, phase: .ready, expires: status.expires)
        publish()
    }
}
