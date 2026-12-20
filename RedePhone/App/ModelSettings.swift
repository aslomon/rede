import SwiftUI

extension WritingPreferences {
  /// One-line description of what rewrites text right now, using real registry names only.
  var rewriteSummary: String {
    online
      ? "OpenAI · \(RewriteModelRegistry.option(for: model).label)" : "lokal · Apple Intelligence"
  }
}

/// Model page: what runs on the iPhone, what the optional OpenAI API does, and where the key lives.
struct ModelSettings: View {
  @Bindable var library: WritingLibrary
  @State private var confirm = false
  @State private var missingKey = false

  var body: some View {
    Form {
      activeSection
      OpenAIKeySection(library: library)
      openAISection
      deviceSection
    }
    .redeSheet().navigationTitle("modell")
    .scrollDismissesKeyboard(.interactively)
    .alert("sichere zuerst deinen API-schlüssel", isPresented: $missingKey) {}
    .confirmationDialog("OpenAI für app und tastatur einschalten?", isPresented: $confirm, titleVisibility: .visible) {
      Button("OpenAI einschalten", action: library.activateOpenAI)
      Button("abbrechen", role: .cancel) {}
    } message: {
      Text("""
      bei jedem diktat sendet rede audio, abschrift, feldtyp und modusanweisung an OpenAI. \
      wenn du den vorlauf einschaltest, gehören bis zu zwei sekunden vor dem loslassen dazu. \
      in der app können name und stilhinweise dazukommen. dein schlüssel wird im gemeinsamen schlüsselbund \
      freigegeben. es können API-kosten entstehen, auch wenn du abbrichst. mit „lokal“ beendest du die freigabe.
      """)
    }
  }

  // MARK: - Active choice

  /// Choosing OpenAI here is the only switch that allows network requests. Saving a key,
  /// changing the model or the effort never flips it.
  private var activeSection: some View {
    Section {
      Picker("app und tastatur", selection: Binding(get: { library.preferences.online }, set: { enabled in
        if !enabled {
          library.deactivateOpenAI()
        } else if KeychainService.isConfigured {
          confirm = true
        } else { missingKey = true }
      })) {
        Text("lokal").tag(false)
        Text("OpenAI").tag(true)
      }.pickerStyle(.segmented)
      LabeledContent("aktiv", value: library.preferences.rewriteSummary)
    } footer: {
      Text(library.preferences.online
        ? "OpenAI gilt für jedes neue diktat. mit „lokal“ schaltest du es auch in der tastatur aus."
        : "audio und text bleiben auf dem iPhone. das sichern eines schlüssels allein aktiviert OpenAI nicht.")
    }
  }

  // MARK: - Local

  private var deviceSection: some View {
    Section {
      Picker("diktat · Apple Speech", selection: $library.preferences.keyboard.language) {
        Text("Deutsch").tag("de-DE")
        Text("Deutsch · Österreich").tag("de-AT")
        Text("Deutsch · Schweiz").tag("de-CH")
        Text("English · US").tag("en-US")
      }
      LabeledContent("umschreiben", value: "Apple Intelligence")
      LabeledContent("status", value: RewriteService.availability)
    } header: {
      Text("auf diesem iPhone")
    } footer: {
      Text(
        """
        im lokalen modus nutzt rede Apple Intelligence, wenn verfügbar. sonst helfen lokale regeln. \
        die spracherkennung braucht lokale sprachdaten. audio bleibt auf dem iPhone.
        """
      )
    }
  }

  // MARK: - OpenAI

  private var openAISection: some View {
    Section {
      LabeledContent("live-diktat", value: "GPT Live Transcribe")
      LabeledContent("audiodateien", value: "GPT Transcribe")
      LabeledContent("automatische wahl", value: "Decisions · GPT-6 Luna")
      Picker("schreiben", selection: $library.preferences.model) {
        ForEach(modelOptions) { Text($0.menuLabel).tag($0.id) }
      }.onChange(of: library.preferences.model) { library.preferences.effort = nil }
      Picker("denkaufwand", selection: $library.preferences.effort) {
        Text("standard").tag(RewriteReasoningEffort?.none)
        ForEach(RewriteModelRegistry.selectableEfforts(for: library.preferences.model), id: \.self) {
          Text($0.rawValue).tag(Optional($0))
        }
      }
    } header: {
      Text("OpenAI · optional")
    } footer: {
      Text(
        """
        erst wenn du fertig gesprochen hast, wählt rede den modus. \
        die tastatur sendet keine bildschirminhalte oder umgebenden texte für die entscheidung.
        """
      )
    }
  }

  /// Registry models, plus the stored choice when it is no longer curated (shown under its real id).
  private var modelOptions: [RewriteModelOption] {
    let stored = library.preferences.model
    guard !RewriteModelRegistry.curated.contains(where: { $0.id == stored }) else {
      return RewriteModelRegistry.curated
    }
    return RewriteModelRegistry.curated + [RewriteModelRegistry.option(for: stored)]
  }
}
