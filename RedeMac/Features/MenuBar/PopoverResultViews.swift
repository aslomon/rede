import SwiftUI

// MARK: - Shared result / error views (free functions — no self capture needed)

func processingView(message: String) -> some View {
  VStack(spacing: 12) {
    Spacer().frame(height: 24)
    ProgressView()
      .scaleEffect(0.7)
      .controlSize(.small)
    Text(message)
      .font(.system(size: 11.5))
      .foregroundStyle(.secondary)
    Spacer().frame(height: 24)
  }
}

/// Indeterminate spinner shown while a rewrite workflow is processing.
@ViewBuilder
func processingSpinner(phase: WorkflowPhase) -> some View {
  VStack(spacing: 12) {
    Spacer().frame(height: 24)
    ProgressView()
      .scaleEffect(0.7)
      .controlSize(.small)
    if case .running(let msg) = phase {
      Text(msg)
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
    }
    Spacer().frame(height: 24)
  }
}

func autoPasteView(
  text: String, copyOnly: Bool = false, fallbackNote: String? = nil,
  routingNote: PurposeRoutingNote? = nil
) -> some View {
  _AutoPasteView(
    text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)
}

func variantChoicePopoverHint() -> some View {
  VStack(spacing: 12) {
    Spacer().frame(height: 20)
    Image(systemName: "square.split.2x1")
      .font(.system(size: 24, weight: .semibold))
      .foregroundStyle(.secondary)
      .accessibilityHidden(true)
    Text("version in der pille wählen")
      .font(.system(size: 13, weight: .semibold))
    Text("kommt erst nach deiner auswahl rein.")
      .font(.system(size: 11))
      .foregroundStyle(.secondary)
    Spacer().frame(height: 12)
  }
}

private struct _AutoPasteView: View {
  let text: String
  /// When the auto-paste couldn't run (no target / focus race lost), the text is only on the
  /// clipboard — show the manual-paste hint in orange instead of the green "Eingefügt".
  var copyOnly: Bool = false
  /// Quiet one-line note when this run fell back to a different rewrite model (B6). `nil` = hidden.
  var fallbackNote: String?
  /// Quiet one-line note of what Automatik did (E-Mail/Prompt modes only). `nil` = hidden.
  var routingNote: PurposeRoutingNote?
  @Environment(\.colorScheme) private var colorScheme

  private var accent: Color { copyOnly ? .orange : .green }
  private var iconName: String {
    copyOnly ? "doc.on.clipboard.fill" : "checkmark.circle.fill"
  }
  private var title: String { copyOnly ? CopyOnlyCopy.phrase : "eingefügt" }

  var body: some View {
    // Spec change #14: .padding(.top, 16) on VStack replaces Spacer().frame(height: 20)
    VStack(spacing: 12) {
      ZStack {
        Circle()
          .fill(MenuBarTokens.tintFill(accent, colorScheme: colorScheme))
          .frame(width: 44, height: 44)
        Image(systemName: iconName)
          .font(.system(size: 24))
          .foregroundStyle(accent)
          .accessibilityHidden(true)
      }

      Text(title)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.primary)

      if copyOnly {
        Text(CopyOnlyCopy.pasteHint)
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
      }

      if let fallbackNote {
        Text(fallbackNote)
          .font(.system(size: 10.5))
          .foregroundStyle(.orange)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 8)
      }

      if let routingNote {
        PurposeRoutingNoteView(note: routingNote)
      }

      // Spec change #14: .lineLimit(1), .leading alignment
      Text(text)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .tokenCard(cornerRadius: 10)

      Spacer().frame(height: 12)
    }
    .padding(.top, 16)
  }
}

func errorView(message: String, onRetry: @escaping () -> Void) -> some View {
  _ErrorView(message: message, onRetry: onRetry)
}

private struct _ErrorView: View {
  let message: String
  let onRetry: () -> Void
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(spacing: 10) {
      Spacer().frame(height: 16)

      ZStack {
        Circle()
          .fill(MenuBarTokens.tintFill(.orange, colorScheme: colorScheme))
          .frame(width: 40, height: 40)
        Image(systemName: "exclamationmark.triangle.fill")
          .font(.system(size: 18))
          .foregroundStyle(.orange)
          .accessibilityHidden(true)
      }

      Text(message)
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 8)

      // One styled button — the earlier manual card label stacked its own fill on top of the
      // primary style's accent fill (double background).
      Button(action: onRetry) {
        Text("nochmal")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(PopoverActionButtonStyle(.primary))
      .keyboardShortcut(.defaultAction)

      Spacer().frame(height: 4)
    }
  }
}
