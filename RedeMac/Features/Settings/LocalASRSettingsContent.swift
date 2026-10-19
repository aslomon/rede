import SwiftUI

/// Pure rendering of the "lokale spracherkennung" card: the engine choice (Whisper as before, Apple
/// Speech, Moonshine) and the local live switch. Every change leaves through a closure;
/// `LocalASRSettingsSection` binds them to AppState and the manager. Logic: `LocalASRSettingsModel`.
struct LocalASRSettingsContent: View {
  let model: LocalASRSettingsModel
  let lastError: LocalASRFailure?
  let lastFallback: LocalASRFailure?
  let onSelect: (LocalASRSelection?) -> Void
  let onPrimary: (LocalASRModelDescriptor, LocalASRSettingsModel.PrimaryAction) -> Void
  let onRemove: (LocalASRModelDescriptor) -> Void
  let onLive: (Bool) -> Void
  let onDismissFallback: () -> Void
  /// Non-nil only where no Whisper card (which carries its own link) sits below this one.
  let onManageModels: (() -> Void)?

  var body: some View {
    SettingsSection(
      "lokale spracherkennung", icon: "waveform.and.mic", caption: LocalASRSettingsCopy.caption,
      trailing: { LocalASRStatusPill(pill: model.headerPill) },
      content: {
        engineList
        disclosure(
          LocalASRSettingsCopy.engineDisclosureLabel, LocalASRSettingsCopy.engineDisclosure)
        feedback
        Divider().opacity(0.4)
        liveRow
        if let onManageModels {
          Button(action: onManageModels) {
            Label(LocalASRSettingsCopy.moreModels, systemImage: "square.stack.3d.up")
          }
          .buttonStyle(PopoverActionButtonStyle(.secondary))
        }
      })
  }

  // MARK: - Engines

  private var engineList: some View {
    VStack(spacing: 8) {
      ModelSelectRow(
        title: LocalASRSettingsCopy.whisperTitle, subtitle: model.whisperSubtitle,
        isActive: model.usesWhisper, select: { onSelect(nil) })
      ForEach(model.descriptors) { descriptor in
        LocalASREngineRow(
          model: model, descriptor: descriptor,
          onSelect: { onSelect(descriptor.selection) },
          onPrimary: { onPrimary(descriptor, $0) },
          onRemove: { onRemove(descriptor) })
      }
    }
  }

  /// Last fallback (calm, dismissible) and last preparation error (red, like the Whisper errors).
  @ViewBuilder
  private var feedback: some View {
    if let lastFallback {
      HStack(alignment: .top, spacing: 6) {
        Image(systemName: "arrow.triangle.branch")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        Text(lastFallback.fallbackCopy)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 4)
        Button(action: onDismissFallback) {
          Image(systemName: "xmark")
        }
        .buttonStyle(PopoverIconButtonStyle(.quiet))
        .accessibilityLabel(LocalASRSettingsCopy.dismissHint)
      }
      .padding(8)
      .tokenCard(cornerRadius: 8)
    }
    if let lastError {
      Text(lastError.copy(in: .preparing))
        .font(.system(size: 10.5))
        .foregroundStyle(.red)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Local live

  /// Never disabled: with live off the line still names what is missing, so the option stays
  /// discoverable. Works in secure-local AND ordinary privacy; OpenAI live is a separate switch.
  private var liveRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      Toggle(isOn: Binding(get: { model.localLiveEnabled }, set: onLive)) {
        Label("live-text lokal beim sprechen", systemImage: "waveform.badge.mic")
          .labelStyle(QuietToggleLabelStyle())
      }
      .toggleStyle(.switch)
      .controlSize(.small)

      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Image(systemName: model.liveTone.icon)
          .font(.system(size: 9.5, weight: .semibold))
          .foregroundStyle(model.liveTone.tint)
          .accessibilityHidden(true)
        Text(model.liveLine)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Text(LocalASRSettingsCopy.liveFallback)
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      disclosure(LocalASRSettingsCopy.liveDisclosureLabel, LocalASRSettingsCopy.liveDisclosure)
    }
  }

  private func disclosure(_ label: String, _ paragraphs: [String]) -> some View {
    InfoDisclosure(label) {
      VStack(alignment: .leading, spacing: 6) {
        ForEach(paragraphs, id: \.self) { Text($0) }
      }
    }
  }
}
