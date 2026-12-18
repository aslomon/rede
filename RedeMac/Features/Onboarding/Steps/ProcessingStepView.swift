import SwiftUI

/// Step: choose where transcription and rewriting happen. Local is the first-run default; online
/// (OpenAI) reveals the key entry.
struct ProcessingStepView: View {
  @Bindable var appState: AppState
  @Environment(\.colorScheme) private var colorScheme

  private var isLocal: Bool { appState.appSettings.secureLocalModeEnabled }

  /// Same lock as the shared `verarbeitung` card: reopening the wizard during a dictation must not
  /// switch the route that run is using.
  private var isLocked: Bool {
    ProcessingPath.selectorIsLocked(during: appState.currentPhase)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: OnboardingChrome.contentSpacing) {
      VStack(spacing: 10) {
        choiceCard(
          selected: isLocal,
          icon: "lock.shield.fill",
          title: "lokal · sicher",
          detail: "audio und text bleiben auf deinem Mac. updates und modell-downloads brauchen internet."
        ) {
          choose(local: true)
        }

        choiceCard(
          selected: !isLocal,
          icon: "cloud",
          title: "online · OpenAI",
          detail:
            "audio und text gehen an OpenAI. du brauchst einen eigenen API-Key."
        ) {
          choose(local: false)
        }
      }

      if isLocked {
        Text(ProcessingPath.selectorLockedHint)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      if isLocal {
        offlineAssurance
      } else {
        OnboardingCard {
          OpenAIKeySection(appState: appState)
        }
      }
    }
  }

  /// The one writer of the route in this step; re-checks the lock at tap time, not only in the view.
  private func choose(local: Bool) {
    guard !ProcessingPath.selectorIsLocked(during: appState.currentPhase) else { return }
    appState.appSettings.secureLocalModeEnabled = local
  }

  private func choiceCard(
    selected: Bool,
    icon: String,
    title: String,
    detail: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
          .font(.system(size: 14))
          .foregroundStyle(selected ? RedeBrand.violet : .secondary)
          .frame(width: 18, height: 18)
          .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Image(systemName: icon)
              .font(.system(size: 12, weight: .semibold))
              .foregroundStyle(.secondary)
              .accessibilityHidden(true)
            Text(title)
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(.primary)
          }
          Text(detail)
            .font(.system(size: 12.5))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background { choiceSurface(selected) }
    }
    .contentShape(Rectangle())
    .buttonStyle(.plain)
    .disabled(isLocked)
    .help(title)
    .accessibilityLabel(title)
    .accessibilityValue(detail)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func choiceSurface(_ selected: Bool) -> some View {
    let fill = selected ? MenuBarTokens.tintFill(RedeBrand.violet, colorScheme: colorScheme)
      : MenuBarTokens.cardFill(colorScheme: colorScheme).opacity(0.4)
    let border = selected ? MenuBarTokens.tintStroke(RedeBrand.violet, colorScheme: colorScheme)
      : MenuBarTokens.cardStroke(colorScheme: colorScheme)
    let shape = RoundedRectangle(cornerRadius: OnboardingChrome.cardCornerRadius)
    return shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: selected ? 1 : 0.5))
  }

  /// What comes next on the local path. Honest about the one thing that needs the internet: loading
  /// a model, once, without any content.
  private var offlineAssurance: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "info.circle")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.secondary)
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
      Text(
        "im nächsten schritt wählst du die spracherkennung und lädst, was fehlt. das braucht "
          + "einmalig internet, ohne deine inhalte."
      )
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
  }
}
