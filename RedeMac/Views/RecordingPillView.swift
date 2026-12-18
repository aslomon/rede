import SwiftUI

/// A compact floating capsule shown at the top-center of the screen while a workflow records.
///
/// The live states sit on INK — the one rede surface where lime appears, and only as the live-audio
/// signal:
/// - recording: lime dot + lime waveform (the microphone is open)
/// - processing: a white dot breathes and the waveform becomes a calm white travelling wave
///   (no live audio any more, so no lime)
/// - hover: confirm (✓, light disc) and cancel (✕, translucent disc) affordances
/// - cancelled: a lone red ✕; failed: warning glyph + the message
/// Result states (copy-only, variant choice) are reading surfaces and use regular glass instead.
///
/// Surfaces come from LiquidGlass.swift (`liquidGlassInkCapsule`, `liquidGlassInkCard`,
/// `CardGlassModifier`), which owns every macOS 26 availability gate.
///
/// Hosted in a borderless non-activating NSPanel by `RecordingPillController`.
struct RecordingPillView: View {
  /// Live mic level (0...1), pushed from the controller each tick.
  var audioLevel: Float
  /// Per-mode accent color. Defaults to transcription blue.
  var accentColor: Color
  /// Recording (live waveform) / processing (working animation) / cancelled (brief red flash) /
  /// failed (red + the error message).
  var phase: PillPhase
  /// The run's error text, shown in the `.failed` state.
  var errorMessage: String?
  /// Short transient notice when a start trigger is rejected because rede is already busy.
  var busyNotice: String?
  /// The dictated text, shown in the `.copyOnly` fallback card.
  var copyOnlyText: String?
  var pendingVariants: PendingRewriteVariants?
  /// Live transcript row, present only while live transcription is on for this run.
  var live: LiveTranscriptModel?
  /// Invoked when the user confirms (stop/checkmark).
  var onStop: () -> Void
  /// Invoked when the user cancels (X).
  var onCancel: () -> Void
  /// Invoked from the `.copyOnly` card's Copy button with the dictated text.
  var onCopy: (String) -> Void = { _ in }
  var onChooseVariant: (RewriteVariant.ID) -> Void = { _ in }
  var onCopyVariant: (RewriteVariant.ID) -> Void = { _ in }
  /// Invoked from the `.copyOnly` card's dismiss (✕).
  var onDismiss: () -> Void = {}

  @State private var isHovering = false

  private let pillHeight: CGFloat = 34

  var body: some View {
    Group {
      if phase == .failed {
        failedContent
      } else if phase == .copyOnly {
        copyOnlyContent
      } else if phase == .variantChoice {
        variantChoiceContent
      } else if let live = liveToShow {
        liveContent(live)
      } else {
        pillContent
      }
    }
    .onHover { hovering in
      withRedeAnimation(.easeInOut(duration: 0.18)) {
        isHovering = hovering
      }
    }
    .redeAnimation(.easeInOut(duration: 0.18), value: isHovering)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(pillAccessibilityLabel)
  }

  /// Error pill on ink: a warning glyph + the actual message (up to 2 lines), so a failed run — most
  /// importantly an eyes-off background-hotkey run — explains itself instead of flashing silently.
  private var failedContent: some View {
    HStack(spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.red)
        .accessibilityHidden(true)
      Text(errorMessage ?? "fehler")
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(RedeBrand.onInkPrimary)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 240, alignment: .leading)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 8)
    .fontDesign(.rounded)
    .liquidGlassInkCapsule()
  }

  /// The live card replaces the capsule only while recording and no transient notice is showing.
  private var liveToShow: LiveTranscriptModel? {
    guard phase == .recording, busyNotice == nil, let live, live.isVisible else { return nil }
    return live
  }

  private func liveContent(_ live: LiveTranscriptModel) -> some View {
    RecordingPillLiveCard(
      live: live, audioLevel: audioLevel, accentColor: accentColor, isHovering: isHovering,
      onStop: onStop, onCancel: onCancel
    )
    .liquidGlassInkCard()
  }

  private var copyOnlyContent: some View {
    DictationFallbackCard(
      text: copyOnlyText ?? "",
      onCopy: onCopy,
      onDismiss: onDismiss
    )
    .modifier(CardGlassModifier())
  }

  // MARK: - Layout

  /// Spoken summary of the pill's current state for VoiceOver.
  private var pillAccessibilityLabel: String {
    if let busyNotice { return busyNotice }
    switch phase {
    case .failed: return "fehler: \(errorMessage ?? "")"
    case .copyOnly: return "nicht eingefügt — \(CopyOnlyCopy.phrase): \(copyOnlyText ?? "")"
    case .variantChoice: return "zwei versionen bereit. wähl eine zum einfügen."
    case .processing: return "wird transkribiert"
    default: return "läuft — ich hör zu"
    }
  }

  private var pillContent: some View {
    capsuleContent
      .liquidGlassInkCapsule()
      .redeAnimation(.easeInOut(duration: 0.2), value: phase)
      .redeAnimation(.easeInOut(duration: 0.16), value: busyNotice)
  }

  /// Dot + trailing slot inside the capsule padding — everything that sizes the capsule, without
  /// the glass surface (which adds no layout). Internal so tests can render the layout offscreen.
  var capsuleContent: some View {
    HStack(spacing: 9) {
      // The cancel flash is a lone ✕: with a dot beside it the capsule is symmetric but the symbol
      // itself reads right of centre.
      if phase != .cancelled {
        recordingDot
      }

      if phase == .cancelled {
        Image(systemName: "xmark")
          .font(.system(size: 11, weight: .bold))
          .foregroundStyle(.red)
          .redeTransition(.opacity)
      } else if let busyNotice {
        HStack(spacing: 6) {
          Image(systemName: "hand.raised.fill")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(RedeBrand.onInkSecondary)
          Text(busyNotice)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(RedeBrand.onInkPrimary)
            .lineLimit(1)
        }
        .redeTransition(
          .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.92)),
            removal: .opacity.combined(with: .scale(scale: 0.92))
          )
        )
      } else if isHovering {
        affordances
          .redeTransition(
            .asymmetric(
              insertion: .opacity.combined(with: .scale(scale: 0.88)),
              removal: .opacity.combined(with: .scale(scale: 0.88))
            )
          )
      } else {
        PillWaveformView(
          audioLevel: phase == .processing ? 0 : audioLevel,
          accentColor: phase == .processing ? RedeBrand.onInkSecondary : RedeBrand.lime,
          isProcessing: phase == .processing
        )
        .accessibilityHidden(true)
        .redeTransition(
          .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.92)),
            removal: .opacity.combined(with: .scale(scale: 0.92))
          )
        )
      }
    }
    // Symmetric 12 pt: the lone cancel ✕ sits exactly on the panel's centre line (DESIGN.md pill
    // window contract).
    .padding(.horizontal, 12)
    .frame(height: pillHeight)
  }

  // MARK: - Subviews

  /// Live dot: lime while the microphone is open, a breathing white dot while processing. Absent in
  /// the cancel flash.
  private var recordingDot: some View {
    Circle()
      .fill(phase == .processing ? RedeBrand.onInkSecondary : RedeBrand.lime)
      .frame(width: 7, height: 7)
      .opacity(phase == .processing ? 0.6 : 1.0)
      .redeAnimation(
        phase == .processing
          ? .easeInOut(duration: 0.7).repeatForever(autoreverses: true)
          : .default,
        value: phase
      )
      .accessibilityHidden(true)
  }

  private var affordances: some View {
    HStack(spacing: 6) {
      Button(action: onStop) {
        Image(systemName: "checkmark")
      }
      .buttonStyle(PillAffordanceButtonStyle(emphasis: .confirm))
      .help("enter = beenden")
      .accessibilityLabel("Aufnahme beenden")

      Button(action: onCancel) {
        Image(systemName: "xmark")
      }
      .buttonStyle(PillAffordanceButtonStyle(emphasis: .cancel))
      .help("abbrechen")
      .accessibilityLabel("Aufnahme abbrechen")
    }
  }
}

// MARK: - Pill affordance button (on ink)

/// The 24 pt round controls on the ink pill and the live card. Confirm is a light disc with an ink
/// glyph (the obvious "done"), cancel a translucent disc; both brighten on hover.
struct PillAffordanceButtonStyle: ButtonStyle {
  enum Emphasis {
    case confirm
    case cancel
  }

  let emphasis: Emphasis

  func makeBody(configuration: Configuration) -> some View {
    PillAffordanceBody(emphasis: emphasis, configuration: configuration)
  }
}

private struct PillAffordanceBody: View {
  let emphasis: PillAffordanceButtonStyle.Emphasis
  let configuration: ButtonStyleConfiguration

  @State private var isHovered = false

  var body: some View {
    configuration.label
      .font(.system(size: 10, weight: .bold))
      .foregroundStyle(emphasis == .confirm ? RedeBrand.ink : RedeBrand.onInkPrimary)
      .frame(width: 24, height: 24)
      .background(Circle().fill(fill))
      .contentShape(Circle())
      .scaleEffect(configuration.isPressed ? 0.92 : 1)
      .onHover { isHovered = $0 }
      .redeAnimation(.easeOut(duration: 0.12), value: isHovered)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }

  private var fill: Color {
    switch emphasis {
    case .confirm: return Color.white.opacity(isHovered ? 1.0 : 0.86)
    case .cancel: return Color.white.opacity(isHovered ? 0.22 : 0.12)
    }
  }
}

// MARK: - Dismiss Button

/// Small circular dismiss (✕) used in the copyOnly card header and the variant card.
/// Shows a subtle tinted disc on hover so the hit target is visible without being heavy.
struct CopyOnlyDismissButton: View {
  let action: () -> Void
  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: "xmark")
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(isHovering ? Color.primary.opacity(0.75) : Color.primary.opacity(0.40))
        .frame(width: 24, height: 24)
        .background(
          Circle()
            .fill(Color.primary.opacity(isHovering ? 0.10 : 0.04))
        )
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      withRedeAnimation(.easeInOut(duration: 0.12)) {
        isHovering = hovering
      }
    }
    .accessibilityLabel("schließen")
    .help("schließen")
  }
}
