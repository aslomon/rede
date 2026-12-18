import SwiftUI

struct SettingsSheet: View {
    let studio: Studio
    let panel: Desk.Panel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch panel {
                case .settings: preferences
                case .history: HistoryView(studio: studio)
                case .keyboard: KeyboardSettings(library: studio.library)
                }
            }
            .navigationBarTitleDisplayMode(.large)
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button("fertig", systemImage: "checkmark") { dismiss() }
                    .labelStyle(.iconOnly)
            } }
        }
        .fontDesign(.rounded).tint(Ink.violet)
    }

    private var preferences: some View {
        List {
            Section {
                NavigationLink { KeyboardSettings(library: studio.library) } label: {
                    Label("tastatur & einrichtung", systemImage: "keyboard")
                }
                NavigationLink { ModeSettings(library: studio.library) } label: {
                    Label("modi", systemImage: "rectangle.stack")
                }
                NavigationLink { ModelSettings(library: studio.library) } label: {
                    Label("modelle", systemImage: "shippingbox")
                }
                NavigationLink { WordsView(library: studio.library) } label: {
                    Label("wörter & ersetzungen", systemImage: "character.book.closed")
                }
                NavigationLink { MemorySettings(library: studio.library) } label: {
                    Label("gedächtnis & privatsphäre", systemImage: "brain")
                }
            }
            Section("kurzbefehle") {
                Text("lege „Diktat“ oder „Tastatur bereit“ in Kurzbefehle auf die aktionstaste deines iPhone.")
                Text(
                    """
                    in rede kannst du sofort tippen. zum umschalten auf die iOS-tastatur tippst du auf \
                    den globus.
                    """
                )
            }.font(.subheadline)
        }.redeSheet().navigationTitle("einstellungen")
    }
}

struct KeyboardSettings: View {
    @Bindable var library: WritingLibrary
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section("tastengröße") {
                Picker("höhe", selection: $library.preferences.keyboard.size) {
                    ForEach(KeySize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                Picker("anordnung", selection: $library.preferences.keyboard.layout) {
                    ForEach(ThumbLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("wortvorschläge", isOn: $library.preferences.keyboard.suggestions)
                Toggle("groß am satzanfang", isOn: $library.preferences.keyboard.capitals)
                Toggle("zweimal leer für punkt", isOn: $library.preferences.keyboard.doubleSpace)
                Toggle("haptik", isOn: $library.preferences.keyboard.feedback)
            }
            Section("in anderen apps") {
                Text(
                    """
                    1. öffne Einstellungen › Allgemein › Tastatur › Tastaturen › Tastatur hinzufügen und \
                    wähle rede.
                    """
                )
                Text("2. halte den globus gedrückt und wähle rede. tippen geht ohne vollzugriff.")
                Text("3. vollzugriff für diktat erlauben. in rede „für andere apps“ starten und zurückwechseln.")
                Button("iOS-einstellungen öffnen", systemImage: "gearshape") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }.font(.subheadline)
            Section {
                Picker("bereitschaft", selection: $library.preferences.readinessMinutes) {
                    ForEach([1, 3, 5, 10, 15], id: \.self) { Text("\($0) min").tag($0) }
                }
            } footer: {
                Text(
                    """
                    das mikrofon bleibt in dieser zeit aktiv. rede verwirft ton bis zum start eines \
                    diktats. du kannst in rede jederzeit stoppen. in passwortfeldern und manchen apps \
                    erscheint die systemtastatur.
                    """
                )
            }
            Section("text bearbeiten") {
                Text("markiere text oder setze den cursor ans absatzende. tippe auf verbessern oder umformulieren.")
                Text("rede zeigt dir den vorschlag vor dem ersetzen. beide werkzeuge arbeiten auf dem iPhone.")
                Text("ohne Apple Intelligence sind nur einfache korrekturen und einzelne umformulierungen möglich.")
            }.font(.subheadline)
            Section("gesten") {
                Label("mikrofon halten und zum einfügen loslassen", systemImage: "hand.tap")
                Label("zum freihändigen diktieren antippen oder nach rechts ziehen", systemImage: "lock")
                Label("nach links ziehen zum abbrechen und tippen", systemImage: "keyboard")
                Label("beim tippen die welle für ein kurzes diktat halten", systemImage: "waveform")
                Label("leertaste ziehen, um den cursor zu bewegen", systemImage: "arrow.left.and.right")
                Label("löschen halten oder nach links wischen", systemImage: "delete.left")
                Label("umschalt zweimal tippen für großbuchstaben", systemImage: "capslock")
            }.font(.subheadline)
        }.redeSheet().navigationTitle("tastatur")
    }
}

private struct ModeSettings: View {
    @Bindable var library: WritingLibrary

    var body: some View {
        Form {
            Section {
                Toggle("zwei varianten zeigen", isOn: $library.preferences.variants)
            } footer: {
                Text(
                    """
                    jede variante ist ein eigener modellaufruf. dein entwurf bleibt bis zur auswahl \
                    unverändert.
                    """
                )
            }
            Section("anweisungen") {
                ForEach(WritingMode.allCases.filter { $0 != .dictation }) { mode in
                    NavigationLink {
                        Form {
                            TextField("anweisung", text: instruction(mode), axis: .vertical)
                                .lineLimit(4...15)
                            Button("standard verwenden") {
                                library.preferences.instructions[mode.rawValue] = nil
                            }
                        }.redeSheet().navigationTitle(mode.rawValue)
                    } label: { Label(mode.rawValue, systemImage: mode.symbol) }
                }
            }
        }.redeSheet().navigationTitle("modi")
    }

    private func instruction(_ mode: WritingMode) -> Binding<String> {
        Binding(get: { library.preferences.instruction(for: mode) },
                set: { library.preferences.instructions[mode.rawValue] = $0 })
    }
}

private struct ModelSettings: View {
    @Bindable var library: WritingLibrary
    @State private var key = ""
    @State private var configured = KeychainService.isConfigured
    @State private var notice = ""

    var body: some View {
        Form {
            Section {
                Picker("sprache", selection: $library.preferences.keyboard.language) {
                    Text("Deutsch").tag("de-DE")
                    Text("Deutsch · Österreich").tag("de-AT")
                    Text("Deutsch · Schweiz").tag("de-CH")
                    Text("English · US").tag("en-US")
                }
            } header: { Text("diktat · Apple Speech") } footer: {
                Text("die spracherkennung braucht lokale sprachdaten. änderungen gelten ab dem nächsten diktat.")
            }
            Section("umschreiben") {
                Picker("modell", selection: $library.preferences.online) {
                    Text("lokal").tag(false)
                    Text("OpenAI").tag(true)
                }.pickerStyle(.segmented)
                if library.preferences.online { cloud } else {
                    LabeledContent("Apple Intelligence", value: RewriteService.availability)
                }
            }
        }.redeSheet().navigationTitle("modelle")
    }

    @ViewBuilder private var cloud: some View {
        Text(
            """
            rede fragt vor jedem senden. OpenAI erhält text, anweisung, name und ggf. \
            stilhinweise. API-kosten möglich. audio bleibt lokal.
            """
        )
            .font(.footnote).foregroundStyle(.secondary)
        Picker("modell", selection: $library.preferences.model) {
            ForEach(RewriteModelRegistry.curated) { Text($0.label).tag($0.id) }
        }.onChange(of: library.preferences.model) { library.preferences.effort = nil }
        Picker("denkaufwand", selection: $library.preferences.effort) {
            Text("standard").tag(RewriteReasoningEffort?.none)
            ForEach(RewriteModelRegistry.selectableEfforts(for: library.preferences.model), id: \.self) {
                Text($0.rawValue).tag(Optional($0))
            }
        }
        SecureField(configured ? "neuer API-schlüssel" : "API-schlüssel", text: $key)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
        Button("im schlüsselbund sichern") {
            do {
                try KeychainService.save(key: .openAIAPIKey, value: key.trimmingCharacters(in: .whitespacesAndNewlines))
                configured = true
                key = ""
                notice = "gesichert"
            } catch { notice = "schlüssel konnte nicht gespeichert werden." }
        }.disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if configured {
            Button("schlüssel entfernen", role: .destructive) {
                KeychainService.delete(key: .openAIAPIKey)
                configured = KeychainService.isConfigured
                notice = configured ? "entfernen fehlgeschlagen" : "entfernt"
            }
        }
        if !notice.isEmpty { Text(notice).font(.footnote) }
    }
}

private struct MemorySettings: View {
    @Bindable var library: WritingLibrary
    @State private var confirm = false

    var body: some View {
        Form {
            Section {
                Toggle("verlauf automatisch speichern", isOn: $library.preferences.rememberHistory)
                Button("verlauf leeren", role: .destructive) { confirm = true }
                    .disabled(library.history.isEmpty)
            } footer: {
                Text(
                    """
                    sichert diktate und übernommene varianten auf diesem iPhone. maximal 300 einträge \
                    für 30 tage, auch bei manuell gesicherten texten. ausschalten behält vorhandene \
                    einträge.
                    """
                )
            }
            Section {
                Toggle("meinen schreibstil nutzen", isOn: $library.preferences.useStyle)
                if library.preferences.useStyle {
                    TextField("z. B. kurz, persönlich, immer per du", text: $library.preferences.style, axis: .vertical)
                        .lineLimit(3...8)
                }
            } footer: {
                Text(
                    """
                    nur diese hinweise fließen beim umschreiben ein. der verlauf wird nie automatisch \
                    mitgesendet.
                    """
                )
            }
            Section("tastatur") {
                Text(
                    """
                    rede verarbeitet wortvorschläge lokal. die tastatur übermittelt keine getippten \
                    texte an rede. diktate aus anderen apps erscheinen nur kurz zur übernahme und landen \
                    nicht im verlauf.
                    """
                )
                    .font(.subheadline)
            }
        }.redeSheet().navigationTitle("gedächtnis")
            .confirmationDialog("verlauf leeren?", isPresented: $confirm, titleVisibility: .visible) {
                Button("verlauf leeren", role: .destructive) { library.forget() }
            }
    }
}
