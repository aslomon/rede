import AppKit
import SwiftUI

// MARK: - FT-3 reuse actions (copy + re-run a rewrite on the stored transcript)

/// The "wiederverwenden" action strip under an expanded entry: copy the final or raw text,
/// or RE-RUN the rewrite on the stored raw transcript in a CHOSEN rewrite mode (no new recording).
/// Only mounted in the standalone archive window (`ArchiveEntryRow(showActions: true)`).
struct ArchiveEntryRowActions: View {
  let entry: ArchiveEntry
  let appState: AppState

  @State private var copiedLabel: String?
  @State private var isRerunning = false
  @State private var rerunResult: String?
  @State private var rerunError: String?
  @State private var rerunModeName: String?
  /// Quiet note when the re-run fell back to a different model than requested (B6). `nil` = hidden.
  @State private var rerunFallbackNote: String?

  /// Brief "Kopiert ✓" feedback auto-resets after this many seconds.
  private static let feedbackResetSeconds: UInt64 = 2

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      actionBar
      Text(rerunFlowLine)
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      if let copiedLabel {
        feedbackLine(text: "\(copiedLabel) kopiert ✓", color: .green)
      }
      rerunBlock
    }
  }

  /// „neu umschreiben“ sends the stored text to the ACTIVE provider and appends a record while the
  /// verlauf is on — said at the control, not left to be discovered.
  private var rerunFlowLine: String {
    let provider =
      ProcessingPath(settings: appState.appSettings) == .online
      ? "OpenAI" : "dein lokales sprachmodell"
    return "„neu umschreiben“ schickt den gespeicherten text an \(provider) und legt einen neuen "
      + "eintrag an, solange der verlauf an ist."
  }

  // MARK: - Action bar

  private var actionBar: some View {
    HStack(spacing: 6) {
      copyButton(title: "kopieren", text: entry.finalText, feedback: "endtext")
      copyButton(title: "transkript kopieren", text: entry.rawTranscript, feedback: "transkript")
      Spacer()
      rerunMenu
    }
  }

  private func copyButton(title: String, text: String, feedback: String) -> some View {
    Button {
      copy(text, feedback: feedback)
    } label: {
      Label(title, systemImage: "doc.on.doc")
    }
    .buttonStyle(PopoverActionButtonStyle(.secondary))
    .disabled(text.isEmpty)
    .accessibilityLabel("\(title) in die Zwischenablage")
  }

  // A real styled control renders the chrome (DESIGN.md: no hand-rolled fills/borders on
  // interactive elements). `.menuStyle(.button)` lets the sanctioned `PopoverActionButtonStyle`
  // draw the fill, border and 11pt-semibold type — identical to the copy buttons beside it. The
  // label carries no `.font(...)` so the button style owns the typography.
  private var rerunMenu: some View {
    Menu {
      ForEach(rewriteModes) { mode in
        Button {
          rerun(as: mode)
        } label: {
          Label(appState.displayName(for: mode), systemImage: mode.slot.icon)
        }
      }
    } label: {
      HStack(spacing: 4) {
        if isRerunning {
          ProgressView().controlSize(.small).scaleEffect(0.6)
        } else {
          Image(systemName: "arrow.triangle.2.circlepath")
            .accessibilityHidden(true)
        }
        Text("neu umschreiben …")
      }
    }
    .menuStyle(.button)
    .buttonStyle(PopoverActionButtonStyle(.secondary))
    .fixedSize()
    .disabled(isRerunning || entry.rawTranscript.isEmpty)
    .accessibilityLabel("rohtranskript in einem modus neu umschreiben")
  }

  private var rewriteModes: [ModeConfig] {
    appState.orderedModeConfigs.filter { $0.slot.isRewriteCapable }
  }

  // MARK: - Re-run result / error

  @ViewBuilder
  private var rerunBlock: some View {
    if let rerunError {
      feedbackLine(
        text: rerunError, color: .orange, icon: "exclamationmark.triangle.fill")
    } else if let rerunResult {
      VStack(alignment: .leading, spacing: 4) {
        Text("neu (\(rerunModeName ?? "")) ✓".uppercased())
          .font(.system(size: 10, weight: .medium))
          .foregroundStyle(.green)
        if let rerunFallbackNote {
          Text(rerunFallbackNote)
            .font(.system(size: 10.5))
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        }
        Text(rerunResult)
          .font(.system(size: 11))
          .foregroundStyle(.primary)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
        Button {
          copy(rerunResult, feedback: "ergebnis")
        } label: {
          Label("ergebnis kopieren", systemImage: "doc.on.doc")
        }
        .buttonStyle(PopoverActionButtonStyle(.secondary))
        .accessibilityLabel("Neues Ergebnis in die Zwischenablage")
      }
      .padding(8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .tintBanner(.green, cornerRadius: 6)
    }
  }

  private func feedbackLine(text: String, color: Color, icon: String? = nil) -> some View {
    HStack(spacing: 4) {
      if let icon {
        Image(systemName: icon)
          .font(.system(size: 10, weight: .semibold))
          .accessibilityHidden(true)
      }
      Text(text)
        .font(.system(size: 10))
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(color)
  }

  // MARK: - Actions

  private func copy(_ text: String, feedback: String) {
    guard !text.isEmpty else { return }
    ArchiveClipboard.copyConcealed(text)
    copiedLabel = feedback
    Task {
      try? await Task.sleep(for: .seconds(Self.feedbackResetSeconds))
      if copiedLabel == feedback { copiedLabel = nil }
    }
  }

  private func rerun(as mode: ModeConfig) {
    guard !isRerunning else { return }
    isRerunning = true
    rerunResult = nil
    rerunError = nil
    rerunFallbackNote = nil
    let name = appState.displayName(for: mode)
    Task {
      let outcome = await appState.rerunRewrite(rawTranscript: entry.rawTranscript, as: mode.id)
      isRerunning = false
      switch outcome {
      case .success(let text):
        rerunModeName = name
        rerunResult = text
        // rerunRewrite set this on AppState during the run; surface it next to this result.
        rerunFallbackNote = appState.lastRewriteFallbackNote
      case .failure(let error):
        rerunError = error.localizedDescription
      }
    }
  }
}
