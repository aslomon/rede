import SwiftUI

/// The embedding model card of the `gedächtnis` facet. The embedding model is auxiliary Memory
/// behaviour (semantic writing examples), NOT part of the provider choice: it is loaded once, runs
/// locally on both processing paths and is never offered as a dictation or rewrite model. Its row is
/// the same `ModelManagementRow` as every other model, minus `nutzen` — nothing chooses it.
struct EmbeddingModelSection: View {
  @Bindable var appState: AppState
  @Bindable var manager: LocalModelManager

  private typealias Presentation = LocalModelCatalogPresentation

  private var model: LlamaCppModelCatalog.Model { LlamaCppModelCatalog.defaultEmbeddingModel }

  var body: some View {
    SettingsSection(
      "embedding-modell",
      icon: "point.3.connected.trianglepath.dotted",
      caption: "gehört zum memory, nicht zur verarbeitung: es findet lokal ähnliche frühere "
        + "schreibbeispiele. einmal geladen (ohne deine inhalte), läuft es auf diesem Mac — "
        + "auch bei „online · OpenAI“. es wird nie als diktat- oder umschreib-modell angeboten."
    ) {
      row
      if let error = manager.lastError {
        Text(error)
          .font(.system(size: 10.5))
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private var row: some View {
    let installed = manager.isLlamaCppEmbeddingInstalled(model.id)
    let downloading = manager.isDownloadingLlamaCpp(model.id)
    let state = manager.llamaCppDownloads[model.id]
    let size = Presentation.sizeText(forBytes: model.sizeBytes)
    return ModelManagementRow(
      title: model.displayName,
      marker: installed ? (appState.appSettings.semanticEmailMemoryEnabled ? .active : .installed)
        : .available,
      stateText: installed ? "geladen · \(size)" : "nicht geladen · \(size)",
      facts: Presentation.facts(for: model),
      dateLine: Presentation.sourceLine(for: model),
      fitLine: Presentation.fitLine(for: model, system: manager.system),
      fit: Presentation.fit(for: model, system: manager.system),
      progress: state.map { ModelManagementRow.Progress(fraction: $0.fraction, text: $0.statusText) },
      loadDisabledReason: Presentation.loadDisabledReason(for: model, system: manager.system),
      load: installed || downloading ? nil : { manager.downloadLlamaCpp(model) },
      cancel: downloading ? { manager.cancelLlamaCppDownload(model.id) } : nil,
      // „neu prüfen“ is the existing disk re-check, not a new download.
      recheck: installed ? { Task { await manager.refresh() } } : nil,
      deletion: installed
        ? ModelManagementRow.Deletion(
          displayName: model.displayName, freedSizeText: size,
          message: "löscht die datei sofort und endgültig, nicht in den papierkorb. ohne das modell "
            + "kann rede schreibbeispiele nicht einordnen oder suchen, bis du es wieder lädst "
            + "(~\(size), ohne deine inhalte).",
          perform: { manager.deleteLlamaCpp(model) }) : nil
    )
  }
}
