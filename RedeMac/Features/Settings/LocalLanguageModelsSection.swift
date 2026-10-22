import SwiftUI

/// The `sprachmodell` card of the models hub (local path only): the llama.cpp GGUF models that
/// rewrite text on this Mac. Order, top to bottom: the recommendation (only with a recorded basis),
/// what is installed (always visible, never in a disclosure), the current generations, older
/// generations and models too large for this Mac (both collapsed), then the Hugging Face feed and a
/// custom URL. Grouping comes from `LocalModelCatalogPresentation` and ignores the legacy quality
/// rank; installed models keep the manager's order and stay deletable. Nothing here selects a model
/// on its own — the only writers are the explicit `nutzen` / `nicht nutzen` taps.
struct LocalLanguageModelsSection: View {
  @Bindable var appState: AppState
  @Bindable var manager: LocalModelManager

  @State private var customURL = ""

  private typealias Presentation = LocalModelCatalogPresentation

  private var installedIDs: Set<String> { Set(manager.llamaCppInstalled.map(\.id)) }

  private var groups: Presentation.Groups {
    Presentation.groups(installedIDs: installedIDs, system: manager.system)
  }

  var body: some View {
    SettingsSection(
      "sprachmodell",
      icon: "text.bubble",
      caption: "formuliert texte lokal um — nur aktiv, wenn verarbeitung auf lokal steht.",
      trailing: { ModelsStatusPills.languageModel(appState) }
    ) {
      if let recommendation = Presentation.recommendation(
        system: manager.system, installedIDs: installedIDs) {
        recommendationCard(recommendation)
      }

      installedList

      if !groups.current.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          SectionLabel(text: "aktuelle generation", icon: "arrow.down.circle")
          ForEach(groups.current) { availableRow($0) }
        }
      }

      if !groups.older.isEmpty {
        CollapsibleGroup("ältere generationen", count: groups.older.count) {
          VStack(spacing: 8) { ForEach(groups.older) { availableRow($0) } }
        }
      }

      if !groups.tooLarge.isEmpty {
        CollapsibleGroup("zu groß für diesen Mac", count: groups.tooLarge.count) {
          VStack(spacing: 8) { ForEach(groups.tooLarge) { availableRow($0) } }
        }
      }

      CollapsibleGroup("aus dem Hugging-Face-Katalog") { huggingFaceFeed }
      CollapsibleGroup("eigenes modell per URL") { customModelField }
    }
  }

  // MARK: - Installed

  @ViewBuilder
  private var installedList: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionLabel(text: "geladen (\(manager.llamaCppInstalled.count))", icon: "internaldrive")
      if manager.llamaCppInstalled.isEmpty {
        Text("noch kein sprachmodell auf diesem Mac — lade eins aus der liste darunter.")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        ForEach(manager.llamaCppInstalled) { installedRow($0) }
        InfoDisclosure("was heißt „nicht nutzen“?") {
          Text(
            "„nicht nutzen“ löscht kein modell. solange danach keins gewählt ist, kann rede in "
              + "„lokal · sicher“ beim start, im tab modelle oder beim bearbeiten eines modus wieder "
              + "das erste geladene modell wählen. mit dem mülleimer-symbol löschst du die datei "
              + "sofort und endgültig."
          )
        }
      }
    }
  }

  private func installedRow(_ model: LlamaCppModelCatalog.Model) -> some View {
    let active = isActive(model)
    return ModelManagementRow(
      title: model.displayName,
      marker: active ? .active : .installed,
      stateText: "geladen · \(Presentation.sizeText(forBytes: model.sizeBytes))",
      facts: Presentation.facts(for: model),
      dateLine: Presentation.sourceLine(for: model),
      fitLine: Presentation.fitLine(for: model, system: manager.system),
      fit: Presentation.fit(for: model, system: manager.system),
      verification: Presentation.verificationPill(for: model),
      rewriteCasesLine: Presentation.rewriteCasesLine(for: model),
      tokenBudgetLine: Presentation.tokenBudgetLine(for: model, system: manager.system),
      use: active ? nil : { select(model) },
      stopUsing: active ? { appState.appSettings.selectedLocalLLM = LocalLLMSelection() } : nil,
      // „neu prüfen“ is the existing disk re-check, not a new download.
      recheck: { Task { await manager.refresh() } },
      deletion: ModelManagementRow.Deletion(
        displayName: model.displayName,
        freedSizeText: SystemCapabilities.formatGB(model.downloadGB),
        perform: {
          if isActive(model) { appState.appSettings.selectedLocalLLM = LocalLLMSelection() }
          manager.deleteLlamaCpp(model)
        })
    )
  }

  // MARK: - Available

  private func availableRow(_ model: LlamaCppModelCatalog.Model) -> some View {
    let downloading = manager.isDownloadingLlamaCpp(model.id)
    let state = manager.llamaCppDownloads[model.id]
    return ModelManagementRow(
      title: model.displayName,
      marker: .available,
      stateText: "nicht geladen · \(Presentation.sizeText(forBytes: model.sizeBytes))",
      facts: Presentation.facts(for: model),
      dateLine: Presentation.sourceLine(for: model),
      fitLine: Presentation.fitLine(for: model, system: manager.system),
      fit: Presentation.fit(for: model, system: manager.system),
      verification: Presentation.verificationPill(for: model),
      rewriteCasesLine: Presentation.rewriteCasesLine(for: model),
      tokenBudgetLine: Presentation.tokenBudgetLine(for: model, system: manager.system),
      progress: state.map { ModelManagementRow.Progress(fraction: $0.fraction, text: $0.statusText) },
      loadDisabledReason: Presentation.loadDisabledReason(for: model, system: manager.system),
      load: downloading ? nil : { manager.downloadLlamaCpp(model) },
      cancel: downloading ? { manager.cancelLlamaCppDownload(model.id) } : nil
    )
  }

  // MARK: - Recommendation

  /// Renders only with a recorded basis (`Recommendation.basis` is never empty): without accepted
  /// evidence for an exact artifact there is no recommendation card at all.
  private func recommendationCard(_ recommendation: Presentation.Recommendation) -> some View {
    let model = recommendation.model
    let downloading = manager.isDownloadingLlamaCpp(model.id)
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Image(systemName: "sparkles")
          .font(.system(size: 11, weight: .semibold))
          .accessibilityHidden(true)
        Text("empfohlen für deinen Mac")
          .font(.system(size: 11.5, weight: .semibold))
      }
      .foregroundStyle(RedeBrand.violet)

      Text(model.displayName)
        .font(.system(size: 13, weight: .semibold))
      Text("grundlage: \(recommendation.basis)")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      Text(Presentation.fitLine(for: model, system: manager.system))
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

      HStack(spacing: 8) {
        Text("\(Presentation.sizeText(forBytes: model.sizeBytes)) download")
          .font(.system(size: 10.5, weight: .medium))
          .foregroundStyle(.secondary)
        Spacer(minLength: 8)
        if downloading {
          Text("lädt …")
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.secondary)
        } else {
          Button {
            manager.downloadLlamaCpp(model)
          } label: {
            Label("laden", systemImage: "arrow.down.circle.fill")
          }
          .buttonStyle(PopoverActionButtonStyle(.primary))
          .disabled(Presentation.loadDisabledReason(for: model, system: manager.system) != nil)
          .accessibilityLabel("\(model.displayName) laden")
        }
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tintBanner(RedeBrand.violet)
  }

  // MARK: - Hugging Face feed

  private var feedModels: [LlamaCppModelCatalog.Model] {
    // Hide models that can't run on this Mac (too large) and ones already installed.
    manager.huggingFaceModels.filter {
      !manager.isLlamaCppInstalled($0.id)
        && manager.system.fit(forRuntimeRAMGB: $0.estimatedRuntimeRAMGB) != .tooLarge
    }
  }

  @ViewBuilder
  private var huggingFaceFeed: some View {
    let models = feedModels
    let snapshot = HuggingFaceFeedSnapshot(manager: manager, visibleModelCount: models.count)
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Text(HuggingFaceFeedPresentation.scopeLine)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 4)
        if manager.isFetchingHuggingFace {
          ProgressView().controlSize(.small)
        } else {
          Button {
            Task { await manager.fetchHuggingFaceModels() }
          } label: {
            Image(systemName: "arrow.clockwise")
          }
          .buttonStyle(PopoverIconButtonStyle(.quiet))
          .help("katalog neu laden")
          .accessibilityLabel("Hugging-Face-Katalog neu laden")
        }
      }

      if let message = HuggingFaceFeedPresentation.message(for: snapshot) {
        Text(message)
          .font(.system(size: 10.5))
          .foregroundStyle(isFailure(snapshot) ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
          .fixedSize(horizontal: false, vertical: true)
      }
      if let checked = HuggingFaceFeedPresentation.checkedLine(for: snapshot) {
        Text(checked)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
      }

      ForEach(models) { availableRow($0) }
    }
    .task { await manager.fetchHuggingFaceModelsIfNeeded() }
  }

  private func isFailure(_ snapshot: HuggingFaceFeedSnapshot) -> Bool {
    if case .failed = HuggingFaceFeedPresentation.state(for: snapshot) { return true }
    return false
  }

  // MARK: - Custom URL

  /// Manually add any GGUF model by direct URL and download it straight away.
  private var customModelField: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        TextField("https://…/modell.gguf", text: $customURL)
          .textFieldStyle(.roundedBorder)
          .font(.system(size: 11.5))
          .onSubmit(loadCustomURL)
          .accessibilityLabel("adresse einer .gguf-datei")
        Button(action: loadCustomURL) {
          Label("laden", systemImage: "arrow.down.circle.fill")
        }
        .buttonStyle(PopoverActionButtonStyle(.primary))
        .disabled(customURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      Text("direkter link zu einer .gguf-datei (z. B. von Hugging Face). ohne prüfsumme.")
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func loadCustomURL() {
    let url = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !url.isEmpty else { return }
    manager.downloadCustomLlamaCpp(urlString: url)
    customURL = ""
  }

  // MARK: - Active selection

  private func isActive(_ model: LlamaCppModelCatalog.Model) -> Bool {
    appState.appSettings.selectedLocalLLM
      == LocalLLMSelection(runtime: .llamaCpp, modelID: model.id)
  }

  private func select(_ model: LlamaCppModelCatalog.Model) {
    appState.appSettings.selectedLocalLLM = LocalLLMSelection(
      runtime: .llamaCpp, modelID: model.id)
  }
}
