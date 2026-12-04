import SwiftUI

enum WorkflowActivity: Equatable {
  case recording
  case processing
  case awaitingVariant

  init?(phase: WorkflowPhase, isRecording: Bool) {
    switch phase {
    case .running: self = isRecording ? .recording : .processing
    case .variantChoice: self = .awaitingVariant
    case .idle, .done, .error: return nil
    }
  }

  var showsCancel: Bool { self == .processing }

  var message: String {
    switch self {
    case .recording: "aufnahme läuft"
    case .processing: "wird verarbeitet …"
    case .awaitingVariant: "version in der pille wählen"
    }
  }

  var icon: String {
    switch self {
    case .recording: "mic.fill"
    case .processing: "waveform"
    case .awaitingVariant: "square.split.2x1"
    }
  }
}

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
    if let workflow = appState.activeWorkflow,
      let activity = WorkflowActivity(phase: workflow.phase, isRecording: workflow.isRecording)
    {
      HStack(spacing: 6) {
        Image(systemName: activity.icon)
          .foregroundStyle(RedeBrand.violet)
          .accessibilityHidden(true)
        Text(lockNote.map { "\(activity.message) — \($0)" } ?? activity.message)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        if activity.showsCancel {
          WorkflowAbortButton(appState: appState)
            .layoutPriority(1)
        }
      }
      .font(.system(size: 10.5, weight: .medium))
      .padding(.horizontal, inset)
      .padding(.vertical, 8)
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

struct WorkflowAbortButton: View {
  let appState: AppState

  var body: some View {
    Button("abbrechen") {
      guard let workflow = appState.activeWorkflow,
        WorkflowActivity(phase: workflow.phase, isRecording: workflow.isRecording) == .processing
      else { return }
      appState.resetCurrentWorkflow()
    }
    .buttonStyle(PopoverActionButtonStyle(.quiet))
    .accessibilityLabel("verarbeitung abbrechen")
  }
}
