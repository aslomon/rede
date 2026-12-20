import SwiftUI

/// The signal belongs to the direct key surface. Hiding it relinquishes
/// the idle microphone, even if the extension itself stays alive.
struct LookbackIndicator: ViewModifier {
    let typing: TypingSession
    private var lead: KeyboardLookback { typing.lookback }

    func body(content: Content) -> some View {
        content
            .onAppear { lead.visible = true }
            .onDisappear { lead.visible = false }
            .overlay(alignment: .top) {
                if lead.enabled && !typing.voiceActive {
                    Capsule()
                        .fill(lead.phase == .buffering ? Ink.violet : Color.secondary)
                        .frame(width: 8, height: 6)
                        .overlay {
                            if lead.phase != .buffering {
                                Capsule().fill(Color(uiColor: .systemBackground)).padding(1.5)
                            }
                        }
                        .offset(x: typing.options.topPull ? 25 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

struct LookbackSettings: View {
    @State private var enabled = LookbackPermission.current != nil
    @State private var confirming = false
    @State private var failed = false

    static let warning = "in „direkt“ bleibt das mikrofon bei sichtbaren tasten an. rede hält bis zu 2 sekunden ton "
        + "im arbeitsspeicher, auch fremde stimmen. erst beim loslassen am schloss beginnt das diktat. "
        + "im OpenAI-modus wird der vorlauf dann mitgesendet. zurückziehen verwirft ihn."

    var body: some View {
        control
            .alert("vorlauf einschalten?", isPresented: $confirming) {
                Button("abbrechen", role: .cancel) {}
                Button("einschalten") { apply(true) }
            } message: { Text(Self.warning) }
            .alert("vorlauf konnte nicht geändert werden", isPresented: $failed) {
                Button("ok", role: .cancel) {}
            } message: { Text("bitte ändere die einstellung in der rede-app.") }
    }

    private var control: some View {
        LookbackSwitch(enabled: enabled, confirm: { confirming = true }, apply: apply)
            .onAppear { enabled = LookbackPermission.current != nil }
    }

    private func apply(_ value: Bool) {
        do {
            try LookbackPermission.set(value)
            enabled = value
        } catch {
            enabled = LookbackPermission.current != nil
            failed = true
        }
    }
}

struct LookbackSwitch: View {
    let enabled: Bool
    let confirm: () -> Void
    let apply: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { enabled }, set: { value in
            if value { confirm() } else { apply(false) }
        })) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: "waveform").foregroundStyle(Ink.violet).accessibilityHidden(true)
                    Text("2 sekunden vorlauf")
                }
                Text("in „direkt“ bleibt das mikrofon bei sichtbaren tasten an. der orange punkt bleibt sichtbar.")
                    .font(.footnote).foregroundStyle(.secondary)
                if enabled {
                    Text("violetter punkt · vorlauf aktiv. bei leerem ring das tastatur-mikrofon in rede starten.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}
