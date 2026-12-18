import SwiftUI

/// One selectable local ASR engine (Apple Speech, Moonshine) in the Modelle tab. Same row language
/// as every model row (DESIGN.md): the leading radio indicator is the ONE selection marker, name + status
/// pill + facts on the left, "nutzen" and the trash on the right. Preparation controls and the
/// progress sit in a detail block under the text so a narrow popover never squeezes the buttons.
struct LocalASREngineRow: View {
  let model: LocalASRSettingsModel
  let descriptor: LocalASRModelDescriptor
  let onSelect: () -> Void
  let onPrimary: (LocalASRSettingsModel.PrimaryAction) -> Void
  let onRemove: () -> Void

  private static let markerWidth: CGFloat = 16
  private static let markerGap: CGFloat = 10

  var body: some View {
    let status = model.status(of: descriptor)
    let title = model.title(for: descriptor)
    let selected = model.isSelected(descriptor)
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .top, spacing: Self.markerGap) {
        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(selected ? AnyShapeStyle(RedeBrand.violet) : AnyShapeStyle(.tertiary))
          // Fixed slot so the detail block below can align under the title exactly.
          .frame(width: Self.markerWidth)
          .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 1) {
          HStack(spacing: 6) {
            Text(title)
              .font(.system(size: 11.5, weight: .semibold))
              .lineLimit(1)
            LocalASRStatusPill(pill: status.pill)
          }
          Text(model.subtitle(for: descriptor))
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }

        Spacer(minLength: 8)

        if model.canSelect(descriptor) {
          Button("nutzen", action: onSelect)
            .buttonStyle(PopoverActionButtonStyle(.secondary))
            .accessibilityLabel("\(title) nutzen")
        }
        if model.canRemove(descriptor) {
          // Removal only trashes the files, so the confirmation says "papierkorb", not "frei".
          DeleteModelButton(
            displayName: title, freedSizeText: nil,
            message: model.removalMessage(for: descriptor), onDelete: onRemove)
        }
      }
      detail(status)
    }
    .padding(8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tokenCard(cornerRadius: 8)
  }

  // MARK: - Detail block

  private func detail(_ status: LocalASREngineStatus) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      if case .preparing(let work) = status {
        progress(work)
      } else if let line = model.statusLine(for: descriptor) {
        let needsAttention = status.pill.tone == .attention
        Text(line)
          .font(.system(size: 10.5))
          .foregroundStyle(needsAttention ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
          .fixedSize(horizontal: false, vertical: true)
      }
      if let action = model.primaryAction(for: descriptor), action != .cancel {
        actionButton(action)
      }
    }
    // Aligns under the title, past the marker slot + gap.
    .padding(.leading, Self.markerWidth + Self.markerGap)
  }

  private func progress(_ work: LocalASREngineStatus.Preparation) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 8) {
        if let fraction = work.fraction {
          ProgressView(value: fraction).controlSize(.small)
        } else {
          ProgressView().controlSize(.small)
          Spacer(minLength: 0)
        }
        Button {
          onPrimary(.cancel)
        } label: {
          Label("stopp", systemImage: "xmark.circle")
        }
        .buttonStyle(PopoverActionButtonStyle(.secondary))
        .accessibilityLabel("\(model.title(for: descriptor)) stoppen")
      }
      Text(model.progressLine(work, model: descriptor))
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder
  private func actionButton(_ action: LocalASRSettingsModel.PrimaryAction) -> some View {
    let title = model.title(for: descriptor)
    switch action {
    case .download:
      Button {
        onPrimary(.download)
      } label: {
        Label("laden", systemImage: "arrow.down.circle.fill")
      }
      .buttonStyle(PopoverActionButtonStyle(model.isSelected(descriptor) ? .primary : .secondary))
      .accessibilityLabel("\(title) laden")
    case .prepare:
      Button {
        onPrimary(.prepare)
      } label: {
        Label("vorbereiten", systemImage: "arrow.down.circle.fill")
      }
      .buttonStyle(PopoverActionButtonStyle(model.isSelected(descriptor) ? .primary : .secondary))
      .accessibilityLabel("\(title) vorbereiten")
    case .verify:
      Button {
        onPrimary(.verify)
      } label: {
        Label("prüfen", systemImage: "arrow.clockwise")
      }
      .buttonStyle(PopoverActionButtonStyle(.secondary))
      .accessibilityLabel("\(title) prüfen")
    case .cancel:
      EmptyView()
    }
  }
}

// MARK: - Tone → existing visual language

extension LocalASRTone {
  var pillState: RedeStatusPill.State {
    switch self {
    case .ready: return .ready
    case .download: return .download
    case .attention: return .warning
    case .neutral: return .muted
    case .local: return .local
    }
  }

  /// DESIGN.md Verfügbarkeits-Badges: ✓ grün / ↓ blau / ⚠ orange; neutral reuses the muted pill icon.
  var icon: String { pillState.icon }
  var tint: Color { pillState.tint }
}

struct LocalASRStatusPill: View {
  let pill: (tone: LocalASRTone, label: String)

  var body: some View {
    RedeStatusPill(state: pill.tone.pillState, label: pill.label)
  }
}
