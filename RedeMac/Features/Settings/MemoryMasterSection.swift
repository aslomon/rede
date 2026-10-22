import SwiftUI

/// The Memory master card of the `gedächtnis` facet (moved here from the vocabulary tab): one switch
/// for verlauf, wörter lernen, schreibbeispiele and the one-time embedding download, with every
/// effect itemised in the caption and the off-semantics stated. Dependencies are visible at the
/// switches: the learning switch says `braucht den verlauf …` while the verlauf is off. No switch
/// semantics changed — the bindings are the same `AppState` properties as before.
struct MemoryMasterSection: View {
  @Bindable var appState: AppState
  /// Jumps to the facet that lists the learning suggestions.
  var onShowSuggestions: () -> Void = {}

  var body: some View {
    SettingsSection(
      "memory",
      icon: "brain",
      action: (
        label: "prüfen",
        perform: { Task { await appState.localModelManager.refresh() } }
      ),
      caption: MemoryPrivacyCopy.masterCaption
    ) {
      // 1. Master toggle + status pill
      HStack {
        Toggle("memory einschalten", isOn: $appState.isUnifiedMemoryEnabled)
          .toggleStyle(.switch)
          .controlSize(.small)
        Spacer()
        RedeStatusPill(state: memoryPillState, label: appState.unifiedMemoryStatusLabel)
      }

      if appState.isUnifiedMemoryEnabled {
        Text(MemoryPrivacyCopy.masterOffNote)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)

        // 2. Suggestions nudge banner — before the details
        improvementSuggestionsNudge

        // 3. "jetzt analysieren" directly below the master toggle (primary action)
        HStack(spacing: 8) {
          if appState.isRecomputingMemory {
            ProgressView()
              .controlSize(.small)
          }
          Button {
            appState.recomputeMemory()
          } label: {
            Label("jetzt analysieren", systemImage: "sparkle.magnifyingglass")
          }
          .buttonStyle(PopoverActionButtonStyle(.primary))
          .disabled(appState.isRecomputingMemory || !appState.isArchiveEnabled)
        }
        if !appState.isArchiveEnabled {
          Text("braucht den verlauf: er ist gerade aus.")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
        }

        // 4. Optional details
        InfoDisclosure("was memory macht") {
          VStack(alignment: .leading, spacing: 5) {
            Text(
              "wörter lernen: sucht im verlauf nach wiederkehrenden namen und fachbegriffen. "
                + "namen/fremdwörter werden nach zwei vorkommen übernommen, fachbegriffe nach drei."
            )
            Text(
              "schreibbeispiele (E-Mail-Memory): speichert fertige, von rede erzeugte texte aus den "
                + "umschreib-modi — nicht nur E-Mail, auch Prompt und Social — lokal mit embeddings "
                + "(höchstens 30 tage, 300 beispiele). beim nächsten umschreiben findet es ähnliche "
                + "frühere beispiele als hintergrund, in jeder app. bei prompt- und code-zielen kommen nur "
                + "beispiele aus dem Prompt-modus infrage, und gespeicherte mail-threads fließen nur bei "
                + "e-mail-zielen ein."
            )
            Text(
              "lernen aus korrekturen: liest nach dem einfügen optional nochmal den feldinhalt, um "
                + "deine manuellen korrekturen als vorschläge zu erkennen."
            )
            Text(
              "memory aus stoppt nur das lernen aus dem verlauf und die suche nach früheren "
                + "schreibbeispielen. bereits gelernte begriffe bleiben als wörter aktiv und werden weiter "
                + "zum erkennen, schreiben und korrigieren genutzt."
            )
            Text(
              "Apple Mail und der dauerhafte mail-verlauf haben eigene schalter und einen eigenen "
                + "speicher. memory ein- oder auszuschalten ändert an diesen beiden schaltern nichts."
            )
          }
        }

        emailMemoryStatusRow

        learningToggle

        // 5. Destructive buttons stacked vertically — reduces mis-tap risk
        clearMemoryControls
      }
    }
  }

  // MARK: - Learning switch with its dependency

  private var learningToggle: some View {
    VStack(alignment: .leading, spacing: 3) {
      Toggle(isOn: $appState.isImprovementDetectionEnabled) {
        Label("aus korrekturen lernen", systemImage: "wand.and.stars")
          .labelStyle(QuietToggleLabelStyle())
      }
      .toggleStyle(.switch)
      .controlSize(.small)

      if !appState.isArchiveEnabled {
        // The getter is effective (needs the verlauf); switching it on turns the verlauf on too.
        Text(
          appState.appSettings.improvementDetectionEnabled
            ? MemoryPrivacyCopy.learningPausedNote : MemoryPrivacyCopy.learningNeedsArchive
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  // MARK: - Suggestions nudge

  @ViewBuilder
  private var improvementSuggestionsNudge: some View {
    let count = appState.improvementSuggestions.count
    if count > 0 {
      Button(action: onShowSuggestions) {
        HStack(spacing: 8) {
          Text("\(count)")
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(.blue)
            .frame(minWidth: 20)
          VStack(alignment: .leading, spacing: 1) {
            Text(count == 1 ? "neuer lern-vorschlag" : "\(count) neue lern-vorschläge")
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(.primary)
            Text("im lern-protokoll ansehen →")
              .font(.system(size: 10.5))
              .foregroundStyle(.blue)
          }
          Spacer(minLength: 0)
          Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Flat tint — nested inside the memory card, so no glass layer (DESIGN.md).
        .tintBanner(.blue)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(
        count == 1
          ? "1 neuer lern-vorschlag — im lern-protokoll ansehen"
          : "\(count) neue lern-vorschläge — im lern-protokoll ansehen"
      )
    }
  }

  // MARK: - E-Mail-Memory status

  /// Same row language as the models hub: the schreibbeispiele engine as a flat token row. The
  /// embedding model itself is managed in its own card below.
  private var emailMemoryStatusRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Text("schreibbeispiele (E-Mail-Memory)")
          .font(.system(size: 11.5, weight: .semibold))
        RedeStatusPill(state: emailMemoryPillState, label: appState.semanticEmailMemoryStatusLabel)
        Spacer(minLength: 0)
      }
      embeddingProgress
    }
    .padding(8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tokenCard(cornerRadius: 8)
  }

  @ViewBuilder
  private var embeddingProgress: some View {
    let modelID = appState.selectedEmbeddingModelName
    if let pull = appState.localModelManager.llamaCppDownloads[modelID] {
      VStack(alignment: .leading, spacing: 4) {
        ProgressView(value: pull.fraction)
        Text(pull.statusText)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
      }
    } else if let error = appState.localModelManager.lastError,
      appState.appSettings.semanticEmailMemoryEnabled {
      Text(error)
        .font(.system(size: 10.5))
        .foregroundStyle(.red)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var emailMemoryPillState: RedeStatusPill.State {
    // Off, or paused while the verlauf is off: neither reads as ready.
    if !appState.appSettings.semanticEmailMemoryEnabled { return .muted }
    if !appState.isArchiveEnabled { return .muted }
    if appState.semanticEmailMemoryIsReady { return .ready }
    if appState.semanticEmailEmbeddingIsPreparing { return .download }
    return .warning
  }

  private var memoryPillState: RedeStatusPill.State {
    if !appState.isUnifiedMemoryEnabled || !appState.isArchiveEnabled { return .muted }
    if appState.semanticEmailEmbeddingIsPreparing { return .download }
    if appState.appSettings.semanticEmailMemoryEnabled, !appState.semanticEmailEmbeddingIsReady {
      return .warning
    }
    return .ready
  }

  // MARK: - Clear

  private var clearMemoryControls: some View {
    VStack(alignment: .leading, spacing: 6) {
      DestructiveClearButton(
        "memory löschen",
        message:
          "alle automatisch gelernten begriffe werden entfernt. verlauf, schreibbeispiele und Mail "
            + "bleiben unberührt. das lässt sich nicht rückgängig machen."
      ) {
        appState.clearMemory()
      }
      DestructiveClearButton(
        "schreibbeispiele löschen",
        message:
          "alle gespeicherten schreibbeispiele (E-Mail-Memory) werden entfernt. verlauf, gelernte "
            + "begriffe und Mail bleiben unberührt. das lässt sich nicht rückgängig machen."
      ) {
        appState.clearEmailSemanticMemory()
      }
    }
  }
}
