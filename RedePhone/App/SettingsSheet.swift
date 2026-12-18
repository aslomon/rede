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
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("fertig", systemImage: "checkmark") { dismiss() }
            .labelStyle(.iconOnly)
        }
      }
    }
    .fontDesign(.rounded).tint(Ink.violet)
  }

  private var preferences: some View {
    List {
      // The model page is the first row so OpenAI and key storage are never buried.
      Section {
        NavigationLink {
          ModelSettings(library: studio.library)
        } label: {
          ModelRowLabel(summary: studio.library.preferences.rewriteSummary)
        }
      }
      Section {
        NavigationLink {
          KeyboardSettings(library: studio.library)
        } label: {
          Label("tastatur & einrichtung", systemImage: "keyboard")
        }
        NavigationLink {
          ModeSettings(library: studio.library)
        } label: {
          Label("modi", systemImage: "rectangle.stack")
        }
        NavigationLink {
          WordsView(library: studio.library)
        } label: {
          Label("wörter & ersetzungen", systemImage: "character.book.closed")
        }
        NavigationLink {
          MemorySettings(library: studio.library)
        } label: {
          Label("gedächtnis & privatsphäre", systemImage: "brain")
        }
      }
      Section("kurzbefehle") {
        Text(
          "lege „Diktat“ oder „Tastatur-Mikrofon“ in Kurzbefehle auf die aktionstaste deines iPhone.")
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

/// First-page row: names the model page and shows what currently rewrites text.
private struct ModelRowLabel: View {
  let summary: String

  var body: some View {
    Label {
      VStack(alignment: .leading, spacing: 2) {
        Text("modell & OpenAI-schlüssel")
        Text(summary).font(.footnote).foregroundStyle(.secondary)
      }
    } icon: {
      Image(systemName: "cpu")
    }
    .accessibilityElement(children: .combine)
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
                    „automatisch“ erkennt e-mail, prompt und social an typischen formulierungen. \
                    im zweifel bleibt der wortlaut erhalten. beim umschreiben zeigt rede bis zu zwei \
                    verschiedene vorschläge. jede variante ist ein eigener modellaufruf.
                    """
                )
            }
            Section {
                ForEach(WritingMode.allCases.filter { $0 != .dictation && $0 != .automatic }) { mode in
                    NavigationLink {
                        ModeEditor(library: library, mode: mode)
                    } label: {
                        Label(mode.rawValue, systemImage: mode.symbol)
                        Spacer()
                        if library.preferences.instructions[mode.rawValue] != nil {
                            Text("angepasst").foregroundStyle(.secondary).font(.footnote)
                        }
                    }
                }
            } header: {
                Text("systemanweisungen")
            } footer: {
                Text("deine anweisungen gelten auch in der tastatur. auto berücksichtigt das ganze diktat.")
                if let reason = ModeInstructions.unavailableReason {
                    Text(reason + ". bis dahin bleibt in der tastatur der originaltext erhalten.")
                        .padding(.top, 4)
                }
            }
        }.redeSheet().navigationTitle("modi")
    }
}

private struct ModeEditor: View {
    @Bindable var library: WritingLibrary
    let mode: WritingMode
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                TextField("anweisung", text: instruction, axis: .vertical)
                    .lineLimit(5...16).autocorrectionDisabled()
            } header: { Text("systemanweisung") } footer: {
                Text("änderungen werden auf diesem iPhone gespeichert. ein leeres feld verwendet den standard.")
            }
            Button("standard verwenden") {
                library.preferences.instructions[mode.rawValue] = nil
            }
        }
        .redeSheet().navigationTitle(mode.rawValue)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("fertig", systemImage: "checkmark") { dismiss() }
                    .labelStyle(.iconOnly)
            }
        }
    }

    private var instruction: Binding<String> {
        Binding(get: { library.preferences.instructions[mode.rawValue] ?? mode.instruction },
                set: { value in
                    guard value != (library.preferences.instructions[mode.rawValue] ?? mode.instruction) else { return }
                    library.preferences.instructions[mode.rawValue] = value == mode.instruction ? nil : value
                })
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
                    wortvorschläge bleiben lokal. wenn OpenAI aktiv ist, sendet rede diktate an OpenAI. \
                    zum verbessern oder umformulieren bestätigst du zuerst den angezeigten text. \
                    mit dem tastatur-mikrofon der app gilt auch deine verlaufseinstellung.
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
