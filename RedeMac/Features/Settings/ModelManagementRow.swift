import SwiftUI

/// The one row for every local model type — Whisper, GGUF language models and the embedding model —
/// so loading, using, re-checking and removing look and behave the same everywhere (DESIGN.md D2).
///
/// The leading marker follows one rule: the green check means ACTIVE and nothing else. An installed
/// but unused model is a hollow circle plus text (`geladen · 7,2 GB`); an available one carries the
/// blue download glyph. Evidence is neutral (outlined, never green) and the row shows facts instead
/// of a marketing blurb. Every action leaves through a closure; the row holds no model logic.
struct ModelManagementRow: View {
  enum Marker { case active, installed, available }

  struct Progress {
    /// nil renders an indeterminate bar (verifying a checksum).
    let fraction: Double?
    let text: String
  }

  struct Deletion {
    let displayName: String
    let freedSizeText: String?
    var message: String? = nil
    let perform: () -> Void
  }

  let title: String
  let marker: Marker
  /// State as text: `geladen · 7,2 GB` / `nicht geladen · 7,2 GB`.
  let stateText: String
  var facts: String? = nil
  var dateLine: String? = nil
  var fitLine: String? = nil
  var fit: SystemCapabilities.Fit? = nil
  var verification: LocalModelCatalogPresentation.VerificationPill? = nil
  var rewriteCasesLine: String? = nil
  var tokenBudgetLine: String? = nil
  var progress: Progress? = nil
  var loadDisabledReason: String? = nil
  var errorText: String? = nil

  var use: (() -> Void)? = nil
  var stopUsing: (() -> Void)? = nil
  var load: (() -> Void)? = nil
  var cancel: (() -> Void)? = nil
  var recheck: (() -> Void)? = nil
  var recheckLabel = "neu prüfen"
  var deletion: Deletion? = nil
  /// Disables every action (e.g. while another download runs) without hiding any of them.
  var actionsDisabled = false

  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      markerView
        .frame(width: 16, alignment: .center)
        .padding(.top, 1)

      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.system(size: 12, weight: .semibold))
          .fixedSize(horizontal: false, vertical: true)
        detailLine(stateText)
        if let facts, !facts.isEmpty { detailLine(facts) }
        if let dateLine { detailLine(dateLine) }
        if let fitLine {
          Text(fitLine)
            .font(.system(size: 10.5))
            .foregroundStyle(fit == .tooLarge ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            .fixedSize(horizontal: false, vertical: true)
        }
        if let tokenBudgetLine { detailLine(tokenBudgetLine) }
        if let verification { NeutralEvidencePill(pill: verification) }
        if let rewriteCasesLine { detailLine(rewriteCasesLine) }
        if let progress { progressView(progress) }
        if load != nil, progress == nil, let loadDisabledReason {
          Text(loadDisabledReason)
            .font(.system(size: 10.5))
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let errorText {
          Text(errorText)
            .font(.system(size: 10.5))
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      Spacer(minLength: 8)

      actions
        .disabled(actionsDisabled)
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tokenCard(cornerRadius: 8)
    .accessibilityElement(children: .contain)
  }

  // MARK: - Pieces

  @ViewBuilder
  private var markerView: some View {
    switch marker {
    case .active:
      Image(systemName: "checkmark.circle.fill")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.green)
        .accessibilityLabel("aktiv")
    case .installed:
      Image(systemName: "circle")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
    case .available:
      Image(systemName: "arrow.down.circle")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.blue)
        .accessibilityHidden(true)
    }
  }

  private func detailLine(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder
  private func progressView(_ progress: Progress) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      if let fraction = progress.fraction {
        ProgressView(value: fraction).controlSize(.small)
      } else {
        ProgressView().controlSize(.small)
      }
      detailLine(progress.text)
    }
  }

  private var actions: some View {
    HStack(spacing: 6) {
      if let use {
        Button("nutzen", action: use)
          .buttonStyle(PopoverActionButtonStyle(.secondary))
          .accessibilityLabel("\(title) nutzen")
      }
      if let stopUsing {
        Button("nicht nutzen", action: stopUsing)
          .buttonStyle(PopoverActionButtonStyle(.quiet))
          .accessibilityLabel("\(title) nicht nutzen")
      }
      if let load {
        Button(action: load) {
          Label("laden", systemImage: "arrow.down.circle.fill")
        }
        .buttonStyle(PopoverActionButtonStyle(.primary))
        .disabled(loadDisabledReason != nil)
        .accessibilityLabel("\(title) laden")
      }
      if let cancel {
        Button(action: cancel) {
          Label("stopp", systemImage: "xmark.circle")
        }
        .buttonStyle(PopoverActionButtonStyle(.secondary))
        .accessibilityLabel("\(title) stoppen")
      }
      if let recheck {
        Button(action: recheck) {
          Image(systemName: "arrow.clockwise")
        }
        .buttonStyle(PopoverIconButtonStyle(.quiet))
        .help(recheckLabel)
        .accessibilityLabel("\(title) \(recheckLabel)")
      }
      if let deletion {
        DeleteModelButton(
          displayName: deletion.displayName, freedSizeText: deletion.freedSizeText,
          message: deletion.message, onDelete: deletion.perform)
      }
    }
  }
}

/// Neutral outlined statement about one exact artifact. Deliberately not a `RedeStatusPill`: it
/// never uses the green/blue/orange state colours, because a file check is not an endorsement.
struct NeutralEvidencePill: View {
  let pill: LocalModelCatalogPresentation.VerificationPill

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 4) {
      Image(systemName: "info.circle")
        .font(.system(size: 9.5, weight: .semibold))
        .accessibilityHidden(true)
      Text(pill.label)
        .font(.system(size: 10.5, weight: .medium))
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(.secondary)
    .padding(.horizontal, 7)
    .padding(.vertical, 3)
    .overlay(
      RoundedRectangle(cornerRadius: 9, style: .continuous)
        .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 0.5)
    )
    .help(pill.help)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(pill.label)
    .accessibilityHint(pill.help)
  }
}
