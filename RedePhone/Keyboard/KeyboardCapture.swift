import Foundation
import Observation

/// Owns only the visible keyboard's idle microphone. After a confirmed release,
/// DirectDictation or the main app takes ownership of that single stream.
@MainActor @Observable
final class KeyboardCapture {
    private(set) var prepared: MicrophoneStream?
    private var grant: UUID?
    private var document: UUID?
    private var window: UUID?
    private var host: UUID?
    private var opened = Date()
    private var failed = false
    private var retryAfter: Date?
    private var retried = false

    func moved(to current: UUID?, secure: Bool) -> Bool {
        document != current || secure && window != nil
    }

    func update(_ lead: KeyboardLookback, access: Bool, document: UUID?, idle: Bool) {
        let permit = lead.visible && access && idle && document != nil ? LookbackPermission.current : nil
        if self.document != document || grant != permit {
            // The silent page contains no field data and can survive a cursor moving to another field.
            if window != nil || grant != nil { discard() }
            self.document = document
            grant = permit
        }
        guard idle, access else {
            stop()
            lead.phase = idle && lead.visible && LookbackPermission.current != nil ? .unavailable : .off
            return
        }
        let status: VoiceStatus? = VoiceLink.read(.status)
        if let status, status.current {
            if prepared != nil || host != status.session { stop() }
            guard let permit else { lead.phase = .off; return }
            // The result is often still published until the next host control tick.
            guard status.phase == .ready else { lead.phase = .waiting; return }
            renew(lead, status: status, grant: permit)
            return
        }
        updateDirect(lead, permitted: permit != nil)
    }

    private func updateDirect(_ lead: KeyboardLookback, permitted: Bool) {
        if host != nil { stop() }
        if let retryAfter, retryAfter <= Date() {
            self.retryAfter = nil
            failed = false
            retried = true
        }
        guard !failed else { lead.phase = .unavailable; return }
        if prepared == nil { prepared = MicrophoneStream(bundle: .main) }
        guard permitted else { lead.phase = .off; return }
        guard let prepared else { lead.phase = .unavailable; return }
        listen(prepared, lead: lead)
    }

    private func listen(_ stream: MicrophoneStream, lead: KeyboardLookback) {
        if window == nil {
            let id = UUID()
            window = id
            opened = Date()
            stream.onFailure = { [weak self, weak lead, weak stream] in
                guard let self, self.window == id else { return }
                unavailable(hadAudio: stream?.lastBuffer != nil)
                lead?.phase = .unavailable
            }
            stream.buffer(id)
        }
        let age = -(stream.lastBuffer ?? opened).timeIntervalSinceNow
        if age > (stream.lastBuffer == nil ? 4 : 1) {
            unavailable(hadAudio: stream.lastBuffer != nil)
            lead.phase = .unavailable
        } else {
            lead.phase = stream.lastBuffer == nil ? .waiting : .buffering
        }
    }

    private func unavailable(hadAudio: Bool) {
        stop()
        failed = true
        // Retry an interrupted warm stream once. Do not retry denied permission in a loop.
        if hadAudio && !retried { retryAfter = Date().addingTimeInterval(1.5) }
    }

    private func renew(_ lead: KeyboardLookback, status: VoiceStatus, grant: UUID) {
        let id = window ?? UUID()
        host = status.session
        window = id
        do {
            try VoiceLink.write(VisibleKeyboard(session: status.session, grant: grant, window: id),
                                to: .visibleKeyboard)
            lead.phase = status.buffering == id ? .buffering : .waiting
        } catch {
            stop()
            lead.phase = .unavailable
        }
    }

    private func canCommit(_ document: UUID, released: Bool) -> Bool {
        guard released, self.document == document, let grant else { return false }
        return LookbackPermission.current == grant
    }

    func takeDirect(document: UUID, released: Bool) -> MicrophoneStream? {
        defer { self.prepared = nil; stop() }
        guard let prepared else { return nil }
        if window != nil {
            guard canCommit(document, released: released) else {
                prepared.stopForwarding()
                return nil
            }
            prepared.committedWindow = window
        }
        return prepared
    }

    func takeHost(session: UUID, document: UUID, released: Bool) -> UUID? {
        defer { stop() }
        guard host == session, canCommit(document, released: released) else { return nil }
        let committed = window
        // Leave the final short lease for the host to match with the start command.
        window = nil
        return committed
    }

    func discard() {
        stop()
        grant = nil
        document = nil
        failed = false
        retried = false
        retryAfter = nil
    }

    private func stop() {
        prepared?.stopForwarding()
        prepared = nil
        if let host, let window, let lease: VisibleKeyboard = VoiceLink.read(.visibleKeyboard),
           lease.session == host, lease.window == window {
            var closed = lease
            closed.heartbeat = .distantPast
            // A lost stop cannot authorize a later start. The next window has a fresh ID.
            do { try VoiceLink.write(closed, to: .visibleKeyboard) } catch { failed = true }
        }
        host = nil
        window = nil
    }
}
