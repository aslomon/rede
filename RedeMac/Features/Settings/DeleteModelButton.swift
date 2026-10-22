import SwiftUI

/// An icon-only "trash" button that confirms before deleting an installed model. Shared across model
/// types — Whisper, GGUF and Moonshine rows — so the destructive flow stays consistent. The default
/// text describes what Whisper and GGUF removal really does (files deleted at once, not moved to
/// the Trash); Moonshine, which does use the Trash, passes its own `message`.
struct DeleteModelButton: View {
  /// Label shown in the confirmation title (e.g. "Gemma 3 · 12B" or "Whisper Large v3").
  let displayName: String
  /// Already-formatted freed size for the confirmation message (e.g. "2,1 GB" or "598 MB").
  let freedSizeText: String?
  /// Replaces the default consequence text, e.g. when removal only moves the files to the Trash.
  let message: String?
  /// The destructive action to run when the user confirms.
  let onDelete: () -> Void

  @State private var confirming = false

  init(
    displayName: String, freedSizeText: String?, message: String? = nil,
    onDelete: @escaping () -> Void
  ) {
    self.displayName = displayName
    self.freedSizeText = freedSizeText
    self.message = message
    self.onDelete = onDelete
  }

  var body: some View {
    // spec #13: icon-only trash button (PopoverIconButtonStyle(.danger), 28×28 touch target)
    // spec #13: .accessibilityLabel includes model display name for VoiceOver context
    Button {
      confirming = true
    } label: {
      Image(systemName: "trash")
    }
    .buttonStyle(PopoverIconButtonStyle(.danger))
    .accessibilityLabel("\(displayName) entfernen")
    .confirmationDialog(
      "\(displayName) entfernen?",
      isPresented: $confirming,
      titleVisibility: .visible
    ) {
      Button("entfernen", role: .destructive) { onDelete() }
      Button("abbrechen", role: .cancel) {}
    } message: {
      if let message {
        Text(message)
      } else if let freedSizeText {
        Text(
          "löscht die dateien sofort und endgültig, nicht in den papierkorb. das gibt "
            + "\(freedSizeText) auf der disk frei. du kannst das modell später neu laden.")
      } else {
        Text(
          "löscht die dateien sofort und endgültig, nicht in den papierkorb. "
            + "du kannst das modell später neu laden.")
      }
    }
  }
}
