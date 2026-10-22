import SwiftUI

/// "neu" / "nicht lokal geprüft" / "lädt und läuft" from the model's own metadata. Informational
/// only: nothing downloads until the explicit "laden" button of that row is pressed. File checks are
/// neutral outlined statements, never a green endorsement (DESIGN.md D2: evidence is not a rating).
/// The models hub renders the same statements through `ModelManagementRow`.
struct LocalModelBadgeRow: View {
  let model: LlamaCppModelCatalog.Model

  var body: some View {
    ForEach(LocalModelBadges.badges(for: model), id: \.self) { badge in
      switch badge {
      case .new:
        RedeStatusPill(state: .muted, label: "neu im katalog")
      case .notLocallyVerified:
        RedeStatusPill(state: .muted, label: "nicht lokal geprüft")
      case .locallyVerified(let build, let date):
        NeutralEvidencePill(
          pill: LocalModelCatalogPresentation.VerificationPill(
            label: "lädt und läuft · llama.cpp \(build)",
            help: "genau diese datei lud und lief mit llama.cpp \(build) am "
              + "\(LocalModelCatalogPresentation.germanDate(date)). historischer nachweis — "
              + "keine mindestversion und kein qualitätsurteil."))
      }
    }
  }
}
