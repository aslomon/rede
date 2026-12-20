import Foundation
import Observation

/// An opt-in lives on this installation only. A new grant invalidates any previous window.
struct LookbackPermission: Codable {
    let grant: UUID?

    static var current: UUID? {
        let permission: LookbackPermission? = VoiceLink.read(.lookback)
        return permission?.grant
    }

    static func set(_ enabled: Bool) throws {
        let next = Self(grant: enabled ? UUID() : nil)
        do {
            try VoiceLink.write(next, to: .lookback)
        } catch {
            // A metadata failure may occur after the atomic write. Reflect the actual consent.
            if enabled && current == next.grant { try VoiceLink.write(Self(grant: nil), to: .lookback) }
            throw error
        }
    }
}

/// A short lease for the already-running host microphone. The keyboard must
/// renew it while visible. No audio, app name or field identifier is shared.
struct VisibleKeyboard: Codable {
    let session: UUID
    let grant: UUID
    let window: UUID
    var heartbeat = Date()

    static func current(for session: UUID) -> UUID? {
        guard let active: VisibleKeyboard = VoiceLink.read(.visibleKeyboard),
              active.session == session, abs(active.heartbeat.timeIntervalSinceNow) < 1.25,
              active.grant == LookbackPermission.current else { return nil }
        return active.window
    }
}

@MainActor @Observable
final class KeyboardLookback {
    enum Phase { case off, waiting, buffering, unavailable }
    var phase = Phase.off
    var visible = false {
        didSet { if oldValue && !visible { discard() } }
    }
    var pendingRelease = false
    var releasing = false
    var onDiscard: () -> Void = {}
    func discard() {
        if enabled { phase = .waiting }
        onDiscard()
    }
    var enabled: Bool { phase != .off }
    var description: String {
        switch phase {
        case .off: ""
        case .waiting: "vorlauf startet"
        case .buffering: "vorlauf aktiv · bis zu zwei sekunden"
        case .unavailable: "kein vorlauf · tastatur-mikrofon in rede starten"
        }
    }
}
