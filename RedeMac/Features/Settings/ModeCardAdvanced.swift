import SwiftUI

// MARK: - ModeCardView advanced + emoji subviews
//
// The "Erweitert" disclosure of a mode card: tone, custom prompt, context, reply-context,
// memory toggle and the reset footer — plus the always-basic emoji-density picker. Split out of
// `ModeCardView.swift` to keep each file compact (DESIGN.md / code-quality rules).
extension ModeCardView {

  // MARK: - Tone / Prompt / Context / Reply

  var tonePicker: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("ton im modus")
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
      Picker("", selection: bind(\.rewrite.tone)) {
        ForEach(TextImprovementSettings.TextTone.allCases) { tone in
          Text(tone.displayName).tag(tone)
        }
      }
      .pickerStyle(.segmented)
      .disabled(hasCustomPrompt)
    }
  }

  var systemPromptEditor: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 8) {
        Text("eigene anweisung")
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
        Spacer()
        Button {
          improveSystemPrompt()
        } label: {
          Label(isImprovingPrompt ? "verbessert …" : "verbessern", systemImage: "wand.and.stars")
        }
        .buttonStyle(PopoverActionButtonStyle(.quiet))
        .disabled(isImprovingPrompt || !appState.canImproveSystemPrompts)
        .help("systemprompt mit \(appState.promptImprovementEngineLabel) verbessern")
      }
      // Real text-field surface (DESIGN.md: controlBackground/textBackground für Felder) — the
      // earlier primary.opacity(0.03) wash was nearly invisible against the card in dark mode.
      TextEditor(text: bind(\.rewrite.systemPrompt))
        .font(.system(size: 11))
        .frame(height: 96)
        .scrollContentBackground(.hidden)
        .padding(8)
        .background(
          Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
        .overlay(
          RoundedRectangle(cornerRadius: 6).strokeBorder(
            Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5))

      if let promptImprovementError {
        Text(promptImprovementError)
          .font(.system(size: 10))
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  var contextField: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("kontext")
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
      TextField("z. B. \"E-Mails im bereich unternehmensberatung\"", text: bind(\.rewrite.context))
        .textFieldStyle(.roundedBorder)
        .font(.system(size: 11))
        .disabled(hasCustomPrompt)
    }
  }

  var replyContextPicker: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("markierten text einbeziehen")
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
      Picker("", selection: bind(\.rewrite.replyContextMode)) {
        ForEach(ReplyContextMode.allCases) { mode in
          Text(mode.displayName).tag(mode)
        }
      }
      .labelsHidden()
      .controlSize(.small)
      .pickerStyle(.menu)
      if config.rewrite.replyContextMode != .off {
        InfoDisclosure("kontext-details") {
          Text(
            "liest die aktuelle auswahl in der app und bezieht sie als kontext ein. bei OpenAI-Verarbeitung wird der markierte text mitgesendet."
          )
        }
      }
    }
  }

  var emojiDensityPicker: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("emoji-dichte")
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
      Picker("", selection: bind(\.rewrite.emojiDensity)) {
        ForEach(EmojiTextSettings.EmojiDensity.allCases) { density in
          Text(density.displayName).tag(density)
        }
      }
      .pickerStyle(.segmented)
      .disabled(hasCustomPrompt)
    }
  }

  // MARK: - Field text and memory (rewrite modes only)

  /// `feldtext einbeziehen`: the mode reads the text of the focused field. The destination is said
  /// at the switch, per path, and the missing accessibility right is named with a jump to it.
  @ViewBuilder
  var automaticFieldContextToggle: some View {
    VStack(alignment: .leading, spacing: 3) {
      Toggle(isOn: bind(\.rewrite.useAutomaticFieldContext)) {
        Label("feldtext einbeziehen", systemImage: "text.cursor")
          .labelStyle(QuietToggleLabelStyle())
      }
      .toggleStyle(.switch)
      .controlSize(.small)
      .font(.system(size: 11))

      Text(
        "liest den text im aktuellen feld (gekürzt) — "
          + MemoryPrivacyCopy.fieldTextModeLine(ProcessingPath(settings: appState.appSettings))
          + "."
      )
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)

      if config.rewrite.useAutomaticFieldContext, !appState.accessibilityPermissionGranted {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text("ohne die freigabe „bedienungshilfen“ kann rede keinen feldtext lesen.")
            .font(.system(size: 10.5))
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
          Button("zur freigabe") {
            appState.openSettings(tab: 4, anchor: .accessibility)
          }
          .buttonStyle(PopoverActionButtonStyle(.quiet))
        }
      }
    }
  }

  /// The global Memory gate for this mode's kind: the Memory master switches the underlying
  /// settings, and a per-mode switch can only take effect while they are on.
  private var memoryGateIsOpen: Bool {
    if type == .textImprover {
      return appState.appSettings.memoryContextEnabled
        || appState.appSettings.semanticEmailMemoryEnabled
    }
    return appState.appSettings.memoryContextEnabled
  }

  @ViewBuilder
  var unifiedMemoryControls: some View {
    VStack(alignment: .leading, spacing: 6) {
      Toggle(isOn: unifiedMemoryBinding) {
        Label("memory nutzen", systemImage: "brain")
          .labelStyle(QuietToggleLabelStyle())
      }
      .toggleStyle(.switch)
      .controlSize(.small)
      .font(.system(size: 11))
      .disabled(!memoryGateIsOpen)

      if !memoryGateIsOpen {
        // Effective state: the toggle reads off and is disabled while the global gate is off. The
        // stored per-mode value is untouched and applies again once memory is switched on.
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text("memory ist aus — einschalten im tab gedächtnis.")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
          Button("zu gedächtnis") {
            appState.openSettings(tab: 3)
          }
          .buttonStyle(PopoverActionButtonStyle(.quiet))
        }
      }

      if type == .textImprover, config.rewrite.useSemanticEmailMemory, memoryGateIsOpen {
        Picker("", selection: bind(\.rewrite.semanticEmailEnrichmentLevel)) {
          ForEach(SemanticEmailEnrichmentLevel.allCases) { level in
            Text(level.displayName).tag(level)
          }
        }
        .pickerStyle(.segmented)
        .controlSize(.small)
        .accessibilityLabel("memory-umfang")
      }
    }
  }

  private var unifiedMemoryBinding: Binding<Bool> {
    Binding(
      get: {
        // Effective, not stored: a closed global gate reads off.
        guard memoryGateIsOpen else { return false }
        if type == .textImprover {
          return (config.rewrite.useMemoryContext && appState.appSettings.memoryContextEnabled)
            || (config.rewrite.useSemanticEmailMemory
              && appState.appSettings.semanticEmailMemoryEnabled)
        }
        return config.rewrite.useMemoryContext
      },
      set: { value in
        appState.updateMode(id: modeID) { mode in
          mode.rewrite.useMemoryContext = value
          if type == .textImprover {
            mode.rewrite.useSemanticEmailMemory = value
          }
        }
      }
    )
  }

  @ViewBuilder
  var variantChoiceToggle: some View {
    Toggle(isOn: bind(\.rewrite.showTwoVariants)) {
      Label("immer zwei versionen zeigen", systemImage: "square.split.2x1")
        .labelStyle(QuietToggleLabelStyle())
    }
    .toggleStyle(.switch)
    .controlSize(.small)
    .font(.system(size: 11))
  }

  func improveSystemPrompt() {
    guard !isImprovingPrompt else { return }
    isImprovingPrompt = true
    promptImprovementError = nil
    let targetConfig = config

    Task { @MainActor in
      let result = await appState.improveSystemPrompt(for: targetConfig)
      switch result {
      case .success(let improvedPrompt):
        appState.updateMode(id: modeID) { mode in
          mode.rewrite.systemPrompt = improvedPrompt
        }
      case .failure(let error):
        promptImprovementError = error.localizedDescription
      }
      isImprovingPrompt = false
    }
  }
}
