import SwiftUI

/// Keep progress, the current task and navigation in separate layout regions.
struct OnboardingWizardView: View {
  @Bindable var appState: AppState
  @State private var viewModel: OnboardingViewModel

  /// Closes the wizard window (the "später" link and the red close button share this path).
  let onClose: () -> Void
  /// Finishes onboarding, closes the window, and opens the popover settings.
  let onOpenSettings: () -> Void

  /// Step controls are constrained to a calm single column, Apple-setup-assistant style.
  private static let contentWidth: CGFloat = 496

  init(appState: AppState, onClose: @escaping () -> Void, onOpenSettings: @escaping () -> Void) {
    self.appState = appState
    self.onClose = onClose
    self.onOpenSettings = onOpenSettings
    _viewModel = State(initialValue: OnboardingViewModel(appState: appState))
  }

  var body: some View {
    VStack(spacing: 0) {
      progress
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          header
          stepBody
        }
        .frame(maxWidth: Self.contentWidth, alignment: .leading)
        .padding(.horizontal, 32)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
      }
      .id(viewModel.step)
      .redeTransition(.opacity)
      footer
    }
    .frame(minWidth: 620, minHeight: 610)
    .redeAnimation(.easeInOut(duration: 0.16), value: viewModel.step)
    .fontDesign(.rounded)
    .tint(RedeBrand.violet)
  }

  private var progress: some View {
    VStack(spacing: 13) {
      HStack(spacing: 10) {
        Wordmark(size: 18)
        Text("schritt \(viewModel.position) von \(viewModel.steps.count)")
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(.secondary)
        Spacer()
        if !viewModel.isLastStep {
          Button("später", action: onClose)
            .buttonStyle(PopoverActionButtonStyle(.quiet))
            .accessibilityLabel("einrichtung später fortsetzen")
        }
      }
      .padding(.horizontal, 24)
      ProgressView(value: Double(viewModel.position), total: Double(viewModel.steps.count))
        .progressViewStyle(.linear)
        .controlSize(.small)
        .accessibilityHidden(true)
    }
    .padding(.top, 14)
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(viewModel.step.headline)
        .font(.system(size: 26, weight: .semibold, design: .rounded))
        .accessibilityAddTraits(.isHeader)
      Text(viewModel.step.subheadline)
        .font(.system(size: 14))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Step body (controls only — the hero carries title + subtitle)

  @ViewBuilder
  private var stepBody: some View {
    switch viewModel.step {
    case .welcome:
      WelcomeStepView(appState: appState, customize: $viewModel.customize)
    case .installLocation:
      InstallLocationStepView()
    case .permissions:
      PermissionsStepView(appState: appState)
    case .processing:
      ProcessingStepView(appState: appState)
    case .models:
      ModelsStepView(appState: appState)
    case .modes:
      ModesStepView(appState: appState, viewModel: viewModel)
    case .hotkeys:
      HotkeysStepView(appState: appState)
    case .dictationTest:
      DictationTestStepView(appState: appState)
    case .extras:
      ExtrasStepView(appState: appState)
    case .finish:
      FinishStepView(appState: appState, onOpenSettings: openSettings)
    }
  }

  // MARK: - Footer

  private var footer: some View {
    HStack(spacing: 12) {
      if !viewModel.isFirstStep {
        Button(action: back) {
          Label("zurück", systemImage: "chevron.left")
        }
        .buttonStyle(PopoverActionButtonStyle(.secondary))
      }
      Spacer(minLength: 0)
      if let reason = viewModel.blockedReason(appState) {
        Text(reason)
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
      }
      if viewModel.isLastStep {
        Button("einstellungen", action: openSettings)
          .buttonStyle(PopoverActionButtonStyle(.secondary))
      }
      primaryButton
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 16)
    .overlay(alignment: .top) { Divider() }
  }

  // DESIGN.md: GlassProminentButtonStyle is the primary CTA in floating surfaces (pill, onboarding
  // footer) — prominent glass on macOS 26, PopoverActionButtonStyle(.primary) on 14–25.
  private var primaryButton: some View {
    Button {
      primaryAction()
    } label: {
      HStack(spacing: 5) {
        Text(viewModel.step.primaryActionLabel)
        if !viewModel.isLastStep {
          Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .bold))
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(GlassProminentButtonStyle())
    .disabled(!viewModel.canAdvance(appState))
    .modifier(DefaultActionShortcut(isEnabled: viewModel.canAdvance(appState)))
  }

  // MARK: - Actions

  private func back() {
    viewModel.back()
  }

  private func primaryAction() {
    guard viewModel.canAdvance(appState) else { return }
    if viewModel.step == .modes {
      viewModel.persistPrompts(appState)
    }
    if viewModel.isLastStep {
      viewModel.finish(appState)
      onClose()
    } else {
      viewModel.next()
    }
  }

  private func openSettings() {
    viewModel.finish(appState)
    onOpenSettings()
  }
}

/// Binds the Return key (`.defaultAction`) to the primary footer button only while it can advance,
/// so Esc/Return never fire a disabled step transition.
private struct DefaultActionShortcut: ViewModifier {
  let isEnabled: Bool

  func body(content: Content) -> some View {
    if isEnabled {
      content.keyboardShortcut(.defaultAction)
    } else {
      content
    }
  }
}
