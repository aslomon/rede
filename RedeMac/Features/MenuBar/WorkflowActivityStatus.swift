import SwiftUI

/// Recording remains in the floating pill; navigation only carries a quiet status line. After a run
/// failed, the same line keeps the last error readable — the capsule vanishes after a few seconds —
/// until the next run clears it.
struct WorkflowActivityStatus: View {
  let appState: AppState
  /// Optional reason a control stays locked while this line shows, appended to the same sentence so
  /// a disabled control never sits next to a second status line.
  var lockNote: String?
  /// Leading/trailing inset; the start page aligns this line with its header and mode rows.
  var inset: CGFloat = 16

  var body: some View {
    if let workflow = appState.activeWorkflow, workflow.phase.isActive {
      let activity = workflow.isRecording ? "aufnahme läuft" : "wird verarbeitet …"
      HStack(spacing: 6) {
        Image(systemName: workflow.isRecording ? "mic.fill" : "waveform")
          .foregroundStyle(RedeBrand.violet)
          .accessibilityHidden(true)
        Text(lockNote.map { "\(activity) — \($0)" } ?? activity)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
      }
      .font(.system(size: 10.5, weight: .medium))
      .padding(.horizontal, inset)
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
      .padding(.horizontal, inset)
      .padding(.vertical, 8)
      .help(message)
      .accessibilityElement(children: .combine)
    }
  }
}
