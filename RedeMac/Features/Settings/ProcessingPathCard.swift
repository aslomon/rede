import SwiftUI

/// The `verarbeitung` card: THE one provider choice (`AppSettings.secureLocalModeEnabled`), shared
/// by the popover `modelle` tab and the models hub so both bind the same field with the same lock.
///
/// The selector edits `secureLocalModeEnabled` and nothing else: it never starts a download
/// (loading a model is an explicit tap on its row) and never touches a stored choice. It is locked
/// while a dictation runs, because the switch also closes / opens the OpenAI gate for the very next
/// request of that run.
struct ProcessingPathCard: View {
  @Bindable var appState: AppState

  private var path: ProcessingPath { ProcessingPath(settings: appState.appSettings) }

  /// Same predicate that rejects a second workflow start (`blocksNewWorkflowStart`).
  private var selectorIsLocked: Bool {
    ProcessingPath.selectorIsLocked(during: appState.currentPhase)
  }

  var body: some View {
    SettingsSection("verarbeitung", icon: "cpu") {
      Picker("", selection: $appState.appSettings.secureLocalModeEnabled) {
        Text("online · OpenAI").tag(false)
        Text("lokal · sicher").tag(true)
      }
      .pickerStyle(.segmented)
      .controlSize(.small)
      .labelsHidden()
      .accessibilityLabel("verarbeitung")
      .disabled(selectorIsLocked)

      // Data-flow note stays permanently visible (DESIGN.md: sensible Hinweise als Caption).
      note(path.caption(in: appState.appSettings))
      if selectorIsLocked { note(ProcessingPath.selectorLockedHint) }
      // Only when the other path holds stored choices: they are kept, they just do not apply here.
      if let stored = path.storedChoicesNote(in: appState.appSettings) { note(stored) }
    }
  }

  private func note(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }
}
