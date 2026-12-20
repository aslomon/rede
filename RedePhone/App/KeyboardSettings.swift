import SwiftUI

struct KeyboardSettings: View {
  @Bindable var library: WritingLibrary
  @Environment(\.openURL) private var openURL

  private var keyboard: Binding<KeyboardOptions> { $library.preferences.keyboard }

  var body: some View {
    Form {
      Section {
        EntryPicker(entry: keyboard.entry)
        if library.preferences.keyboard.entry == .edge {
          DictationStartPicker(selection: keyboard.dictationStart)
        }
      } header: {
        Text("startansicht")
      } footer: {
        Text(library.preferences.keyboard.entryHint)
      }
      Section {
        NavigationLink {
          KeyboardAddresses()
        } label: {
          Label("e-mail-adressen", systemImage: "at")
        }
      }
      Section("mikrofon") { LookbackSettings() }
      layoutSection
      sizeSection
      keysSection
      writingSection
      readinessSection
      otherAppsSection
      editingSection
      gestureSection
      Section {
        NavigationLink("quellen der tipphilfe") { VocabularyCredits() }
      }
    }.redeSheet().navigationTitle("tastatur")
  }

  // MARK: - Layout and size

  /// `ThumbLayoutPicker` is the shared icon-only control; it labels each button for VoiceOver.
  private var layoutSection: some View {
    Section("anordnung") {
      ThumbLayoutPicker(selection: keyboard.layout)
    }
  }

  private var sizeSection: some View {
    Section("tastengröße") {
      Picker("höhe", selection: keyboard.size) {
        ForEach(KeySize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }.pickerStyle(.segmented)
      KeyboardSizePreview(options: library.preferences.keyboard)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
    }
  }

  private var keysSection: some View {
    Section("tasten") {
      Toggle("größere buchstaben", isOn: keyboard.largerLetters)
      describedToggle(
        "breitere tasten", "10 statt 11 tasten pro reihe. umlaute durch hochwischen oder halten.",
        isOn: keyboard.compactAlphabet)
      Toggle("zahlenreihe", isOn: keyboard.numberRow)
      Toggle("tastenvorschau", isOn: keyboard.previews)
    }
  }

  private var writingSection: some View {
    Section("schreiben") {
      describedToggle(
        "tipphilfe",
        "am tastenrand zählt der wortanfang mit. in der mitte gilt immer der angezeigte buchstabe.",
        isOn: keyboard.smartKeys)
      describedToggle(
        "korrektur bei leerzeichen",
        "einmal löschen stellt deine ursprüngliche schreibweise wieder her.",
        isOn: keyboard.autoCorrect)
      Toggle("wortvorschläge", isOn: keyboard.suggestions)
      if library.preferences.keyboard.suggestions {
        Toggle("auch das nächste wort vorschlagen", isOn: keyboard.nextWords)
      }
      Toggle("groß am satzanfang", isOn: keyboard.capitals)
      Toggle("zweimal leer für punkt", isOn: keyboard.doubleSpace)
      Toggle("haptik", isOn: keyboard.feedback)
    }
  }

  private func describedToggle(_ title: String, _ detail: String, isOn: Binding<Bool>) -> some View {
    Toggle(isOn: isOn) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
        Text(detail).font(.footnote).foregroundStyle(.secondary)
      }
    }
  }

  // MARK: - Readiness and setup

  private var readinessSection: some View {
    Section {
      Picker("tastatur-mikrofon", selection: $library.preferences.readinessMinutes) {
        ForEach([1, 3, 5, 10, 15], id: \.self) { Text("\($0) min").tag($0) }
      }
    } footer: {
      Text(
        """
        nur falls der direktstart ausfällt. öffne rede › … › tastatur-mikrofon. \
        der orange punkt bleibt sichtbar. ohne vorlauf verwirft rede den ton bis zum diktat. \
        ein diktat dauert bis zu 15 minuten. du kannst jederzeit stoppen. in manchen apps \
        erscheint die systemtastatur.
        """
      )
    }
  }

  private var otherAppsSection: some View {
    Section("in anderen apps") {
      Text(
        """
        1. öffne Einstellungen › Allgemein › Tastatur › Tastaturen › Tastatur hinzufügen und \
        wähle rede.
        """
      )
      Text("2. halte den globus gedrückt und wähle rede. tippen geht ohne vollzugriff.")
      Text(
        "3. vollzugriff erlauben. in rede das mikrofon freigeben, lokal auch die spracherkennung.")
      Text(
        "4. ziehe das mikrofon auf oder halte die mikrofonfläche. für verlauf und ersetzungen " +
        "starte zuerst in rede unter „…“ das tastatur-mikrofon.")
      Button("iOS-einstellungen öffnen", systemImage: "gearshape") {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
      }
    }.font(.subheadline)
  }

  private var editingSection: some View {
    Section("text bearbeiten") {
      Text(
        "markiere text oder setze den cursor ans absatzende. tippe auf verbessern oder umformulieren."
      )
      Text(
        "rede zeigt dir den vorschlag vor dem ersetzen. im OpenAI-modus bestätigst du den text vor dem senden.")
      Text(
        "lokal ohne Apple Intelligence sind nur einfache korrekturen und einzelne umformulierungen möglich."
      )
    }.font(.subheadline)
  }

  // MARK: - Gestures

  /// Microphone gestures: hold, swipe left to lock hands-free, swipe right to cancel.
  private var gestureSection: some View {
    Section("gesten") {
      if library.preferences.keyboard.entry == .edge {
        if library.preferences.keyboard.topPull {
          gesture("leiste nach unten ziehen", "diktieren", symbol: "arrow.down")
        }
        if library.preferences.keyboard.sidePull {
          gesture("von rechts wischen", "diktieren", symbol: "arrow.left")
        }
        gesture("am schloss loslassen", "freihändig", symbol: "lock")
        gesture("zurückziehen", "abbrechen", symbol: "arrow.uturn.backward")
      } else {
        gesture("tastatur nach rechts", "tasten öffnen", symbol: "keyboard")
        gesture("loslassen", "diktat abschließen", symbol: "hand.tap")
        gesture("nach links ziehen", "freihändig halten", symbol: "lock")
        gesture("nach rechts ziehen", "abbrechen", symbol: "xmark.circle")
        gesture("kurz tippen", "hinweis zum halten", symbol: "hand.point.up")
        Label("beim tippen die welle für ein kurzes diktat halten", systemImage: "waveform")
      }
      Label("leertaste ziehen, um den cursor zu bewegen", systemImage: "arrow.left.and.right")
      Label("löschen halten oder kurz nach links wischen", systemImage: "delete.left")
      if library.preferences.keyboard.autoCorrect {
        Label("einmal löschen macht die korrektur rückgängig", systemImage: "arrow.uturn.backward")
      }
      Label("umschalt zweimal tippen für großbuchstaben", systemImage: "capslock")
    }.font(.subheadline)
  }

  private func gesture(_ action: String, _ result: String, symbol: String) -> some View {
    LabeledContent {
      Text(result)
    } label: {
      Label(action, systemImage: symbol)
    }
  }
}

private struct VocabularyCredits: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text("rede nutzt die häufigkeit von wörtern und buchstabenfolgen aus deutschen sätzen von Tatoeba.")
        Text("die berechnung läuft auf deinem gerät. rede speichert dafür keine tasteneingaben.")
        if let source = Bundle.main.url(forResource: "GermanVocabularyCredits", withExtension: "txt"),
          let text = try? String(contentsOf: source, encoding: .utf8) {
          Text(verbatim: text).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
        } else {
          Text("Tatoeba · CC BY 2.0 France · die vollständige quellenliste konnte nicht geladen werden.")
        }
      }
      .padding()
    }
    .navigationTitle("quellen der tipphilfe")
  }
}
