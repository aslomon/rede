import SwiftUI

/// Card `aufnahme & tastenkürzel` at the top of the modi tab: how a recording starts and ends, how
/// long it may run, whether pauses are trimmed and whether sounds play. It used to sit in the system
/// tab, away from the mode cards that own the hotkey recorders. Every binding is the same
/// `AppSettings` field as before — only the place changed.
struct DictationBehaviorSection: View {
  @Bindable var appState: AppState

  /// Selectable dictation length caps (minutes). The cap is only a runaway guard — these are all
  /// comfortably under whisper-1's 25 MB online limit at 16 kHz mono.
  private static let dictationLengthOptions = [3, 10, 30, 60]

  var body: some View {
    SettingsSection("aufnahme", icon: "mic") {
      hotkeyModeBlock
      Divider().opacity(0.4)
      lengthBlock
      Divider().opacity(0.4)
      soundsBlock
    }
  }

  // MARK: - Hold / toggle

  private var hotkeyModeBlock: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("tastenkürzel")
        Spacer(minLength: 4)
        Picker("tastenkürzel", selection: $appState.appSettings.hotkeyMode) {
          ForEach(HotkeyMode.allCases) { mode in
            Text(mode.displayName).tag(mode)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .accessibilityLabel("tastenkürzel-modus")
      }

      Text(appState.appSettings.hotkeyMode.description)
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

      hotkeyWarnings
    }
  }

  @ViewBuilder
  private var hotkeyWarnings: some View {
    if !appState.hotkeyValidationIssues.isEmpty {
      VStack(alignment: .leading, spacing: 6) {
        ForEach(hotkeyWarningRows, id: \.self) { row in
          HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(.orange)
              .accessibilityHidden(true)
            Text(row)
              .font(.system(size: 10.5))
              .foregroundStyle(.orange)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 7)
      // Flat tint — nested inside the card, so no glass layer (DESIGN.md).
      .tintBanner(.orange, cornerRadius: 8)
    }
  }

  private var hotkeyWarningRows: [String] {
    appState.hotkeyValidationIssues.map { issue in
      switch issue {
      case .duplicate(let label, let modeIDs):
        let names = modeIDs.map(modeDisplayName).joined(separator: ", ")
        return "\(label): \(names)"
      }
    }
  }

  private func modeDisplayName(_ modeID: ModeConfig.ID) -> String {
    guard let config = appState.modeConfig(for: modeID) else { return modeID }
    return appState.displayName(for: config)
  }

  // MARK: - Length and pauses

  private var lengthBlock: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("zeitlimit")
        Spacer(minLength: 4)
        Picker("zeitlimit", selection: $appState.appSettings.maxDictationMinutes) {
          ForEach(Self.dictationLengthOptions, id: \.self) { minutes in
            Text("\(minutes) Min").tag(minutes)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .accessibilityLabel("maximale aufnahmelänge")
      }

      Toggle(isOn: $appState.appSettings.silenceTrimmingEnabled) {
        Text("sprechpausen kürzen").frame(maxWidth: .infinity, alignment: .leading)
      }
      .toggleStyle(.switch)
      .controlSize(.small)

      // Privacy-relevant one-liner stays visible; the long rationale moves behind the disclosure.
      Text("rede kürzt pausen lokal auf deinem Mac.")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

      InfoDisclosure("zeitlimit und pausen") {
        VStack(alignment: .leading, spacing: 5) {
          Text(
            "die aufnahmelänge schützt nur vor vergessenen aufnahmen — du kannst problemlos "
              + "mehrere minuten am stück diktieren. bei der online-transkription bleibt das "
              + "25-MB-Limit von OpenAI bestehen."
          )
          Text(
            "pausen-kürzung schneidet längere gesprächspausen vor der transkription heraus — "
              + "kürzeres audio, schnellere und günstigere online-verarbeitung."
          )
        }
      }
    }
  }

  // MARK: - Sounds

  private var soundsBlock: some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle(isOn: $appState.appSettings.soundFeedbackEnabled) {
        Text("töne bei start, ende und fehler").frame(maxWidth: .infinity, alignment: .leading)
      }
      .toggleStyle(.switch)
      .controlSize(.small)

      if appState.appSettings.soundFeedbackEnabled {
        HStack(spacing: 12) {
          Text("anhören:")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
          Button("start") { EarconPlayer.play(.start) }
            .buttonStyle(PopoverActionButtonStyle(.quiet))
          Button("fertig") { EarconPlayer.play(.done) }
            .buttonStyle(PopoverActionButtonStyle(.quiet))
          Button("fehler") { EarconPlayer.play(.error) }
            .buttonStyle(PopoverActionButtonStyle(.quiet))
        }
      }
    }
  }
}
