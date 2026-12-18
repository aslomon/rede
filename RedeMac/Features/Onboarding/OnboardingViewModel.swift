import Observation
import SwiftUI

/// Drives the first-run wizard. Owns the step cursor, the per-step advance gating, and the
/// editable example-prompt drafts that get persisted into the rewrite modes on advance.
/// All persistence routes through `AppState` so the wizard never touches `settings.json` directly.
@Observable
@MainActor
final class OnboardingViewModel {
  enum OnboardingStep: Int, CaseIterable, Identifiable {
    /// Brand intro + the user's name (writing perspective) — one decision, asked once.
    case welcome
    case installLocation
    case permissions
    case processing
    case models
    case modes
    /// Hold-vs-toggle decision plus a read-only keycap overview of the default mode hotkeys.
    case hotkeys
    /// Safe in-wizard dictation test that never auto-pastes.
    case dictationTest
    /// Small opt-in comfort toggles: launch at login, sound feedback, verlauf & memory.
    case extras
    case finish

    var id: Int { rawValue }

    var title: String {
      switch self {
      case .welcome:
        return "start"
      case .installLocation: return "speicherort"
      case .permissions:
        return "rechte"
      case .processing: return "verarbeitung"
      case .models:
        return "modelle"
      case .modes: return "modi"
      case .hotkeys: return "hotkeys"
      case .dictationTest:
        return "test"
      case .extras: return "extras"
      case .finish: return "fertig"
      }
    }

    var primaryActionLabel: String {
      switch self {
      case .finish: return "fertig"
      default: return "weiter"
      }
    }

    var headline: String {
      switch self {
      case .welcome:
        return "dein erstes diktat"
      case .installLocation: return "rede in den programme-ordner legen"
      case .permissions:
        return "mikrofon und direktes einfügen"
      case .processing: return "wo soll rede dein diktat verarbeiten?"
      case .models:
        return "spracherkennung einrichten"
      case .modes: return "schreibstil je modus"
      case .hotkeys: return "aufnahme über die tastatur"
      case .dictationTest:
        return "probiere ein diktat aus"
      case .extras: return "weitere einstellungen"
      case .finish: return "deine einrichtung"
      }
    }

    var subheadline: String {
      switch self {
      case .welcome:
        return "rede schreibt, wo dein cursor steht. richte zuerst die aufnahme und die spracherkennung ein."
      case .installLocation: return "so finden automatische updates und der anmeldestart dieselbe app."
      case .permissions:
        return "das mikrofon nimmt deine stimme auf. ohne bedienungshilfen kannst du den text selbst einfügen."
      case .processing: return "du kannst die auswahl später in der menüleiste ändern."
      case .models:
        return "zum diktieren reicht die spracherkennung. für neue formulierungen brauchst du ein sprachmodell."
      case .modes: return "ändere die anweisungen oder behalte die vorlagen für E-Mail, Prompt und Social."
      case .hotkeys: return "wähle, wie du die aufnahme startest und beendest."
      case .dictationTest:
        return "dein text erscheint nur hier. rede fügt ihn nirgendwo ein und speichert ihn nicht im verlauf."
      case .extras: return "du kannst diese optionen auch später in den einstellungen ändern."
      case .finish: return "nach dem schließen findest du rede oben in der menüleiste."
      }
    }
  }

  var step: OnboardingStep = .welcome
  var customize = false
  private let showInstall = RedeInstallLocationService.shouldOfferMoveToApplications

  var steps: [OnboardingStep] {
    var path: [OnboardingStep] = [.welcome]
    if showInstall { path.append(.installLocation) }
    path += [.permissions, .processing, .models, .dictationTest]
    if customize { path += [.modes, .hotkeys, .extras] }
    return path + [.finish]
  }

  var position: Int { (steps.firstIndex(of: step) ?? 0) + 1 }

  /// Editable drafts for the curated example prompts, seeded from the live mode config so a
  /// returning user sees their own prompt, and a fresh user sees the `ModeDefaults` example.
  var emailPrompt: String
  var promptPrompt: String
  var socialPrompt: String
  private let isOpenAIKeyConfigured: () -> Bool

  init(
    appState: AppState,
    isOpenAIKeyConfigured: @escaping () -> Bool = { KeychainService.isConfigured }
  ) {
    self.isOpenAIKeyConfigured = isOpenAIKeyConfigured
    customize = appState.appSettings.hasCompletedOnboarding
    emailPrompt = Self.seededPrompt(for: .textImprover, appState: appState)
    promptPrompt = Self.seededPrompt(for: .dampfAblassen, appState: appState)
    socialPrompt = Self.seededPrompt(for: .emojiText, appState: appState)
  }

  private static func seededPrompt(for type: WorkflowType, appState: AppState) -> String {
    let current = appState.modeConfig(for: type).rewrite.systemPrompt
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if !current.isEmpty { return current }
    return ModeConfig.defaultRewrite(for: type).systemPrompt
  }

  // MARK: - Navigation

  func back() {
    guard let index = steps.firstIndex(of: step), index > 0 else { return }
    step = steps[index - 1]
  }

  func next() {
    guard let index = steps.firstIndex(of: step),
      index < steps.count - 1
    else { return }
    step = steps[index + 1]
  }

  var isFirstStep: Bool { step == .welcome }
  var isLastStep: Bool { step == .finish }

  /// Soft gating: only the steps that would otherwise leave the app unusable block the primary
  /// button. Both the optional name and system permissions can be set later.
  func canAdvance(_ appState: AppState) -> Bool {
    switch step {
    case .installLocation, .permissions, .modes, .hotkeys, .dictationTest, .extras, .finish:
      return true
    case .welcome: return true
    case .processing:
      return appState.appSettings.secureLocalModeEnabled || isOpenAIKeyConfigured()
    case .models:
      // Mirrors `AppState.transcriptionBackendReady`: a local setup is complete with Apple Speech
      // or Moonshine and no Whisper; online needs the OpenAI key and nothing local — an installed
      // Whisper is no fallback for the online route.
      if appState.appSettings.secureLocalModeEnabled { return appState.localTranscriptionReady }
      return isOpenAIKeyConfigured()
    }
  }

  /// Why the primary button is disabled, or nil while it can advance. Pure copy for the footer.
  func blockedReason(_ appState: AppState) -> String? {
    guard !canAdvance(appState) else { return nil }
    switch step {
    case .processing:
      return "für „online · OpenAI“ fehlt der API-Key."
    case .models:
      return appState.appSettings.secureLocalModeEnabled
        ? "wähl eine spracherkennung und lade, was fehlt."
        : "für „online · OpenAI“ fehlt der API-Key."
    default:
      return nil
    }
  }

  // MARK: - Persistence

  /// Writes the example-prompt drafts back into their modes. Called on every advance off the
  /// modes step and on finish so the user's edits are never lost.
  func persistPrompts(_ appState: AppState) {
    let email = emailPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
    let prompt = promptPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
    let social = socialPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
    appState.updateMode(.textImprover) { $0.rewrite.systemPrompt = email }
    appState.updateMode(.dampfAblassen) { $0.rewrite.systemPrompt = prompt }
    appState.updateMode(.emojiText) { $0.rewrite.systemPrompt = social }
  }

  /// Resets a draft back to the curated `ModeDefaults` example (the "beispiel" link).
  func restoreExample(for type: WorkflowType) {
    let example = ModeConfig.defaultRewrite(for: type).systemPrompt
    switch type {
    case .textImprover: emailPrompt = example
    case .dampfAblassen: promptPrompt = example
    case .emojiText: socialPrompt = example
    default: break
    }
  }

  /// Wizard completion: persist drafts, flip the launch-gating flag, and mark onboarding seen.
  func finish(_ appState: AppState) {
    if customize { persistPrompts(appState) }
    appState.appSettings.hasCompletedOnboarding = true
    appState.markOnboardingSeen()
  }
}
