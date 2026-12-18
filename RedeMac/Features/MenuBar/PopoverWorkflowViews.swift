import SwiftUI

// MARK: - Shared recording body (deduplicates 4 identical copies)

/// Reusable recording affordance in the popover. Live audio sits on ink, exactly like the floating
/// pill: lime waveform (the only place lime appears), a round stop control and the listening line.
/// The keyboard hint stays underneath on the popover surface.
private struct RecordingBodyView: View {
  let audioLevel: Float
  let onStop: () -> Void

  var body: some View {
    VStack(spacing: 10) {
      VStack(spacing: 14) {
        WaveformView(audioLevel: audioLevel, isRecording: true, accentColor: RedeBrand.lime)
          .frame(height: 44)
          .padding(.horizontal, 8)
          .accessibilityHidden(true)

        Button(action: onStop) {
          RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(RedeBrand.ink)
            .frame(width: 14, height: 14)
        }
        .buttonStyle(InkStopButtonStyle())
        .keyboardShortcut(.return, modifiers: [])
        .accessibilityLabel("Aufnahme beenden")

        Text("aufnahme läuft")
          .font(.system(size: 11, weight: .medium))
          .foregroundStyle(RedeBrand.onInkSecondary)
      }
      .padding(.vertical, 18)
      .padding(.horizontal, 14)
      .frame(maxWidth: .infinity)
      .liquidGlassInkCard(cornerRadius: 14)

      Text("enter = beenden · esc = abbrechen")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
    }
    .padding(.top, 8)
    .padding(.bottom, 8)
  }
}

/// The 44 pt stop control on the ink recording card: a light disc that firms up on hover.
private struct InkStopButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    InkStopButtonBody(configuration: configuration)
  }
}

private struct InkStopButtonBody: View {
  let configuration: ButtonStyleConfiguration
  @State private var isHovered = false

  var body: some View {
    configuration.label
      .frame(width: 44, height: 44)
      .background(Circle().fill(Color.white.opacity(isHovered ? 1.0 : 0.88)))
      .contentShape(Circle())
      .scaleEffect(configuration.isPressed ? 0.95 : 1)
      .onHover { isHovered = $0 }
      .redeAnimation(.easeOut(duration: 0.12), value: isHovered)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }
}

// MARK: - Transcription Active View

struct TranscriptionActiveView: View {
  @Bindable var workflow: TranscriptionWorkflow
  var copyOnly: Bool = false

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingView(message: "wird transkribiert …")
        }

      case .done(let text):
        autoPasteView(text: text, copyOnly: copyOnly)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}

// MARK: - Text Improver Active View

struct TextImproverActiveView: View {
  @Bindable var workflow: TextImprovementWorkflow
  var copyOnly: Bool = false
  var fallbackNote: String?
  /// What Automatik did in this run; nil when it did not run.
  var routingNote: PurposeRoutingNote?

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingSpinner(phase: workflow.phase)
        }

      case .done(let text):
        autoPasteView(
          text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}

// MARK: - Rage Mode Active View

struct DampfAblassenActiveView: View {
  @Bindable var workflow: DampfAblassenWorkflow
  var copyOnly: Bool = false
  var fallbackNote: String?
  /// What Automatik did in this run; nil when it did not run.
  var routingNote: PurposeRoutingNote?

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingSpinner(phase: workflow.phase)
        }

      case .done(let text):
        autoPasteView(
          text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}

// MARK: - Emoji Text Active View

struct EmojiTextActiveView: View {
  @Bindable var workflow: EmojiTextWorkflow
  var copyOnly: Bool = false
  var fallbackNote: String?
  /// What Automatik did in this run; nil when it did not run.
  var routingNote: PurposeRoutingNote?

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingSpinner(phase: workflow.phase)
        }

      case .done(let text):
        autoPasteView(
          text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}
