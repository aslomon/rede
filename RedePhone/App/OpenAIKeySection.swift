import SwiftUI

/// Keychain-only storage for the optional OpenAI key. The field is always visible, the stored
/// value is never read back into the UI. Replacing it always revokes the existing grant.
struct OpenAIKeySection: View {
  let library: WritingLibrary
  @FocusState private var enteringKey: Bool
  @State private var key = ""
  @State private var configured = false
  @State private var notice = ""
  @State private var confirmingDelete = false

  private var trimmedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    Section {
      LabeledContent("status", value: configured ? "im schlüsselbund gesichert" : "kein schlüssel")
      SecureField(
        "API-schlüssel", text: $key,
        prompt: Text(configured ? "neuen schlüssel einfügen" : "schlüssel einfügen")
      )
      .focused($enteringKey)
      .textInputAutocapitalization(.never).autocorrectionDisabled()
      .submitLabel(.done).onSubmit(save)
      .frame(minHeight: 44)
      Button("im schlüsselbund sichern", action: save)
        .buttonStyle(.glassProminent).frame(maxWidth: .infinity)
        .disabled(trimmedKey.isEmpty)
      if configured {
        Button("schlüssel löschen", role: .destructive) { confirmingDelete = true }
          .frame(minHeight: 44)
      }
      if !notice.isEmpty { Text(notice).font(.footnote).accessibilityAddTraits(.updatesFrequently) }
    } header: {
      Text("API-schlüssel")
    } footer: {
      Text("der schlüssel liegt nur im schlüsselbund dieses iPhone und wird nie wieder angezeigt.")
    }
    .onAppear { configured = KeychainService.isConfigured }
    .onChange(of: library.cloudID) { notice = "" }
    .onDisappear { key = "" }
    .confirmationDialog(
      "schlüssel löschen?", isPresented: $confirmingDelete, titleVisibility: .visible
    ) {
      Button("schlüssel löschen", role: .destructive, action: delete)
    } message: {
      Text("OpenAI lässt sich danach erst mit einem neuen schlüssel nutzen.")
    }
  }

  private func save() {
    guard !trimmedKey.isEmpty, library.deactivateOpenAI() else { return }
    do {
      try KeychainService.save(key: .openAIAPIKey, value: trimmedKey)
      configured = KeychainService.isConfigured
      key = ""
      enteringKey = false
      notice = configured ? "gesichert · OpenAI oben einschalten" : "speichern fehlgeschlagen"
    } catch { notice = "schlüssel konnte nicht gespeichert werden." }
  }

  private func delete() {
    guard library.deactivateOpenAI() else { return }
    KeychainService.delete(key: .openAIAPIKey)
    configured = KeychainService.isConfigured
    notice = configured ? "entfernen fehlgeschlagen" : "gelöscht"
  }
}
