import Foundation

/// Builds an opt-in plan for the selected rewrite mode and processing path.
enum PurposeRoutingPlanner {
  struct Inputs {
    var settings: AppSettings
    var config: ModeConfig
    var rewriteBackend: RewriteBackend
    var hasAPIKey: Bool
    var targetIsSecureField: Bool
    var appName: String?
    var selection: SelectionContext?
    var automaticContext: AutomaticRewriteContext?
    var destination: PasteContextCategory?
  }

  static func plan(
    _ inputs: Inputs, router: @autoclosure () -> any PurposeRouting,
    localRouter: @autoclosure () -> any PurposeRouting = LocalPurposeRouter()
  ) -> PurposeRoutingPlan? {
    guard inputs.config.slot != .englishTranslation, !inputs.targetIsSecureField,
      inputs.config.rewrite.replyContextMode != .editSelection
    else { return nil }
    let blocked = PurposeRoutingEligibility.resolve(
      masterEnabled: inputs.settings.activePurposeRoutingEnabled,
      modeAutomatic: inputs.config.rewrite.purposeRoutingMode(
        secureLocal: inputs.settings.secureLocalModeEnabled).isAutomatic,
      secureLocal: inputs.settings.secureLocalModeEnabled,
      rewriteIsOpenAI: inputs.rewriteBackend == .openai,
      kindRewrites: inputs.config.kind.rewritesText,
      hasAPIKey: inputs.hasAPIKey)
    guard blocked == nil else { return nil }
    if inputs.settings.secureLocalModeEnabled {
      return PurposeRoutingPlan(
        router: localRouter(), appName: nil, selection: nil, automaticContext: nil,
        includesFieldText: false, destination: inputs.destination)
    }

    return PurposeRoutingPlan(
      router: router(),
      appName: inputs.appName,
      selection: inputs.selection,
      automaticContext: inputs.automaticContext,
      includesFieldText: inputs.settings.purposeRoutingIncludesFieldText
        && inputs.config.rewrite.useAutomaticFieldContext)
  }
}
