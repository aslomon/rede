import AppIntents
import SwiftUI

@main
struct RedePhoneApp: App {
    @State private var studio = Studio()
    @Environment(\.scenePhase) private var scene

    var body: some Scene {
        WindowGroup {
            Desk(studio: studio)
                .fontDesign(.rounded)
                .tint(Ink.violet)
                .onAppear { handleShortcut() }
                .onChange(of: ShortcutRouter.shared.command) { handleShortcut() }
                .onChange(of: scene == .active && studio.dictation.keepsScreenAwake, initial: true) {
                    UIApplication.shared.isIdleTimerDisabled = scene == .active && studio.dictation.keepsScreenAwake
                }
                .onChange(of: scene) {
                    if scene == .active {
                        studio.microphoneApproved = VoicePermissionSetup.granted
                        studio.library.refreshKeyboard()
                        studio.library.expireEntries()
                        handleShortcut()
                    } else if scene == .background, studio.dictation.dedicated {
                        studio.dictation.interrupt()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(
                    for: UIApplication.protectedDataWillBecomeUnavailableNotification
                )) { _ in studio.dictation.interrupt() }
        }
    }

    private func handleShortcut() {
        guard scene == .active, let action = ShortcutRouter.shared.command else { return }
        ShortcutRouter.shared.command = nil
        guard !studio.working else { return }
        switch action {
        case .toggle: studio.toggle()
        case .ready: studio.arm()
        }
    }
}

@MainActor @Observable
private final class ShortcutRouter {
    enum Action { case toggle, ready }
    static let shared = ShortcutRouter()
    var command: Action?
}

struct RedeDictationIntent: AppIntent {
    static let title: LocalizedStringResource = "Diktat starten oder stoppen"
    static var supportedModes: IntentModes { .foreground }
    @MainActor func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.command = .toggle
        return .result()
    }
}

struct ReadyIntent: AppIntent {
    static let title: LocalizedStringResource = "Tastatur-Mikrofon starten"
    static var supportedModes: IntentModes { .foreground }
    @MainActor func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.command = .ready
        return .result()
    }
}

struct RedeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RedeDictationIntent(), phrases: ["Diktieren mit \(.applicationName)"],
                    shortTitle: "Diktat", systemImageName: "mic.fill")
        AppShortcut(intent: ReadyIntent(), phrases: ["Tastatur bereit mit \(.applicationName)"],
                    shortTitle: "Tastatur-Mikrofon", systemImageName: "keyboard")
    }
}
