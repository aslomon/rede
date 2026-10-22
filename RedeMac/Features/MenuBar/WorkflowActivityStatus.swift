import SwiftUI

/// Recording remains in the floating pill; navigation only carries a quiet status line. After a run
/// failed, the same line keeps the last error readable — the capsule vanishes after a few seconds —
/// until the next run clears it.
struct WorkflowActivityStatus: View {
  let appState: AppState

  var body: some View {
    if let workflow = appState.activeWorkflow, workflow.phase.isActive {
      HStack(spacing: 6) {
        Image(systemName: workflow.isRecording ? "mic.fill" : "waveform")
          .foregroundStyle(RedeBrand.violet)
          .accessibilityHidden(true)
        Text(workflow.isRecording ? "aufnahme läuft" : "wird verarbeitet …")
          .foregroundStyle(.secondary)
        Spacer(minLength: 0)
      }
      .font(.system(size: 10.5, weight: .medium))
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .accessibilityElement(children: .combine)
    } else if let message = appState.lastRunErrorMessage, !message.isEmpty {
      HStack(spacing: 6) {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(.orange)
          .accessibilityHidden(true)
        Text("zuletzt fehlgeschlagen: \(message)")
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.tail)
        Spacer(minLength: 0)
      }
      .font(.system(size: 10.5, weight: .medium))
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .help(message)
      .accessibilityElement(children: .combine)
    }
  }
}
