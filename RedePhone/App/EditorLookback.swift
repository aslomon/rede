import SwiftUI

/// The host can already own a manually activated session. Reuse it rather
/// than opening a second microphone when the editor comes to the foreground.
extension Dictation {
    func openEditorWindow(_ grant: UUID, options: KeyboardOptions) throws {
        guard phase == .idle, editorWindow == nil else { return }
        let window = UUID()
        if armed {
            guard status.phase == .ready, voice.isReady else { return }
            voice.buffer(window)
        } else {
            try voice.openEditorWindow(window, options: options)
        }
        editorGrant = grant
        editorWindow = window
    }

    func discardEditorWindow(visible: Bool) {
        guard visible, editorWindow != nil, let editorGrant, editorGrant == LookbackPermission.current,
              phase == .idle, voice.isReady else { return endEditorWindow() }
        // A reversed swipe discards its audio without renegotiating the Bluetooth route.
        editorWindow = UUID()
        voice.buffer(editorWindow)
    }

    func endEditorWindow() {
        guard editorWindow != nil else { return }
        editorWindow = nil
        editorGrant = nil
        voice.buffer(nil)
        if !armed && phase == .idle { voice.close() }
    }

    func commitEditorWindow(_ settings: WritingPreferences, cloudID: UUID?) {
        guard phase == .idle, let window = editorWindow else { return }
        let approved = editorGrant == LookbackPermission.current
        editorWindow = nil
        editorGrant = nil
        takeEditorSession(settings)
        do {
            try begin(cloudID, field: .standard, window: approved ? window : nil)
            startMonitoring()
        } catch {
            stop()
            problem = error.localizedDescription
        }
    }
}

struct EditorLookback: ViewModifier {
    let studio: Studio
    let covered: Bool
    @Environment(\.scenePhase) private var scene

    private var voice: Dictation { studio.dictation }
    private var lead: KeyboardLookback { studio.pad.typing.lookback }

    private var visible: Bool {
        scene == .active && !covered && studio.pad.boardVisible && lead.visible &&
        studio.pad.typing.options.entry == .edge && !studio.working && !studio.approving &&
        voice.phase == .idle && (!voice.armed || voice.status.phase == .ready)
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: visible, initial: true) { update() }
            .onChange(of: voice.armed) { update() }
            .onChange(of: voice.editorWindow) {
                if visible && voice.editorWindow == nil && lead.enabled { lead.phase = .waiting }
            }
            .onChange(of: studio.microphoneApproved) { update() }
            .onDisappear { voice.endEditorWindow() }
            .task(id: visible) {
                guard visible else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(450))
                    guard !Task.isCancelled, visible else { return }
                    if lead.phase != .unavailable { update() }
                }
            }
    }

    private func update() {
        guard visible, let grant = LookbackPermission.current else {
            voice.endEditorWindow()
            lead.phase = .off
            return
        }
        guard studio.microphoneApproved, VoicePermissionSetup.granted else {
            voice.endEditorWindow()
            lead.phase = .unavailable
            return
        }
        if voice.editorGrant != grant { voice.endEditorWindow() }
        do {
            try voice.openEditorWindow(grant, options: studio.pad.typing.options)
            lead.phase = voice.editorWindow == nil ? .waiting : .buffering
        } catch {
            lead.phase = .unavailable
        }
    }
}
