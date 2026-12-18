import SwiftUI

struct WordsView: View {
    @Bindable var library: WritingLibrary
    @State private var term = ""
    @State private var from = ""
    @State private var replacementText = ""
    @State private var wholeWord = true

    var body: some View {
        Form {
            Section("dein name") {
                TextField("name beim umschreiben", text: $library.preferences.name)
                    .textContentType(.name)
            }
            Section {
                HStack {
                    TextField("begriff", text: $term).autocorrectionDisabled().onSubmit(addTerm)
                    Button("hinzufügen", systemImage: "plus.circle.fill", action: addTerm)
                        .labelStyle(.iconOnly).disabled(!validTerm)
                }
                ForEach(library.preferences.keyboard.terms, id: \.self) { word in Text(word) }
                    .onDelete { library.preferences.keyboard.terms.remove(atOffsets: $0) }
            } header: { Text("begriffe · \(library.preferences.keyboard.terms.count)/30") }
            footer: { Text("namen und fachwörter helfen beim diktieren und erscheinen in den wortvorschlägen.") }
            Section("ersetzungen") {
                TextField("gesprochen", text: $from).autocorrectionDisabled()
                TextField("geschrieben", text: $replacementText).autocorrectionDisabled()
                Toggle("nur ganze wörter", isOn: $wholeWord)
                Button("ersetzung hinzufügen") {
                    let replacement = DictationReplacement(from: from, to: replacementText, wholeWord: wholeWord)
                    library.preferences.dictionary.replacements.append(replacement)
                    from = ""
                    replacementText = ""
                }.disabled(from.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || replacementText.isEmpty)
                ForEach(library.preferences.dictionary.replacements) { rule in
                    LabeledContent(rule.from, value: rule.to)
                }.onDelete { library.preferences.dictionary.replacements.remove(atOffsets: $0) }
            }
        }.redeSheet().navigationTitle("wörter")
    }

    private var cleaned: String { term.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var validTerm: Bool {
        !cleaned.isEmpty && cleaned.count < 90 && library.preferences.keyboard.terms.count < 30 &&
            !library.preferences.keyboard.terms.contains(cleaned)
    }

    private func addTerm() {
        guard validTerm else { return }
        library.preferences.keyboard.terms.append(cleaned)
        term = ""
    }
}

struct HistoryView: View {
    let studio: Studio
    @State private var filter = ""
    @Environment(\.dismiss) private var dismiss
    private var matches: [Entry] {
        studio.library.history.filter { filter.isEmpty || $0.text.localizedCaseInsensitiveContains(filter) }
    }

    var body: some View {
        List {
            ForEach(matches) { entry in
                Button {
                    studio.pad.dictate(entry.text)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(entry.mode.rawValue)
                            Spacer()
                            Text(entry.created, format: .dateTime.day().month().hour().minute())
                        }.font(.caption).foregroundStyle(.secondary)
                        Text(entry.text).lineLimit(4).foregroundStyle(.primary)
                    }.padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .accessibilityHint("am cursor einfügen")
                .swipeActions {
                    Button("entfernen", role: .destructive) { studio.library.forget(entry.id) }
                    Button("kopieren") { studio.copy(entry.text) }.tint(Ink.violet)
                }
            }
        }
        .overlay {
            if studio.library.history.isEmpty {
                ContentUnavailableView("noch keine texte", systemImage: "clock.arrow.circlepath",
                    description: Text("sichere texte im editor oder aktiviere den verlauf unter gedächtnis."))
            } else if matches.isEmpty { ContentUnavailableView.search(text: filter) }
        }
        .redeSheet()
        .searchable(text: $filter, prompt: "texte suchen")
        .navigationTitle("verlauf")
    }
}

struct RewritePreview: View {
    let studio: Studio
    let result: Proposal
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let note = result.note { Text(note).font(.footnote) }
                ForEach(Array(result.choices.enumerated()), id: \.offset) { index, text in
                    Section(result.choices.count > 1 ? "variante \(index + 1)" : "vorschlag") {
                        Text(text).textSelection(.enabled)
                        HStack {
                            Button("übernehmen") { studio.apply(text, from: result) }
                                .buttonStyle(.glassProminent)
                            Spacer()
                            Button("kopieren") { studio.copy(text); dismiss() }.buttonStyle(.borderless)
                        }
                    }
                }
                if result.request.dictated {
                    Section("original") {
                        Text(result.request.input).textSelection(.enabled)
                        Button("original einfügen") { studio.apply(result.request.input, from: result) }
                            .buttonStyle(.glass)
                    }
                }
            }
            .redeSheet()
            .navigationTitle(result.request.mode.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("abbrechen") { dismiss() }
            } }
        }.fontDesign(.rounded).tint(Ink.violet)
    }
}
