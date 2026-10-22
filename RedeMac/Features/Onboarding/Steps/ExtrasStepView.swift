import SwiftUI

/// Step: small comfort opt-ins, one theme — how rede behaves around you. Everything here is
/// optional, default off, and changeable later in the System/Vokabular tabs. The memory toggle is
/// privacy-sensitive, so its caption stays sober and explicit (DESIGN.md).
struct ExtrasStepView: View {
  @Bindable var appState: AppState

  @State private var launchAtLoginService = LaunchAtLoginService()

  var body: some View {
    VStack(alignment: .leading, spacing: OnboardingChrome.contentSpacing) {
      launchAtLoginCard
      soundCard
      memoryCard
    }
    .onAppear { launchAtLoginService.refresh() }
  }

  // MARK: - Launch at login

  private var launchAtLoginCard: some View {
    OnboardingCard {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          SectionLabel(text: "autostart", icon: "power")
          Spacer()
          Toggle(
            "rede automatisch starten",
            isOn: Binding(
              get: { launchAtLoginService.isEnabled },
              set: { launchAtLoginService.setEnabled($0) }
            )
          )
          .toggleStyle(.switch)
          .controlSize(.small)
          .labelsHidden()
          .accessibilityLabel("rede automatisch starten")
        }

        Text(launchAtLoginService.errorText ?? launchAtLoginService.helperText)
          .font(.system(size: 10.5))
          .foregroundStyle(
            launchAtLoginService.errorText == nil
              ? AnyShapeStyle(.secondary)
              : AnyShapeStyle(.red)
          )
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  // MARK: - Sound feedback

  private var soundCard: some View {
    OnboardingCard {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          SectionLabel(text: "töne", icon: "speaker.wave.2")
          Spacer()
          Toggle(
            "töne bei start, fertig und fehler",
            isOn: $appState.appSettings.soundFeedbackEnabled
          )
          .toggleStyle(.switch)
          .controlSize(.small)
          .labelsHidden()
          .accessibilityLabel("töne bei start, fertig und fehler")
        }

        Text("kurze systemtöne als rückmeldung — fürs diktieren per hotkey, ohne hinzusehen.")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)

        if appState.appSettings.soundFeedbackEnabled {
          HStack(spacing: 8) {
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

  // MARK: - Archive & memory (privacy-sensitive opt-in)

  private var memoryCard: some View {
    OnboardingCard(accent: appState.isUnifiedMemoryEnabled ? .green : nil) {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          SectionLabel(text: "verlauf & memory", icon: "brain")
          if appState.isUnifiedMemoryEnabled {
            RedeStatusPill(state: .local, label: "lokal gespeichert")
          }
          Spacer()
          Toggle("verlauf und memory einschalten", isOn: $appState.isUnifiedMemoryEnabled)
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
            .accessibilityLabel("verlauf und memory einschalten")
        }

        // Privacy copy stays sober and explicit: what is stored, what is downloaded once, where the
        // content can go, and what „aus“ does not do. The same sentences as the memory hub.
        Text(
          MemoryPrivacyCopy.masterCaption + " "
            + MemoryPrivacyCopy.memoryFlow(ProcessingPath(settings: appState.appSettings)) + " "
            + MemoryPrivacyCopy.masterOffNote
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

        if appState.isUnifiedMemoryEnabled {
          Text("feintuning findest du im tab gedächtnis.")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }
}
