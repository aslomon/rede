import SwiftUI

// MARK: - Words settings (Tab: wörter)

/// Tab "wörter": everything about the words rede should get right, grouped by intent:
///  1. "eigene identität" — foundational, short.
///  2. "begriffe" — known words the recognizer should hear and spell correctly. Merges manual terms
///     and auto-learned Memory terms into ONE list; the "ersetzungen" (say A → write B) sit inside,
///     because to the user they are the same idea.
///  3. one status row pointing at the `gedächtnis & privatsphäre` hub, where the Memory master,
///     Apple Mail, the logs and the embedding model now live.
/// The underlying stores and the term-injection pipeline are unchanged; this only unifies the UI.
struct VocabularySettingsView: View {
  @Bindable var appState: AppState

  @State private var newTerm = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      identitySection
      recognizeSection
      memoryStatusRow
    }
    .padding(16)
  }

  // MARK: - Pointer to the memory hub

  private var memoryStatusRow: some View {
    QuickStatusRow(
      icon: "brain", title: "gedächtnis",
      detail: "lernt wörter und schreibbeispiele aus deinem verlauf — gelernte begriffe stehen oben in der liste.",
      jump: (
        label: "öffnen",
        perform: {
          NotificationCenter.default.post(name: .openArchiveWindow, object: MemoryHubFacet.memory)
        }
      )
    ) {
      RedeStatusPill(
        state: appState.isUnifiedMemoryEnabled ? .ready : .muted,
        label: appState.isUnifiedMemoryEnabled ? "an" : "aus")
    }
  }

  private var identitySection: some View {
    SettingsSection(
      "eigene identität",
      icon: "person.crop.circle",
      caption: "dein name als feste schreibperspektive für die umschreib-modi."
    ) {
      TextField("dein name", text: $appState.appSettings.userDisplayName)
        .textFieldStyle(.roundedBorder)
        .font(.system(size: 11))

      InfoDisclosure("wofür genau?") {
        Text(
          "gespeichert wird er lokal. er geht als \u{201E}Ich schreibe als \u{2026}\u{201C} in umschreib-anfragen und als schreibweise-hinweis in die spracherkennung — online also an OpenAI, lokal nur an die lokalen modelle."
        )
      }
    }
  }

  // MARK: - Recognize (merged manual + memory)

  private var recognizeSection: some View {
    SettingsSection(
      "begriffe",
      icon: "character.book.closed",
      caption:
        "exakte schreibweisen für namen, marken und fachwörter."
    ) {
      let terms = appState.recognizeTerms
      if terms.isEmpty {
        Text("noch keine begriffe — füge unten namen oder fachwörter hinzu.")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        FlowLayout(spacing: 5) {
          ForEach(terms) { term in
            RecognizeChip(
              term: term,
              onRemove: {
                withRedeAnimation(.easeOut(duration: 0.15)) { appState.removeRecognizeTerm(term) }
              }
            )
          }
        }
      }

      HStack(spacing: 6) {
        TextField("neuer begriff", text: $newTerm)
          .textFieldStyle(.roundedBorder)
          .font(.system(size: 11))
          .onSubmit { addTerm() }
        Button {
          addTerm()
        } label: {
          Image(systemName: "plus.circle.fill")
        }
        .buttonStyle(PopoverIconButtonStyle(.primary))
        .disabled(newTerm.trimmingCharacters(in: .whitespaces).isEmpty)
        .accessibilityLabel("begriff hinzufügen")
        .help("begriff hinzufügen")
      }

      fuzzyToggle

      Divider().opacity(0.4)

      // Replacements live here too — to the user they are the same idea as Begriffe.
      DictationReplacementsBlock(appState: appState)

      // Contextually relevant here — explains how Begriffe are used
      InfoDisclosure("wie begriffe genutzt werden") {
        VStack(alignment: .leading, spacing: 5) {
          Text(
            "beim diktieren werden sie als Whisper-Hinweis mitgegeben, damit ähnlich klingende wörter eher richtig erkannt werden."
          )
          Text(
            "beim umschreiben werden sie dem sprachmodell als schreibweisen-liste gegeben: wenn der begriff vorkommt, soll er exakt so geschrieben werden."
          )
          Text(
            "manuell hinzugefügte und automatisch gelernte begriffe landen in derselben sichtbaren liste."
          )
          Divider().opacity(0.4)
          Text(
            "gelernte begriffe kommen aus dem memory (verlauf). wenn einer nicht passt, entfernst du ihn aus der liste. danach wird er nicht erneut gelernt."
          )
          Text(
            "ersetzungen: feste regeln wie gesagtes wort A → geschriebener text B. sie werden direkt auf den transkribierten text angewendet."
          )
        }
      }
    }
  }

  /// Conservative on-device fuzzy correction of the recognize terms above: snaps near-miss spellings
  /// back to the canonical word. Default ON; only fires on clear, unambiguous near-misses.
  private var fuzzyToggle: some View {
    VStack(alignment: .leading, spacing: 3) {
      Toggle(isOn: $appState.appSettings.fuzzyCorrectionEnabled) {
        Label("begriffe automatisch korrigieren", systemImage: "textformat.abc.dottedunderline")
          .labelStyle(QuietToggleLabelStyle())
      }
      .toggleStyle(.switch)
      .controlSize(.small)
      .font(.system(size: 11.5))

      Text(
        "korrigiert tippfehler-nahe schreibweisen deiner begriffe (z. B. \u{201E}Rinert\u{201C} \u{2192} \u{201E}Rinnert\u{201C})."
      )
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func addTerm() {
    let trimmed = newTerm.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return }
    withRedeAnimation(.easeOut(duration: 0.15)) { appState.addRecognizeTerm(trimmed) }
    newTerm = ""
  }
}

// MARK: - Chips

/// A recognize term in the merged list. Shows a small source glyph (person = manual,
/// wand.and.stars = learned from Memory) and a trailing ✕ that removes it from whichever
/// store owns it.
private struct RecognizeChip: View {
  let term: AppState.RecognizeTerm
  let onRemove: () -> Void

  var body: some View {
    HStack(spacing: 4) {
      // "sparkles" (purple) replaced by "wand.and.stars" (.secondary) — avoids collision
      // with the textImprover mode accent (purple per DESIGN.md). Manual chips stay .tertiary
      // so the two source types are distinguishable without colour.
      Image(systemName: term.fromMemory ? "wand.and.stars" : "person.fill")
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(term.fromMemory ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tertiary))
        .help(term.fromMemory ? "aus dem verlauf gelernt" : "manuell hinzugefügt")
        .accessibilityLabel(term.fromMemory ? "aus dem verlauf gelernt" : "manuell hinzugefügt")
      Text(term.text)
        .font(.system(size: 10.5))
        .foregroundStyle(.primary)
        .padding(.vertical, 5)
      // The glyph stays small, but the hit area is a full 24×24pt (DESIGN.md D2 floor); the chip
      // gives up its trailing/vertical padding to the button so it does not grow taller.
      Button {
        onRemove()
      } label: {
        Image(systemName: "xmark")
          .font(.system(size: 10, weight: .bold))
          .foregroundStyle(.tertiary)
          .frame(width: 24, height: 24)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .help("entfernen")
      .accessibilityLabel("\(term.text) entfernen")
    }
    .padding(.leading, 8)
    .padding(.trailing, 2)
    // ChipBackgroundModifier: thinMaterial on macOS 26+, MenuBarTokens fill on 14–25.
    // Per no-stacking rule: .thinMaterial (not .glassEffect) inside GroupBox.
    .modifier(ChipBackgroundModifier(accent: .blue))
  }
}
