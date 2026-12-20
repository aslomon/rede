# rede — Design System

> The December 2026 Mac and iPhone section at the end defines the current appearance and setup flow.
> It takes precedence over earlier visual guidance. D2 still governs the five destinations and privacy controls.


Visuelle Sprache der Menüleisten-App **rede**. Neue UI muss sich hier einfügen.

> **Document status (2026-10-22).** The section „D2 renewal contract“ at the end of this file is the
> only active source for navigation, window names, model management and the memory/privacy hub.
> Every older section below is a dated historical note from before that renewal and is **superseded**
> wherever it names an old tab, window, view or control (Vokabular/Archiv/System tabs, „Lokale
> Modelle“ and „Archiv“ windows, `LocalModelsView`, `ArchiveWindowView`, Memory in the vocabulary tab,
> choosing models in the Modelle tab). Their visual rules (colours, type, spacing, glass) still apply.
> Read old names through the glossary in the D2 section; do not follow an old placement instruction.

## Marke — „Voice-First / Electric"

- Wortmarke: **rede**, immer klein geschrieben — auch am Satzanfang (wie „iPhone") — mit einem
  Akzent-Punkt: `rede.` Der Punkt ist Statement + Voice-Cue. Gerendert über die `Wordmark`-View
  in SF Rounded Bold; der Punkt nutzt `RedeBrand.dotColor` (lime auf dunklen Flächen, violet auf
  hellen — lime würde auf Weiß ausbleichen).
- Brand-Farben (`RedeBrand`, Single Source in `MenuBarStyle.swift`):
  - **Electric Violet `#6E56F8`** — primärer Markenakzent, in beiden Modi lesbar, zeitlos-digital.
  - **Acid Lime `#CCFF1A`** — High-Energy-„live"-Pop. NUR auf dunklen/Ink-Flächen lesbar
    (App-Icon, Aufnahme-Zustand, dunkle Kontexte) — niemals als Text auf hellem Fill.
  - **Ink `#0E0B1A`** — fast-schwarzer Markengrund (Icon, dunkle Akzentflächen).
- Typo-Charakter: **SF Rounded** für die gesamte Popover-/Window-UI (`.fontDesign(.rounded)` am
  Root) — jung, freundlich, ohne Font-Bundling. Monospace-Runs (Hotkeys, Pfade) setzen
  `.monospaced` explizit und bleiben unberührt. Gilt für ALLE Fenster-Roots: Popover
  (`MenuBarView`), Onboarding (`OnboardingWizardView`), Gedächtnis-&-Privatsphäre-Fenster
  (`MemoryPrivacyHubView`), Modelle-Fenster (`ModelsHubView`). (Superseded names: `ArchiveWindowView`,
  `LocalModelsView`.)
- Icon-Motiv: weiße Sprechblase (Tail unten links) mit einer **Acid-Lime Voice-Waveform** auf
  Electric-Violet-Rundquadrat. Deterministisch aus `scripts/generate-icons.swift`.

## Tonalität

- Ruhig, dicht, funktional. Deutschsprachige UI-Texte (du-Form, knapp).
- Menüleisten-Popover, feste Breite **410pt** (vorher 340) — mehr Luft für die 5 Settings-Tabs + dichten Inhalt.
- Settings-Tabs (`RedeTabBar`): **modi · modelle · wörter · gedächtnis · app** — superseded on 2026-10-22 by the „D2 renewal contract“ at the end of this file (older sections below still say Vokabular / Archiv / System; read them with the glossary there). **wörter** = identity, begriffe and ersetzungen; memory, archive and mail live in the **gedächtnis & privatsphäre** hub.
- Vokabular ist bewusst **klein gehalten**: die Begriffsliste (manuell + automatisch gelernt) ist auf **30** gedeckelt (`MemoryStore.injectionCap`/`maxConfirmed`), damit nicht hunderte Begriffe lernen und der Whisper-Prompt knapp bleibt. Gesprochene Satzzeichen gibt es nicht (entfernt).
- Schwebende **Pille**: Kapsel-Glass (`PillGlassModifier`) für Aufnahme/Status; für erweiterte **Copy- und Varianten-Karten** ein eigener `CardGlassModifier` (abgerundetes Rechteck, 14pt-Radius, tieferer Schatten) statt Kapsel — sonst „eckiger Inhalt im Pillen-Loch".

## Iconsprache (rede icon language)

Ein SF Symbol pro Konzept, app-weit identisch — Icons erklären, die Überschrift benennt. Alle
Sektions-Header (`SectionLabel(text:icon:)` / `SettingsSection(_:icon:)`) tragen ihr Konzept-Icon
(10pt, `.semibold`, `.secondary` — gleiche Farbe wie das Label, nie lauter als der Text).

| Konzept                 | Symbol                           |     | Konzept                | Symbol                                  |
| ----------------------- | -------------------------------- | --- | ---------------------- | --------------------------------------- |
| diktat/mikrofon         | `mic` / `mic.fill`               |     | memory                 | `brain`                                 |
| Whisper/transkription   | `waveform`                       |     | identität              | `person.crop.circle`                    |
| sprachmodell (LLM)      | `text.bubble`                    |     | begriffe               | `character.book.closed`                 |
| verarbeitung            | `cpu`                            |     | ersetzungen            | `arrow.left.arrow.right`                |
| OpenAI-Key/zugangsdaten | `key.fill`                       |     | archiv                 | `archivebox`                            |
| hotkeys                 | `keyboard`                       |     | statistik              | `chart.bar`                             |
| modi                    | `rectangle.stack`                |     | kontext                | `scope`                                 |
| bedienungshilfen        | `accessibility`                  |     | lernen/verbessern      | `wand.and.stars`                        |
| installation            | `arrow.down.app`                 |     | updates                | `arrow.triangle.2.circlepath`           |
| töne                    | `speaker.wave.2`                 |     | embedding              | `point.3.connected.trianglepath.dotted` |
| autostart               | `power`                          |     | einrichtung            | `sparkles`                              |
| über/lizenzen           | `info.circle`                    |     | entfernen (destruktiv) | `trash`                                 |
| system                  | `gearshape` (nie `gear`)         |     | verlauf                | `clock.arrow.circlepath`                |
| zeitplan/täglich        | `calendar`                       |     | pausen kürzen          | `scissors`                              |
| autokorrektur begriffe  | `textformat.abc.dottedunderline` |     | varianten              | `square.split.2x1`                      |

Aktions-Verben auf Buttons (als `Label`): laden = `arrow.down.circle.fill`, prüfen/neu laden =
`arrow.clockwise`, löschen = `trash` (alle destruktiven Aktionen inkl. `DestructiveClearButton`),
fenster öffnen = `macwindow`, system-panel öffnen = `arrow.up.forward.app`, einfügen aus
zwischenablage = `doc.on.clipboard`, kopieren in zwischenablage = `doc.on.doc`, analysieren =
`sparkle.magnifyingglass`, zurücksetzen/auf beispiel zurück = `arrow.uturn.backward` (NICHT
`arrow.counterclockwise` — das bleibt „erneut starten/durchlaufen"), übernehmen = `checkmark`,
verwerfen = `xmark`, weiter (wizard) = trailing `chevron.right`. Kurze Banner-CTAs („öffnen",
„prüfen") und Abbrechen bleiben textonly.

**Schalter (Toggles)** tragen das Icon ihres Konzepts via
`Label(...).labelStyle(QuietToggleLabelStyle())` (Icon 10.5pt `.semibold` `.secondary`,
14pt-Slot zur Ausrichtung). Ausnahmen ohne Icon: Master-Schalter direkt unter einem Header mit
demselben Konzept-Icon (archiv-, memory-, töne-Schalter), `labelsHidden`-Schalter, das
Mini-„aktiv" im Hotkey-Recorder und die „ganzes wort"-Checkbox.

**Navigation vs. Wertauswahl**: `RedeTabBar` (Features/Shared/RedeTabBar.swift) ist DAS Control
für Navigation zwischen Zielen — horizontale Icon+Label-Pills, aktiver Tab in `RedeBrand.violet`
auf violettem `tintFill`-Kapsel-Pill, optionales violettes Zähler-Badge (Archiv-Fenster:
verbesserungen). Eingesetzt für die 5 Settings-Tabs und die 4 Archiv-Facetten. Bewusster
Trade-off: keine Pfeiltasten-Navigation des nativen Segmented Controls (Items sind Buttons mit
`.isSelected`-Trait). Segmented Picker bleiben für WERT-Auswahl (schreibstil, emoji-dichte,
hotkey-modus, aufnahmelänge, enrichment, verarbeitung online/lokal) — immer text-only.

## Farben

- Akzent pro Modus: `transcription`=blue, `localTranscription`=green, `textImprover`=purple,
  `dampfAblassen`=orange, `emojiText`=cyan.
- Status: grün = bereit/erfolg, orange = Achtung/fehlende Rechte, rot = Fehler.
- Flächen: `Color.primary.opacity(0.03–0.06)` für Karten; `controlBackgroundColor` für Felder.

## Typografie (SF, system)

- Sektionslabel: 11pt, `.medium`, `.secondary`, UPPERCASE (`SectionLabel`).
- Titel/Row-Titel: 11.5–14pt, `.semibold`.
- Fließtext/Hinweise: 10.5–11.5pt, `.secondary`.
- Monospace nur für Tastenkürzel/Pfade/Key-Maskierung.

## Abstände & Form

- Ecken-Radien: Felder 6pt, Karten/Banner 8–10pt, Capsules für Chips.
- Card-Padding 10pt, Screen-Padding 16pt.
- Rahmen: `strokeBorder(Color.primary.opacity(0.05–0.12), lineWidth: 0.5)`.

## Komponenten

- Stock SwiftUI zuerst: `Form`-artige vertikale Gruppen, native `Picker`,
  `Toggle`, `TextField`, `TextEditor`, `.bordered` / `.borderedProminent` Buttons.
- `RedeTabBar` ist Navigation, kein leiser Chip: aktiver Tab = solid `RedeBrand.violet` mit weißer
  Schrift, inaktive Tabs behalten kräftige scheme-aware Sekundärfarbe. Kein violett-auf-violett.
- **Eine Sektionskarte für alle Settings-Tabs**: `settingsGroupBackground()` (12pt-Radius,
  `primary.opacity(0.03)`-Fill, 0.06-Stroke, 12pt-Padding) ist die einzige Sektions-Fläche in den
  fünf Tabs. `SettingsSection` rendert Label, optionale Status-Pille, optionale Header-Aktion und
  Caption IN dieser Karte (kein `GroupBox` mehr — der erzeugte Box-in-Box-Look und floatende
  Header). Modus-Karten (`ModeCardView`) nutzen dieselbe Karte mit dem Header in der Karte;
  der Modus-Hotkey erscheint dort als Mini-Keycaps (`liquidGlassKeycap`, 9pt monospaced),
  ausgeblendet solange keine Kombination gesetzt ist.
- `EmptyStateCard`: getönte Banner-Karte (`.tintBanner`, flach) mit Icon+Titel-Zeile, Caption
  und optionaler CTA — Guidance, keine weitere Sektions-Box und kein Glass in der Karte.
- `SubtleButtonStyle` nur noch für sehr kleine Inline-/Chip-Aktionen, nicht für echte Buttons.
- Neue sichtbare Action-Buttons: `PopoverActionButtonStyle(.primary/.secondary/.warning/.danger/.quiet)`.
  Echte Aktionen dürfen nicht wie nackter Text aussehen; auch kleine Aktionen bekommen Fill/Stroke
  oder werden als Icon-Button (`PopoverIconButtonStyle`) gerendert.
- **Button-Typo kommt ausschließlich vom Style** (11pt `.semibold`, auch in den Glass-Styles):
  KEINE `.font(...)`-Modifier an Buttons oder in Button-Labels — äußere sind wirkungslos, innere
  erzeugen abweichende Button-Größen. Custom-Chrome, das wie ein Button aussehen muss (z. B.
  Menu-Labels), nutzt dieselben 11pt `.semibold`.
- Status statt Erklärung: `RedeStatusPill` für bereit/warnung/download/online/lokal/muted.
- Active model rows use one selection marker only: the leading green check. Do not add a second
  `aktiv`, `gewählt`, or `embedding` pill inside the same model row or picker.
- Längere Hinweise nur hinter `InfoDisclosure`; Settings zeigen Zustand + nächste Aktion, keine
  dauerhafte Dokumentation.
- `SectionLabel(text:)` für Abschnittsüberschriften.
- Chips: Capsule + 0.5pt Border, kleines `xmark` zum Entfernen (`FlowLayout`).
- Picker: `.segmented` für 2–3 KURZE Optionen, sonst Menu-Picker (auch wenn die Labels lang sind), `.controlSize(.small)`.
- Toggles: `.switch`, `.controlSize(.small)`.

## Neue Muster (dieser Ausbau)

- **Dynamische Modus-Karte** in den Einstellungen: Name-TextField + „Aktiv"-Toggle +
  Hotkey-Recorder + Modell-Picker +
  System-Prompt-`TextEditor` + Reset/Löschen/Reihenfolge. Eigene Modi dürfen gelöscht und
  verschoben werden; feste Standard-Slots nur zurückgesetzt. Rewrite-Modi (E-Mail, Prompt,
  Social und Duplikate) sind nur bearbeitbar, wenn die global gewählte Engine bereit ist:
  online = OpenAI-Key, lokal = llama.cpp/GGUF-Modell. Online und lokal werden nicht per Modus
  gemischt; Freitext/Diktat bleibt immer bearbeitbar.
- **Prompt-Verbesserung**: Systemprompt-Editoren bieten „verbessern" über `wand.and.stars`.
  Die Pipeline nutzt denselben global aktiven Pfad wie die Rewrite-Modi: online nur OpenAI, lokal
  nur llama.cpp. Sie schreibt nur den verbesserten Systemprompt zurück. Kein Diktat, kein
  Auto-Paste, keine Archiv-/Memory-Nebenwirkung.
- **Hotkey-Recorder**: Ein einzelnes Aufnahmefeld startet eine explizite Aufnahme. Alle erkannten
  Tasten werden live als Keycaps angezeigt; gespeichert wird erst über `Übernehmen`, `Esc` bricht
  ab. Während der Aufnahme sind rede-Hotkeys global pausiert, damit vorhandene Belegungen
  nicht auslösen. Unterstützt Modifier-only, einzelne Taste, Modifier + Taste und mehrere Tasten.
  Konflikte erscheinen direkt unter dem betroffenen Modus und blockieren `Übernehmen`.
  Tastenkürzel bleiben monospaced, aber nicht dominant.
- **Memory** (Ort superseded: der Master sitzt jetzt im Facet `gedächtnis` des Fensters
  `gedächtnis & privatsphäre`, nicht mehr im Vokabular-Tab): ein zentraler Master-Schalter mit
  Status-Pill. Dieser schaltet Archiv, Vokabular-Memory und E-Mail Memory ein, inklusive
  Modellvorbereitung (der einmalige Embedding-Download startet beim Einschalten); Korrekturlernen bleibt
  ein kleiner Unter-Schalter. Vokabular-Memory lernt konservativ automatisch: Namen/Fremdwörter nach
  zwei getrennten Vorkommen, Fachbegriffe nach drei; normale Alltagswörter werden über 200+
  deutsche, 200+ englische und app-spezifische Noise-Wörter gefiltert. In Modi gibt es nur einen
  per-mode Toggle `Memory nutzen`; E-Mail zeigt zusätzlich den 3er-Segmented Picker
  (`Wenig/Mittel/Viel`). Keine langen Memory-Erklärungen in der Moduskarte.
- **Eigene Identität**: Onboarding fragt einmal nach dem eigenen Namen — direkt auf dem
  Welcome-Schritt (die einzige Entscheidung dort). Derselbe Wert steht im Tab wörter (früher Vokabular) und wird
  lokal als feste Schreibperspektive (`Ich schreibe als ...`) sowie als Spracherkennungs-Hinweis
  verwendet. Das ist kein E-Mail-Memory, sondern Basis-Kontext für alle Rewrite-Modi;
  E-Mail-Kontext kann damit Absender/Empfänger sauberer aus `Von`/`An` ableiten.
- **Onboarding-Journey (10 Schritte)**: start (Intro + Name) → speicherort → rechte →
  verarbeitung → modelle → modi → hotkeys (Halten/Umschalten-Entscheidung + read-only
  Keycap-Liste der Modus-Hotkeys) → test-diktat (sicherer In-Wizard-Test ohne Auto-Paste) →
  extras (Opt-ins: Autostart, Töne, Archiv & Memory) → fertig (Recap inkl. Hotkey-Modus und
  Extras). Bearbeitung einzelner Hotkey-Kombinationen bleibt in der Modus-Karte (Modi-Tab) — das
  Onboarding zeigt sie nur.
- **Onboarding-Wizard-Chrome** (echtes Setup-Assistant-Muster, keine Settings-Sidebar):
  zentrierter Hero pro Schritt — 64pt-Icon-Tile (18pt-Radius, `tintFill`/`tintStroke` im
  Schritt-Akzent) + Headline (21pt bold rounded, rede-Voice mit Punkt: „lass uns reden.") +
  einzeilige Subheadline (12pt secondary, zentriert). Schritt-Views rendern NUR ihre Controls in
  einer Spalte (maxWidth 440). Footer: zurück (links) · Fortschritts-Dots (zentriert; aktiver
  Dot = 18pt-Kapsel in `RedeBrand.violet`, besucht 0.28, offen 0.12) · weiter-CTA
  (`GlassProminentButtonStyle` mit trailing `chevron.right`). „später" als quiet-Button oben
  rechts. Headline/Subheadline leben als Step-Metadaten im `OnboardingViewModel`.
  Fenster ~660×700, min 620×640, Hochformat.
  Step-Wechsel blenden per 0.16s Ease-In-Out; keine Push-/Slide-Transitions.
- **Varianten-Karte in der Pille**: breites Compare-Panel (~620pt) mit zwei gleich gewichteten
  Textkarten nebeneinander, je größerem scrollbarem Textbereich und Icon+Text-Aktionen
  `Einfügen`/`Kopieren`. Keine automatische Paste, solange die Karte sichtbar ist.
- **Verfügbarkeits-Badges**: vorhandene Icons `checkmark.circle.fill` (grün) /
  `arrow.down.circle.fill` (blau) / `exclamationmark.triangle.fill` (orange) wiederverwenden.
- **Startseiten-Readiness**: Wenn aktive Modi wegen fehlendem OpenAI-Key, fehlendem Whisper oder
  nicht geladenem lokalem LLM nicht startbar sind, zeigt die Startseite ein orangefarbenes
  Info-Banner mit maximal zwei konkreten Hinweisen und CTA „modelle".
- **OpenAI-Key-Hilfe**: Die Key-Karte erklärt knapp, dass ein ChatGPT-Abo nicht reicht, nennt die
  vier Schritte zur OpenAI Platform und verlinkt Platform, API-Key-Seite, Quickstart und Preise.
- **Exklusive Modellpfade**: Es werden nur die Karten des aktiven Pfads gezeigt (Fenster
  `rede modelle`; der Modelle-Tab zeigt dazu nur Statuszeilen) — ausgeblendet, nie gedimmt oder
  deaktiviert, und ohne Ausnahme. Online zeigt `online-extras`, OpenAI-Key und Modell-Angebot; lokal
  zeigt `lokale spracherkennung`, Whisper + lokales Sprachmodell. Siehe „Strict processing path“
  unten.
- **Einheitliche Modellverwaltung** (Fenstername und Modelle-Tab superseded — gültig ist „Models hub“
  im D2-Abschnitt): `ModelsHubView` verwaltet Whisper, Umschreiben (llama.cpp/GGUF) und die lokalen
  Spracherkennungs-Engines; das Embedding-Modell liegt im Facet `gedächtnis`. Jede Modellzeile ist eine
  `ModelManagementRow` mit `nutzen`, einem Re-Check-Button und `DeleteModelButton` (Mülleimer mit
  Bestätigung). `DeleteModelButton` ist Closure-basiert und für alle Modelltypen identisch; seine
  Bestätigung nennt, was wirklich passiert: Whisper-, GGUF- und Embedding-Dateien werden endgültig
  gelöscht (nicht in den Papierkorb), nur Moonshine-Dateien gehen in den Papierkorb. Reihen liegen auf
  `.tokenCard(cornerRadius: 8)`. Embedding-Modelle zeigen nie „nutzen“ (das setzt nur das
  Sprachmodell). Jeder Modelltyp muss löschbar und neu prüfbar bzw. neu ladbar sein.
- **Offline-/Lokal-Hinweis**: orange Info-Banner-Muster wie `accessibilityHintBanner`.
- **Letzte Diktate im Popover**: unter den Glass-Workflow-Reihen sitzt eine bewusst ruhigere
  Sektion „letzte diktate“ (max 3, `clock.arrow.circlepath`) — eine flache `.tokenCard` mit
  Haarlinien-Trennern (Start-page revision, siehe D2-Abschnitt; früher je Eintrag eine Karte) statt
  Glass, damit die Hierarchie stimmt: Workflow-Reihen bleiben das visuelle Primär, der Verlauf ist
  Sekundär. Die Sektion rendert NICHTS ohne Daten (Popover bleibt für frische Nutzer
  pixelidentisch). Jede Reihe ist EIN `.plain`-Copy-Button: Modus-Punkt, einzeilige Vorschau,
  Relativzeit (`RelativeTime.short`) und der `QuickCopyGlyph` rechts. `QuickCopyGlyph`
  (`doc.on.doc` ↔ grüner `checkmark.circle.fill`) ist DIE app-weite Sprache für Copy-Feedback —
  gleiche Geste im Popover-Verlauf und auf eingeklappten Archiv-Reihen (`ArchiveQuickCopyButton`).
  Ist das Archiv aus, sagt die Sektion es ehrlich: Status-Pille „nur diese sitzung" (`.muted`) plus
  Caption „beim beenden weg." mit leisem „archiv aktivieren". Kopiert wird ausschließlich über
  `ArchiveClipboard.copyConcealed`. Keine Trennlinie über der Sektion; das „alle anzeigen" im
  Header ist bewusst textonly (`FooterTextButtonStyle`, wie „beenden" im Footer) — Header-Cue,
  keine CTA.

## Refresh: Live-Text · Automatik · Updates · Modelle (additiv)

Keine neue visuelle Sprache — alles nutzt vorhandene Primitives (`SettingsSection`,
`RedeStatusPill`, `.tokenCard`/`.tintBanner`, `PopoverActionButtonStyle`, `InfoDisclosure`,
`CardGlassModifier`). Logik lebt in den Control-Models unter `Features/Shared/Controls/`; Views
rendern sie nur und halten die deutsche Copy.

- **Neue Icons** (je ein Symbol pro Konzept): live-text `waveform.badge.mic`, automatik
  `wand.and.stars.inverse`, online-extras `cloud`, „jetzt installieren“ `arrow.down.app`,
  Automatik-Hinweis „als e-mail erkannt“ `envelope`, „live pausiert“/Rückfall `arrow.triangle.branch`,
  „wie gewohnt“ `equal.circle`, Feldtext `text.cursor`, Modell-Angebot `sparkles`.
- **Live-Pille** (`RecordingPillLiveCard`): ersetzt die Kapsel NUR während der Aufnahme und nur wenn
  Live an ist, als 340pt-Karte (`LiquidGlass.pillExpandedWidth`, `CardGlassModifier`, ein
  Glass-Layer). Kopfzeile = violetter Live-Punkt (`RedeBrand.violet`) + Waveform in Modus-Akzent +
  leises „live“; Hover blendet ✓/✕ ein. Darunter ein **festes** 2-Zeilen-Fenster (32pt) mit dem
  Textende an einer Wortgrenze — die Karte ändert ihre Größe nie, das Panel springt nicht. Bereits
  gesicherter Text in `.primary`, noch änderbarer Text in `.secondary` (nicht kursiv, keine
  Animation pro Wort). Zustände: verbinden · ich höre zu · letzte worte · „live-text pausiert — ich
  transkribiere danach.“ (ruhig, `.secondary`, KEIN Rot: die Aufnahme wird ja weiterverarbeitet).
  Reduce Motion: keine Hover-Animation. VoiceOver: Wert bleibt während des Sprechens konstant
  („läuft“), der Text wird erst nach Live-Ende vorgelesen — nie pro Delta.
- **Online-Extras** (Modelle-Tab, direkt unter „verarbeitung“, **nur im Pfad „online · OpenAI“**):
  eine `SettingsSection` mit zwei Schaltern (live-text, automatik) + Unter-Schalter „text aus dem
  aktuellen feld mitsenden“. Beides standardmäßig AUS. Im Pfad „lokal · sicher“ ist die Karte
  **ausgeblendet** (nicht deaktiviert); ein früher gespeicherter An-Wert bleibt gespeichert und
  gilt wieder, sobald online gewählt wird. Datenfluss steht hinter `InfoDisclosure` „was wird
  gesendet?“ (kein Dauertext). Status-Pille im Header: `.online` „an“ · `.muted` „aus“.
  (`OnlineExtrasContent` rendert mit `secureLocal: true` weiterhin einen inerten, deaktivierten
  Zustand „im lokalmodus aus“ — nur als Absicherung, produktiv nie sichtbar.)
- **Automatik pro Modus**: ein Schalter „zweck automatisch erkennen“ in jedem Modus mit
  Umschreib-Schritt (E-Mail, Prompt, Social, eigene Rewrite-Modi — `ModeKind.rewritesText`), nie im
  Diktat (kein Umschreiben, nichts zu formatieren). Standard AUS, pro Modus bewusst einzuschalten.
  Bei Social hängt das Overlay HINTER dem ganzen Emoji-Prompt („Ton und Emoji-Einstellungen des
  Modus bleiben“); Auswahl und Feldtext gehen dort nie mit, weil der Social-Rewrite sie selbst
  nicht liest.
  The Mac shows a separate “automatik · lokal” switch under “modelle” in secure local mode.
  The per-mode toggle explains which permission is missing. Both paths use the final transcript.
  Apple Intelligence and local fallback rules may use a coarse destination category. The online
  switch and API key stay independent. Neither path enables field context or memory.
- **Ergebnis-Zeile** (`PurposeRoutingNoteView`): eine leise 10.5pt-Zeile unter „sitzt.“ — „als
  e-mail erkannt — umschreiben angepasst.“ / „kein besonderer zweck erkannt — wie gewohnt
  umgeschrieben.“ / „automatik war unsicher — wie gewohnt umgeschrieben.“ Nie ein Perfektions-
  oder Genauigkeitsversprechen.
- **Modell- und Denkaufwand-Picker** (Modus-Karte): Menü-Picker wie bisher; Luna steht zuerst und
  trägt das Suffix „· empfohlen“ (ein Menü zeigt nur Text, daher kein zweites Pill). Gespeicherte
  fremde IDs bleiben als „Eigenes“ sichtbar. „denkaufwand“ erscheint nur für Modelle mit
  Aufwandsstufen (Luna: aus · mittel · hoch · sehr hoch); bei Luna ist der Standard **aus**. Bei
  den Sol-Modellen steht ohne gespeicherte Wahl die Zeile „modellstandard“ (es wird nichts
  gesendet, der API-Standard gilt) — nie „aus“, das dort eine eigene, gesendete Stufe ist. Ab
  „hoch“ eine Zeile „denkt länger nach. dein text kommt später.“ Beim Modellwechsel wird eine
  nicht unterstützte Stufe verworfen.
- **Modell-Angebot** (`RecommendedModelOfferBanner`, Modelle-Tab, nur online + Key): violettes
  `.tintBanner` mit „für rewrite-modi übernehmen“ (primary) und „nicht jetzt“ (quiet, wird
  gemerkt in `dismissedModelOffers`). Nie still; verändert nur Online-Rewrite-Modi.
- **Lokale Modelle**: Einträge der aktuellen Katalog-Erweiterung tragen die Pillen „neu“ (`.download`)
  und „nicht lokal geprüft“ (`.muted`) neben dem Namen; Größe und der explizite „laden“-Button
  bleiben unverändert — nichts lädt von selbst. Die Pillen kommen aus dem `verification`-Wert des
  Modells selbst, der an der exakten Datei hängt (Dateiname + Prüfsumme + Größe): die installierte
  Gemma-E4B-Q4_K_M-Datei trägt „lokal geprüft“ (`.ready`, Tooltip mit llama.cpp-Build und Datum,
  „kein qualitätsurteil“); ein Geschwister wie Q4_0 erbt das nie. Ältere Katalogzeilen tragen keine
  Pille — über sie wird nichts Neues behauptet.
- **Updates-Sektion** (System-Tab, `UpdatesSettingsContent`): Status-Pille im Header (noch nicht
  geprüft · aktuell · prüfe … · lädt N % · update X · X bereit · fehlgeschlagen), Versionszeile,
  EINE Detailzeile (Fehler orange, nüchtern), dann „jetzt nach updates suchen“ und — nur bei
  gestagtem Update — „jetzt installieren“ (primary, deaktiviert während eines Diktats mit
  „wartet, bis dein diktat fertig ist.“). Der Button bleibt bei jedem `.staged` stehen, auch bei
  einem bereits angeforderten, verschobenen Neustart ohne Hinweisversion. Gibt der Dienst `false`
  zurück, steht dort ruhig „starten ging gerade nicht. das update bleibt bereit.“ — nie ein
  Neustart-Versprechen. Der Hinweis im Popover-Footer folgt derselben Logik: bei `.available`
  öffnet er die Update-Ansicht („update auf X verfügbar“), bei `.staged` installiert er („update
  auf X installieren“; ein Check wäre dort bewusst wirkungslos), während Prüfung/Download ist er
  sichtbar aber deaktiviert. Zwei Schalter: „automatisch täglich prüfen“ und
  „updates automatisch laden, beim beenden installieren“ (deaktiviert, solange die Prüfung aus
  ist — sie zeigt den EFFEKTIVEN Wert). Datenfluss-Caption: nur app-/macOS-Version an GitHub,
  kein Geräteprofil, **auch im Lokalmodus** (Updates sind keine Inhaltsübertragung).
- **Copy-Regeln**: Kleinschreibung wie überall; kein „perfekt/garantiert/immer richtig“; keine
  Aufbewahrungszusage („wird nicht gespeichert“) — wo es keine dokumentierte Zusage gibt, steht
  „wie lange OpenAI diese anfragen aufbewahrt, steuert rede nicht“; Rückfälle klingen ruhig
  („wie gewohnt“), nie nach Fehler. Gesendet-Audio ist nicht zurückholbar — das steht beim
  Live-Schalter.

## Strict processing path (one provider at a time)

The „verarbeitung“ switch in the Modelle tab (`AppSettings.secureLocalModeEnabled`; „online · OpenAI“
/ „lokal · sicher“) is the ONE provider choice. No per-mode, per-feature or per-slot override exists
and no state is mixed. Pure source of truth: `ProcessingPath` (`Features/Shared/Controls/`); views
render it and hold no provider logic.

- **Online** = transcription, live text, rewriting and the Automatik classifier all go through
  OpenAI; nothing offers or runs local recognition (Whisper, Apple Speech, Moonshine), local live
  text or llama.cpp. **Local** = exclusively local models; nothing sends a request to OpenAI. There
  is no fallback from one provider to the other — a failure shows as the existing error / copy-only
  flow. Scope: transcription, live text, rewriting and the classifier. The local Memory retrieval /
  embedding pipeline is a separate pipeline and unchanged; online may still use Memory and field
  context as configured, and no copy claims that every local background process is gone.
- **Hide, never dim.** A control belongs to exactly one path and is absent on the other: online-extras,
  OpenAI key, model offer and the per-mode Automatik switch are online-only; „lokale
  spracherkennung“ (engine rows + local live), Whisper and the language model are local-only.
  `ProcessingPath.modelsCards` is the single card list per path.
- **Stored choices survive.** Hiding edits nothing: the Apple Speech / Moonshine choice, local live,
  the Whisper id, the language model, OpenAI live text, Automatik and every mode keep their exact
  stored value and apply again when their path is chosen. When the OTHER path holds something, one
  calm 10.5pt line under the processing caption says so („gespeicherte lokale einstellungen … gelten
  nur bei „lokal · sicher“.“ / „gespeicherte online-extras … gelten nur bei „online · OpenAI“.“);
  settings without stored choices show no such line.
- **The selector only selects.** It edits `secureLocalModeEnabled` and nothing else: no download
  starts (a missing Whisper model shows its explicit „laden“ card), no stored choice changes, and
  local model state is not even read while online. While a dictation runs (`blocksNewWorkflowStart`)
  the selector is disabled and one calm line says „wechsel möglich, sobald dein diktat fertig ist.“
- **Legacy slot `localTranscription` („rede Lokal“).** Hidden from every list, it keeps its raw slot,
  history entries, stored mode and hotkey. It has no provider of its own: it is a hidden alias of the
  generic dictation mode and follows the global choice. A display-only mapping shows the generic name
  instead of the legacy default „Diktat (lokal)“; a custom user name is preserved. No copy calls it
  „nur lokal“.
- **Status names the active provider only.** The mode cards' „verarbeitung“ row names the engine that
  really runs (Whisper, or „lokale spracherkennung“ when Apple Speech / Moonshine is chosen); online
  says „OpenAI-Transkription“ and never names a transcription model, because the API default is
  not the UI's to claim. Under online no pill or subtitle depends on a local model; under local none
  depends on the OpenAI key.

## Local speech recognition („Lokale Spracherkennung“): engine choice · local live (additive)

No new visual language: `SettingsSection`, `ModelSelectRow`, `RedeStatusPill`, `.tokenCard`,
`DeleteModelButton`, `InfoDisclosure`. Logic and copy are pure and tested
(`LocalASRSettingsModel`, `LocalASRSettingsCopy`); views only render. New icon:
`waveform.and.mic` (local speech recognition).

- **Card „lokale spracherkennung“** (local speech recognition; lives in the `rede modelle` window,
  the Modelle tab only shows its status row) exists ONLY in the
  local processing path „lokal · sicher“, above the Whisper card. Under „online · OpenAI“ it is
  hidden together with the Whisper and language-model cards: online means every transcription and
  live text runs through OpenAI, so no local recognition is offered. The engine choice and the
  local-live switch stay stored while it is hidden and apply again once the local path is chosen.
  Header pill = state of the selected engine. (Superseded: the old „weitere modelle“ link from the
  Whisper card to a separate „Lokale Modelle“ window is gone; the engines now live in the same
  `rede modelle` window as Whisper and the language models.)
- **Data-flow caption** under „verarbeitung“ (processing) in „lokal · sicher“ (local · secure):
  content stays on the Mac; only the update check and model downloads the user starts themselves
  need the internet, both without content (no longer „nur die Update-Prüfung“, only the update
  check).
- **Engine rows**: Whisper (as before, = no selection), Apple Speech, Moonshine · Deutsch. ONE
  selection marker (green check) plus a state pill per row; „bereit“ (ready) comes only from the
  backend's readiness, never from mere OS support. Selecting is only a stored preference — it loads
  nothing and never overwrites the stored Whisper ID; what is missing is stated in the row, together
  with a fallback note. Load / prepare / verify / stop are explicit taps (progress bar „N von 122
  MB“, N of 122 MB; indeterminate for Apple). „prüfen“ (verify) calls the pure offline check
  (`verifyInstalled`) and never downloads anything extra; only „laden“ (load) / „vorbereiten“
  (prepare) fetch files. Removal exists only for Moonshine and says „papierkorb“ (trash) honestly,
  never „gibt frei“ (frees up); Apple data is managed by macOS. Engines that cannot run are not
  selectable and name the reason.
- **Whisper card**: check mark „aktiv“ (active) only without a new engine; „nutzen“ (use) there is
  the explicit return to Whisper. With an engine selected the header is calmer („nur rückfall“,
  fallback only), with no prompt to load.
- **Live local**: the switch „live-text lokal beim sprechen“ (live text locally while speaking;
  `waveform.badge.mic`) is never disabled. A status line with an availability icon names the reason
  (no engine · not loaded · not verified · unavailable · no microphone), even when the switch is
  off. Applies in „lokal · sicher“ only; the OpenAI live switch belongs to „online · OpenAI“ and is
  not shown here. The line „klappt live nicht, transkribiert rede die aufnahme danach lokal wie gewohnt.“
  (if live does not work, rede transcribes the recording locally afterwards as usual) stays
  visible.
- **Copy limits**: German live text, but not error-free (names, e-mail addresses); the engines do
  not reliably accept vocabulary hints (Moonshine not supported, Apple not documented), rede's
  existing vocabulary correction runs afterwards regardless and helps with some names, not all —
  never a promise about names; „sauber beendet“ (finished cleanly; `finalTextTrusted`) means
  completely finished, not correctly recognised. Never „beste Qualität“ (best quality), never
  accuracy figures, never a cloud fallback. Fallback notice calm (`arrow.triangle.branch`,
  dismissible by click), errors red and sober.
- Resolved: the `rede modelle` window shows these engines (`LocalASRSettingsSection`, Apple Speech and
  Moonshine) under „lokal · sicher“; the Modelle tab only shows a status row and opens the window.

## Apple Mail & permanent mail history (additive)

No new visual language: three `SettingsSection` cards (placement superseded: they now sit in the
`gedächtnis` facet of the `gedächtnis & privatsphäre` window, not in the Vokabular tab), directly
under the Memory card (`MailMemorySettingsSection`), with flat `.tokenCard` / `.tintBanner` rows inside.
Decisions live in `Features/Shared/Controls/` (`MailMemorySettingsModel`, `MailMemorySettingsCopy`,
`MailConnectorSettingsController`, `MailMemoryManagementModel`); the views only render them.

- **Cards, in order**: `Apple Mail` (`envelope`) · `mail-verlauf` (`tray.full`) · `zuletzt gelesen`
  (`scope`; renders nothing until a dictation produced a coverage). Status pills sit in the
  headers. New icons, one per concept: mail `envelope`, stored mail history `tray.full`, manage
  list `list.bullet`, restore from the Trash `arrow.uturn.backward`.
- **Independent switches.** "Apple Mail verbinden" and "geöffnete threads dauerhaft speichern" are
  separate from each other and from the archive/Memory master. Neither writes another privacy
  setting; in particular Mail never toggles `isUnifiedMemoryEnabled` (which sets `archiveEnabled`).
  The Memory card says it covers archive learning and the generated writing examples (30 days, 300
  examples) from every rewrite mode, not only E-Mail, and that Mail is separate. Prompt and code
  targets only ever draw Prompt-mode examples, and stored Mail threads only reach e-mail targets.
- **Connector switch.** The single path that forwards it is the Toggle setter's task
  (`MailConnectorSettingsController.userSet`). `.task`, `onAppear` and `onChange` never call it, so
  opening the tab cannot raise the system Automation prompt. "zugriff prüfen" is the non-prompting
  read. A stored "on" with the default automation state reads "nicht geprüft", not "aus". While a
  call runs the switch keeps the chosen value, is disabled, and the pill reads "prüfe …".
- **Retention is stated next to the switch.** The history card carries a permanent 10.5pt caption
  (raw mail text, local only, no expiry, until the user removes it). A retention promise is not
  hidden behind a disclosure; what is read, stored and sent, the caps and the classifier boundary
  are, behind `InfoDisclosure`.
- **Off stops saving and retrieval; managing still works.** The switch gates both writing a thread
  and using stored mail while rewriting; the copy says so and that existing files remain.
  "gespeicherte mails verwalten" is an explicit gesture; only it, and the list/trash/restore
  gestures inside it, open the store with `forManagement: true`. With the switch off the card shows
  no counts (never "0 threads") and the tab does not load the store. Managing never turns capture,
  retrieval or learning on.
- **Expansion contents.** Count and size, a cap banner (`.tintBanner(.orange)`: saving is paused at
  2 GB or 20,000 threads; nothing is removed, merged or expired automatically), a query-free paged
  list (subject · participants · date · message count; nested `ScrollView` capped at 240pt, "mehr
  anzeigen"), up to three undo rows from the persisted receipts, and "alle in den papierkorb".
- **Trash, not delete.** Removal moves files to the macOS Trash. Copy says "papierkorb" and
  "zurückholen, solange du den papierkorb nicht leerst"; it never says "löschen", "endgültig" or that
  space is freed. One thread goes to the Trash without a dialog (recoverable; the undo row appears).
  Clear-all has its own confirmation (`MailMemoryTrashAllButton`, the shape of
  `DestructiveClearButton` with the honest action label) that names the concrete counts only.
- **Failures** are typed (`MailMemoryFailure`) and shown as one orange 10.5pt line with the next step
  (restore conflict, item no longer in the Trash, I/O). Never a path, never a system error text.
- **Coverage honesty.** "zuletzt gelesen" shows labels and counts only: no text, no window titles.
  A closed Mail reference set reads "referenzierte nachrichten erfasst (N)" with the line "sagt
  nichts darüber, ob der verlauf vollständig ist oder neuere folgen"; generic Accessibility reads
  "zugänglicher text gelesen". Every `ContextCoverage.Source` has its own label (field, window,
  document area around the field, selection, Apple Mail), a missing Accessibility grant and several
  candidate document areas are named in the detail line, and the card never asks for a permission.
  Never "alle", "vollständig", "aktuell" or an all-app guarantee.
- **Status words.** The capture pill says "an", never "bereit". Waiting states name what is missing
  ("Apple Mail fehlt", "wartet auf zugriff", "pausiert").

## Regeln

- Keine neuen Akzentfarben ohne Grund; bestehende Modus-Akzente nutzen.
- Sensible Hinweise (Datenfluss zu OpenAI, Aufnahmen) immer als 10.5pt `.secondary`-Caption.
- Icons aus SF Symbols, gewichtet `.medium`/`.semibold`.
- User-Journey pro Bereich: oben Status, dann primäre Aktion, dann optionale Details.
- Onboarding ist Setup, nicht Handbuch: pro Schritt maximal eine Hauptentscheidung oder ein
  Berechtigungs-/Installationsstatus.
- Liquid Glass nicht stapeln: Popover/Floating-Pill bekommen Glass; innere Settings-Flächen nutzen
  native SwiftUI-Controls, damit macOS 26 den Systemlook selbst rendern kann.

## Liquid Glass v2 — Design Direction

### Geltungsbereich — Flächen-Hierarchie (HARD CONSTRAINT)

**Glass = schwebendes Chrome. Tokens = Inhaltsflächen.** Konkret:

- Liquid Glass erhalten nur Views, deren DIREKTER Parent ein schwebender Backdrop ist: das
  Popover (`redeSurface`), die Recording-Pille, die Onboarding-Fenster-Wurzel — plus die
  direkt darauf liegenden Banner/Karten (`accessibilityHintBanner`, `setupNudgeBanner`,
  `truncationBanner`, `OnboardingCard`) und Keycaps (`liquidGlassKeycap`).
- ALLES, was in einer Sektionskarte (`settingsGroupBackground`/`SettingsSection`) oder in
  Fenster-Listen steckt — Reihen, Empty-States, Warn-Banner, Vorschlags-Banner, Stat-Tiles,
  Modell-Reihen — liegt auf den FLACHEN Token-Primitives aus `DesignTokens.swift`:
  `.tokenCard(cornerRadius:)` (neutral, `MenuBarTokens.cardFill`) und
  `.tintBanner(_:cornerRadius:)` (akzentuiert, `MenuBarTokens.tintFill/tintStroke`) — auf ALLEN
  macOS-Versionen identisch.

### Regel: Glass nicht stapeln

Ein Glass-Layer pro Surface-Ebene. Im Popover: `redeSurface` (Fenster-Backdrop) = Layer 1, direkt aufliegende Banner = Layer 2 — Schluss. Innerhalb von Sektionskarten existiert KEIN Glass (siehe Flächen-Hierarchie oben); Chips, Toggles, Picker erben den Systemlook.

### Lesbarkeit auf Glas (HARD CONSTRAINT)

Akzent-getönte Glass-Flächen (`liquidGlassCard(accent:)`, `liquidGlassTintedCard`,
`liquidGlassInfoBanner`) tinten auf macOS 26 mit `accent.opacity(LiquidGlass.tintedGlassOpacity)`
(= 0.35), NIE mit voller Akzentfarbe — auf gesättigtem Farbglas wird `.secondary`-Text unlesbar.
Texteingabeflächen (`TextEditor`, custom Felder) liegen auf `Color(nsColor: .textBackgroundColor)`
mit `separatorColor`-Hairline, nie auf `primary.opacity(0.03)`-Wäschen (in Dark Mode unsichtbar).

### Gating-Strategie (HARD CONSTRAINT)

Alle `@available(macOS 26.0, *)` Guards **ausschließlich** in `RedeMac/Features/Shared/LiquidGlass.swift`. Views rufen nur benannte Wrapper-Modifier auf:

```
.liquidGlassCard(accent:cornerRadius:)
.liquidGlassCapsule(accent:)
.liquidGlassTintedCard(accent:cornerRadius:)
.liquidGlassInfoBanner(accent:cornerRadius:)
.liquidGlassKeycap()
GlassEffectContainerView(spacing:axis:content:)
.glassRowBackground(id:namespace:isHovered:accentColor:)
GlassActionButtonStyle
GlassProminentButtonStyle
```

Views dürfen **nie** `.glassEffect`, `GlassEffectContainer` oder `if #available` direkt verwenden.

### Fallback-Strategie (macOS 14–25)

Jeder Wrapper hat einen expliziten Fallback:

- `liquidGlassCard`: `MenuBarTokens.cardFill` + 0.5pt `strokeBorder(cardStroke)`
- `liquidGlassCapsule`: `.regularMaterial` + `Capsule` clip + Shadow
- `liquidGlassTintedCard`: `MenuBarTokens.tintFill(accent)` + `tintStroke`
- `liquidGlassInfoBanner`: identisch zu `liquidGlassTintedCard`
- `liquidGlassKeycap`: `MenuBarTokens.keycapFill/keycapStroke` RoundedRectangle fill + strokeBorder
- `GlassEffectContainerView`: plain `VStack` / `HStack`
- `glassRowBackground`: `RoundedRectangle.fill(tintFill)` bei hover, `.clear` sonst
- `GlassActionButtonStyle`: `PopoverActionButtonStyle(.primary)`
- `GlassProminentButtonStyle`: `PopoverActionButtonStyle(.primary)`

### Glass-Kit API Surface

Definiert in `RedeMac/Features/Shared/LiquidGlass.swift`. Alle existierenden Definitionen (`PillGlassModifier`, `CardGlassModifier`, `redeSurface`, `liquidGlassCard`, `liquidGlassCapsule`) bleiben erhalten und werden ergänzt um:

1. **`liquidGlassTintedCard(accent:cornerRadius:)`** — für farbige Banner/Karten (orange Warnings, blaue Recommendations)
2. **`liquidGlassInfoBanner(accent:cornerRadius:)`** — semantisch identisch zu `liquidGlassTintedCard`, expliziter Name für Banner-Kontexte
3. **`liquidGlassKeycap()`** — für `HotkeyBadge`-Keycaps (clear glass auf macOS 26)
4. **`GlassEffectContainerView`** — SwiftUI-Wrapper um `GlassEffectContainer(spacing:)` auf macOS 26, plain VStack/HStack auf älter
5. **`.glassRowBackground(id:namespace:isHovered:accentColor:)`** — für `WorkflowRowView` hover mit `.glassEffectID` morphing
6. **`GlassActionButtonStyle`** — `.buttonStyle(.glass)` auf macOS 26, `PopoverActionButtonStyle(.primary)` auf älter
7. **`GlassProminentButtonStyle`** — `.buttonStyle(.glassProminent)` auf macOS 26, `PopoverActionButtonStyle(.primary)` auf älter

### Neue Tokens

- `MenuBarTokens.keycapFill(colorScheme:)` — analog zu `cardFill`, für HotkeyBadge
- `MenuBarTokens.keycapStroke(colorScheme:)` — analog zu `cardStroke`, für HotkeyBadge
- `MenuBarTokens.keycapText(colorScheme:)` — replaces the 8 inline color literals in `HotkeyBadge`
- `LiquidGlass.pillExpandedWidth: CGFloat = 340` — gemeinsame Breite für `copyOnlyContent` und `variantChoiceContent`
- `LiquidGlass.cardCornerRadius: CGFloat = 10` — Standard für Settings-Karten
- `LiquidGlass.pillCardRadius: CGFloat = 14` — Standard für Pill-Expanded-Karten (CardGlassModifier)

### Komponenten-Muster

**Engine Panel / Cards im Popover**: `.liquidGlassCard()` ersetzt manuelles `RoundedRectangle.fill` + `.overlay(strokeBorder)`.

**Farbige Banner**: direkt auf dem Popover-Backdrop (orange Warnings, blaue Setup-Nudge) →
`.liquidGlassInfoBanner(accent:)`. Innerhalb von Sektionskarten/Listen → `.tintBanner(_:)`
(flach, Tokens) — siehe Flächen-Hierarchie.

**Workflow-Reihen**: `GlassEffectContainerView` umschließt die `ForEach`-Liste; `.glassRowBackground(...)` gibt jedem Row den hover-morphing effect.

**Hotkey-Keycaps**: `.liquidGlassKeycap()` auf jedem Keycap-Token.

**Pill-Erweiterungskarten**: `.modifier(CardGlassModifier())` bleibt, ergänzt um `.shadow(color: .black.opacity(0.15), radius: 20, y: 5)` auch auf macOS 26.

**Onboarding-Karten**: `OnboardingCard` nutzt `.liquidGlassCard(accent:)` statt manueller Hintergrund/Border-Konstruktion.

**Action Buttons (primär)**: `GlassActionButtonStyle` / `GlassProminentButtonStyle` für die wichtigste CTA in schwebenden Surfaces (Pille, Onboarding-Footer).

### Chip-Backgrounds

Chips (RecognizeChip) **innerhalb GroupBox** nutzen `ChipBackgroundModifier` aus `LiquidGlass.swift`: auf macOS 26 `.thinMaterial` (kein `.glassEffect` — no-stacking-Regel), auf macOS 14–25 `MenuBarTokens.tintFill/tintStroke`.

### Informationsarchitektur-Regeln (app-weit)

- **Status → primäre Aktion → optionale Details** gilt auf jeder Seite und in jeder Karte.
- `enginePanel` im Popover: Footer-komprimiert als `RedeStatusPill`, on-tap expandierbar.
- Settings-Tabs: Status-Pills leben in den Sektions-Headern, nicht als duplizierende Top-Level-Reihe.
- Lange Erklärungen: ausschließlich hinter `InfoDisclosure`. Kein dauerhafter Erklärungstext.
- `setupNudgeBanner`: nur auf Tab 0 (Modi), nicht tabs-übergreifend.
- `workflowHeader`: Modus-Name auf `.semibold` 13pt, Akzentfarbe auf Icon.
- **Modelle-Tab = flache Kartenliste, ein Pfad** (superseded: die Kartenliste lebt im Fenster
  `rede modelle`; der Tab ist eine Schnellansicht aus Statuszeilen): verarbeitung → entweder (online) online-extras →
  OpenAI API Key → Modell-Angebot oder (lokal) lokale spracherkennung → lokale transkription
  (Whisper) → lokales sprachmodell. Status-Pills sitzen in den Karten-Headern; Karten des anderen
  Pfads fehlen ganz — nie gedimmt, nie deaktiviert (`ProcessingPath.modelsCards`). Keine
  Band-Zwischenüberschriften mehr.
- **Installierte Modelle sind direkt wählbar** (Ort superseded: im Fenster `rede modelle` als
  `ModelManagementRow`, nicht im Modelle-Tab — dort gibt es keinen lokalen Chooser, nur Statuszeilen
  mit Sprung ins Fenster; „aktivieren“ heißt jetzt `nutzen`). **Adoption-Regel**: zeigt die persistierte Auswahl auf nichts
  Installiertes, während andere Modelle auf der Platte liegen, übernimmt
  `AppState.adoptInstalledLocalModelsIfNeeded()` das erste installierte (für beide Engines; bei
  Whisper nicht während eines laufenden Downloads).
- **Archiv-Tab und Archiv-Fenster** (superseded: das Fenster heißt `rede gedächtnis & privatsphäre`
  mit den Facetten übersicht · verlauf · gedächtnis · protokolle, siehe D2-Abschnitt; die folgenden
  zwei Punkte sind nur historisch): eine `SettingsSection`-Karte mit Status-Pille (aus · aktiv · N einträge) im
  Header. Die Fußzeile trägt „archiv-fenster öffnen …" (`.secondary`) links und den geteilten
  `DestructiveClearButton` rechts (deaktiviert statt versteckt, wenn nichts zu löschen ist) — keine
  inline nachgebaute Bestätigung.
- **Archiv-Fenster** (historisch, `ArchiveWindowView` entfällt; gültig ist der Hub im D2-Abschnitt):
  gleiches Gerüst wie das Modelle-Fenster — eine
  `ScrollView` mit `VStack(spacing: 20)`, Header (BrandMark + Titel + einzeilige Subline) als
  erstes Kind, dann die `RedeTabBar` mit den vier Facetten (verlauf · diktate · kontext ·
  verbesserungen, Zähler-Badge auf verbesserungen), `.fontDesign(.rounded)`, min 540×580 (wie
  Modelle). Der Header ist über alle Facetten stabil: „archiv löschen" ist KEIN Header-Button mehr,
  sondern sitzt rechtsbündig unter der verlauf-Liste (`DestructiveClearButton`). Leere/aus-Zustände
  aller Facetten sind `EmptyStateCard` mit dem Konzept-Icon der Facette (verlauf
  `clock.arrow.circlepath`, statistik `chart.bar`, kontext `scope`, verbesserungen
  `wand.and.stars`), nie nackte Textzeilen. Die „neu umschreiben …"-Aktion je Eintrag ist ein
  `Menu` mit `.menuStyle(.button)` + `PopoverActionButtonStyle(.secondary)` — kein handgebautes
  Fill/Border.
- Systemeinstellungen-Reihenfolge: Bedienungshilfen → Installation & Start → Tastenkürzel →
  Diktat → Akustisches Feedback → Einrichtung → Updates → Über & Lizenzen → Sauber Entfernen.
  Die Tastenkürzel-Sektion trägt EINE `SectionLabel`-Überschrift, dann die
  Halten/Umschalten-Entscheidung mit Erklärzeile, dann die read-only Modus-Tabelle plus
  Querverweis „ändern … im tab modi" — kein doppelter Recorder im System-Tab.

### In-App-Copy bleibt Deutsch — durchgängig kleingeschrieben

Alle Labels, Buttons, Captions, Tooltips in Deutsch (du-Form, knapp). Code, Kommentare, Commits in
Englisch.

**rede-Voice (Marken-Tonalität):**

- **Konsequente Kleinschreibung** der gesamten nutzersichtbaren UI-Copy — auch Substantive und
  Satzanfänge (Teil der Wortmarke-Logik „rede."). Ausnahmen: feststehende Eigennamen/Akronyme
  (OpenAI, GGUF, Whisper, macOS, ⌘V, Mac), die ihre Schreibweise behalten — auch als Teil von
  Komposita (Whisper-Modell, E-Mail-Memory, OpenAI-Key, Hugging-Face-Katalog). Modus-Namen
  (Diktat, E-Mail, Prompt, Social) gelten als Eigennamen der Modi und bleiben großgeschrieben.
  Fehler-/Diagnosetexte (`LocalizedError`) dürfen normale Satz-Großschreibung behalten —
  Klarheit schlägt Branding.
- Lockerer, junger Ton mit dosiertem Gen-Z-Einschlag — aber funktionale Labels bleiben eindeutig.
  Gut: „läuft", „sitzt.", „lass uns reden", „läuft … ich hör zu". Status-/Erfolgs-/Onboarding-Copy
  darf Charakter zeigen; Fehlertexte und sicherheits-/datenschutzrelevante Hinweise bleiben klar
  und nüchtern.

### Recording-Pille (Brand-Präsenz)

Der Live-Punkt der schwebenden Pille trägt das **rede-Violett** (`RedeBrand.violet`, via `tint`),
nicht den per-Modus-Akzent — so liest sich die Pille auf einen Blick als „rede". Die Waveform
behält den Modus-Akzent zur Modus-Kodierung. Rot nur im Abbruch-Zustand.

### Pill window contract (shadow and centring)

- The pill lives in a borderless, non-activating, clear, non-opaque `NSPanel` with
  `hasShadow = false`: an AppKit window shadow of a transparent hosted panel reads as a rectangle.
  The only shadows are the SwiftUI / Liquid Glass ones drawn inside the hosting view, so the panel
  bounds clip them unless the hosted content keeps a transparent margin.
- `RecordingPillPanelGeometry.margins` is that margin. It derives from the card shadow tokens
  (`LiquidGlass.pillCardShadowRadius` / `pillCardShadowOffset`: reach = 1.5 × radius, the bottom adds
  the offset). The top margin equals the 20pt gap between the visible frame and the capsule, so the
  panel never reaches into the menu bar / notch area. Changing a pill shadow means changing the
  tokens, never a one-off margin.
- The hosting view is pinned on centre-X and top only. The panel is re-fitted and re-centred after
  every content-size change, the cancel flash included, and the capsule stays on the panel's centre
  line while a frame is still stale. The cancel flash is a lone red ✕ (the recording dot is
  dropped for it) in symmetric 12pt padding, so the symbol itself, not a dot + ✕ cluster, sits on
  the centre line.
- `ImageRenderer` previews show layout and ink only — no Liquid Glass, materials or window shadows.
  Shadow falloff has to be judged on the real panel: `RecordingPillNativePreviewTests` (compiled
  only with `-DREDE_NATIVE_PREVIEW`) puts the real panel on screen for a manual look.

## App- und Menüleisten-Icons

- App-Icon: **Electric-Violet (`#6E56F8`) Rundquadrat** mit dem rede-Mark — weiße Sprechblase
  (Tail unten links) mit einer **Acid-Lime (`#CCFF1A`) Voice-Waveform**. Keine Zusatzsymbole,
  keine lauten Illustrationen.
- Quelle: `scripts/generate-icons.swift` rendert Iconset, `AppIcon.icns` und Menüleisten-PNGs
  deterministisch (CoreGraphics) — Icon-Änderungen passieren im Skript, nicht in Bild-Editoren.
  Danach: `iconutil -c icns <out>/rede.iconset -o AppIcon.icns` + PNGs ins Resources-/Asset-Set.
- macOS 26 Icon: `AppIcon.icon` ist die primäre Liquid-Glass-Quelle. Der Violett-Verlauf liegt
  als Icon-Composer-Fill an, das rede-Mark als SVG-Layer (`rede-mark.svg`); `AppIcon.icns` bleibt
  Fallback für ältere macOS-Darstellungen.
- Menüleisten-Icon: Idle ist das monochrome Template des rede-Marks (Sprechblase, Welle
  transparent gestanzt). Während Aufnahme/Verarbeitung keine mode-spezifischen Badge-Symbole;
  nur das normale Zeichen plus kleiner pulsierender Statuspunkt.

## Dictation continuity

- During a run, the menu keeps its mode list and settings navigation. A compact 10.5pt status line
  uses the violet mic for recording and waveform for processing. The floating pill controls recording.
  During processing, the menu also offers `abbrechen` as a separate button. At variant choice the
  line directs the user to the pill. Finished runs clear the activity line and failures retain the
  last-error text. Opening the menu never forces the workflow page.
- Copy-only recovery uses a 340pt rounded glass card, 14pt padding, SF Rounded typography,
  a quiet violet clipboard tile, and a 136pt scrollable text preview on textBackgroundColor.
  State explicitly that the text is already copied, with Cmd+V guidance and the existing
  primary button style plus QuickCopyGlyph feedback. Keep dismissal available.
- Final output stays on the clipboard after successful insertion too; no delayed restoration.

## Model catalog refresh — 2026-10-22

Available GGUF rows use a presentation-only order: Gemma 4 12B and Qwen3.8 27B first, followed by
the smaller current entries and older catalog rows. This does not change installed-model ordering,
automatic adoption, saved selections, provider isolation, or the meaning of verification badges.
The two added artifacts remain unverified in the app; no quality or speed winner is claimed.
The curated online rewrite menu contains GPT-6 Luna and GPT-6.1 Sol; old stored IDs remain selectable.
No new visual tokens, layout, controls, or navigation are introduced.

## D2 renewal contract — 2026-10-22

Owner-authorised renewal of the whole app UI after the 2026-10-20 audit (IDs A1–F1). It keeps the
brand (violet `#6E56F8`, lime on dark only, SF Rounded, mode accents, glass on floating chrome only)
and every stored choice. Where it conflicts with an older section above, THIS section wins; the
docs pass reconciles the older text.

### Navigation and names (B1, B2, B4)

- **Popover** (410pt): five `RedeTabBar` tabs, tags 0–4 unchanged: **modi · modelle · wörter ·
  gedächtnis · app** (were modi · modelle · vokabular · archiv · system). Icons: `rectangle.stack`,
  `shippingbox`, `character.book.closed`, `brain`, `gearshape`. ⌘1–⌘5 select a tab.
- **modi** opens with the card `aufnahme & tastenkürzel` (hold/toggle, length, pauses, sounds), then
  the mode cards. Hotkeys are edited where they are shown (the mode cards); the read-only hotkey
  table of the old system tab is gone. **app** = accessibility → installation & start → einrichtung →
  updates → über & lizenzen → sauber entfernen: maintenance only, no dictation behaviour.
- **Start page**: the build-6 quick strip (full-width `verarbeitung` selector, two launcher cards with
  status pills) is **superseded** by „Start page (revised after build 6)“ below. The selector now
  lives in the header; there are no launchers and no model/memory pills on the start page.
- **modelle** (popover) is a quick view: processing selector, one status row per path card, the
  button `modelle öffnen`. Heavy management lives in the hub window. The OpenAI key entry lives in the
  hub (a transient popover is the wrong place to type a secret).
- **wörter**: identity, begriffe, ersetzungen, plus one status row `gedächtnis: an/aus · öffnen`.
- **gedächtnis** (popover) is a quick view: status pills for verlauf, memory and mail, and the buttons
  `gedächtnis & privatsphäre öffnen` and `verlauf öffnen`.
- **Per-tab scroll identity.** Every tab body is its own `ScrollView` carrying `.id(tab)`, so a tab
  switch never inherits another tab's offset. Programmatic jumps use `ScrollViewReader.scrollTo(_:anchor:)`
  / `scrollPosition(id:anchor:)`. The macOS 15 `ScrollPosition` type is not used (target is macOS 14).
- **Two hub windows**, one shared size contract `HubWindow` (default 600×700, minimum 540×580, set
  once on the `NSWindow`; no SwiftUI `.frame(min…)` duplicate): `rede modelle` and
  `rede gedächtnis & privatsphäre`. The same words are used in the window title, the heading, the
  buttons that open it and the accessibility labels. The hub root is a vertical `ScrollView`; the
  memory hub has one `ScrollView` per facet (`.id(facet)`), reached through a `RedeTabBar`.
- **Glossary** (one noun per concept): `verlauf` = stored dictations; `feldtext` = text read from the
  focused field for a mode; `app-protokoll` = the log of apps you dictated into; `lernen` = learning
  from corrections and terms; `modelle` = the model window; `nutzen` = the one verb for making an
  installed model active; `nicht nutzen` = clearing the active choice; `eigene anweisung` = a mode with a
  custom prompt. Retired in UI copy: `fensterkontext`, `kontext · wo du diktierst`, `aktivieren` /
  `deaktivieren` (for models and Memory), `transkriptions-archiv`, `lokale modelle` (as window name),
  `angepasst` (as a pill), `korrekturlernen`.

### Start page (revised after build 6)

Owner-approved revision of the build-6 start page, which the owner rejected. Assessment: the strip put
~72 pt of settings (a full-width segmented control plus two equal launcher cards) between the brand
and the modes, so the core task started lower; it read as a settings dashboard on a dictation
surface; and it said the processing state three times (the selector, the `online bereit` pill, the
footer `läuft` pill). A fast dictation menu needs the modes directly under the brand.

- **Order**: header → activity line → setup action and notices (when needed) →
  mode rows → `letzte diktate` → footer.
- **Viewport**: the brand header, activity line and shared footer stay visible. Setup, permission and
  readiness notices, modes, and recent dictations scroll in the middle when they exceed the
  available height below the status item on its display. Compact content keeps its natural height.
  Settings use up to 600 pt and retain per-tab scrolling. The footer keeps `beenden` available
  by pointer and ⌘Q.
- **Header** (`MainPageView.headerBand`): brand lockup left; right, the compact `verarbeitung`
  selector (`ProcessingPathPicker(style: .compact)`) and the gear. Short labels `online` / `lokal`,
  intrinsic width, native segmented control at small size (root violet tint). Its help text is the
  data-flow sentence of the active path; the full names `online · OpenAI` / `lokal · sicher` stay in
  the hub and the `modelle` tab. Same binding (`secureLocalModeEnabled`) and same lock
  (`ProcessingPath.selectorIsLocked`) as everywhere; the selector still edits nothing else.
- **Lock**: while a dictation runs the selector is disabled, its help names the reason, and the
  activity line carries it in the same sentence („aufnahme läuft — wechsel möglich, sobald dein
  diktat fertig ist.“). No second status line.
- **One state, said once.** The selector is the only place the path appears as state; there is no
  pill for it. Readiness keeps exactly one pill (footer `läuft` / `eingeschränkt`) with its
  explanation (the orange readiness banner). The start page adds no third signal.
- **No launchers.** `modelle` and `gedächtnis & privatsphäre` open from the popover tabs (gear →
  `modelle` / `gedächtnis` → `… öffnen`), from the readiness banner CTA `modelle` and from the
  recents `alle anzeigen`. Settings dashboards do not belong above dictation actions.
- **Column**: `MenuBarTokens.pageGutter` (18 pt) is the content column. Brand mark, mode tiles,
  section label and activity text start there; the gear and the keycaps end 18 pt from the right.
  Surfaces (banners, cards, footer pill) keep the 16 pt screen padding.
- **Recents** are one flat `.tokenCard` (radius 10) with hairline separators and 26 pt rows instead of
  one box per entry; the copy glyph stays `.tertiary` until hover. Up to 3 entries, unchanged.
- Static `ImageRenderer` previews of this page were not produced for this revision; judge density,
  alignment and the segmented control on the installed build.

### Shared primitives introduced by the renewal

`ModelManagementRow` (one row for every model type), `NeutralEvidencePill` (outlined, never green),
`QuickStatusRow` (icon · title · optional detail · pill · optional jump, flat `.tokenCard`),
`CollapsibleGroup` (collapsed group of controls; `InfoDisclosure` stays for text), `HubHeader`/`HubWindow`
(shared hub chrome and size), `ProcessingPathPicker`/`ProcessingPathCard`, `EffectiveStateChip`,
`CopyOnlyCopy` (the one copy-only sentence) and `Motion.swift`. Pure logic and copy live in
`LocalModelCatalogPresentation`, `HuggingFaceFeedPresentation`, `MemoryPrivacyCopy`,
`ModelsStatusPills` and `LlamaCppModelPresentationMetadata` (presentation-only metadata).

### Models hub (A1–A6, E4)

- **Path-exclusive.** The hub renders `ProcessingPath.modelsCards` after the shared `verarbeitung`
  card: online shows online-extras, the OpenAI key and the model offer; local shows local speech
  recognition (engine rows incl. Apple Speech and Moonshine), Whisper and the language model, then
  `dieser Mac`. Hidden, never dimmed. No local model chooser appears under online.
- **Embedding is not part of the provider choice.** It is auxiliary local Memory behaviour (semantic
  e-mail memory) and is managed in the `gedächtnis` facet of the memory hub. The one-time download is
  disclosed in the Memory master caption and starts from an explicit action: the `laden` in the
  embedding row, or switching the Memory master on (`isUnifiedMemoryEnabled` →
  `prepareSemanticEmailMemory`) when the model is missing. Its default and behaviour are unchanged.
- **One row for every model type** (`ModelManagementRow`: Whisper, GGUF, embedding). The leading green
  check means *active* only; an installed but unused model reads as text (`geladen · 7,2 GB`). The verb
  is `nutzen`; clearing it is `nicht nutzen` (same action as the old „deaktivieren“). Every type has
  delete (icon with confirmation) and a re-check. The re-check differs by type and says so: GGUF and
  embedding rows have `neu prüfen`, a disk re-read that downloads nothing; Whisper keeps its existing
  destructive `neu laden (entfernt und lädt frisch)`, which removes the files and downloads fresh.
  The delete confirmation states the real effect without changing it: Whisper, GGUF and embedding
  files are deleted at once (no Trash, space freed immediately); only Moonshine files go to the Trash
  and free space when it is emptied. `nutzen` for Whisper always goes through `LocalASRSettingsModel.choosingWhisperModel`, so
  the hub, the quick tab and the wizard store identical settings.
- **Facts, not blurbs.** A row shows `family · generation · params · quant · size · license` plus the
  catalog date. The marketing `blurb` is not rendered and no quality adjective appears.
- Download source, network requirements, and runtime belong to the relevant engine or model card.
  The hub has no shared download or runtime footer across Apple Speech, Moonshine, Whisper and GGUF.
- **Dates mean what they say.** Only the catalog metadata date is shown (`katalogstand`): 2026-10-22
  for the two entries added in the October refresh, 2026-10-19 for the earlier current entries and
  `unbekannt` for legacy rows. It is not an „added on“ or release date.
- **Grouping ignores `qualityRank`.** Groups: installed (never inside a disclosure) → current
  generation (`LlamaCppModelCatalog.displayOrdered`) → older generations (collapsed) → too large for
  this Mac (collapsed). Installed models keep their stored order and stay deletable; adoption is not
  touched.
- **Fit line** on every available row: `passt gut / knapp / zu groß für deine N GB · ~X GB RAM
  (geschätzt)`. A disabled `laden` always states why (`braucht X GB frei`). The token budget
  (`eingabelänge in tokens`) shows only where a per-artifact value already exists, marked
  `gemessen` or `geschätzt`; otherwise nothing is shown.
- **Evidence is neutral.** File verification, rewrite cases and recommendation are three separate
  statements. Verification is an outlined neutral pill (`lädt und läuft · llama.cpp b9360 · 19.10.2026 ·
  kein qualitätsurteil`), never green. The build and date are historical evidence for that artifact, not
  a minimum supported runtime. Rewrite cases are a separate neutral line (`7 von 8 synthetischen fällen
  bestanden · … · nicht als empfehlung übernommen`) and are never hidden or rounded up. The recommendation card renders only with a
  non-nil basis string; without accepted evidence it is absent.
- **A4 exception (owner, recorded).** Automatic adoption and the durable meaning of clearing a choice
  are unchanged: `adoptInstalledLocalModelsIfNeeded()` still runs only on the models quick tab and may
  pick the first installed model again. The row says so behind an `InfoDisclosure`. No selection
  migration and no new setting.
- **Hugging Face feed.** The UI renders the typed feed state (offline, HTTP error with status,
  unreadable response, transport, empty, list) with a retry, labelled `nur ggml-org · Q4_K_M / Q4_0 ·
  begrenzte stichprobe` and `zuletzt geprüft …`. `HuggingFaceFeedSnapshot.init(manager:visibleModelCount:)`
  is the single adapter to the manager's non-persisted `huggingFaceLastChecked` / `LastSucceeded` /
  `Failure` (`HuggingFaceModelService.FetchError`). A successful empty answer reads as the catalog's
  answer, distinct from offline or an error. After a failed check the rows of the last success stay,
  with `gezeigte modelle von …` showing their age. The only date shown is when rede asked or last got
  an answer — never an upstream release date. No state reads „leer oder nicht erreichbar“ any more;
  the `unknown` state means only „not asked yet / cancelled“.

### Memory and privacy hub (B3, C2, C3)

- Facets (`RedeTabBar`): **übersicht · verlauf · gedächtnis · protokolle**. `übersicht` is the consent
  summary: one row each for verlauf, memory, mail, feldtext (per mode) and protokolle with state, where
  the content goes on the active path, and a jump button. `verlauf` holds the entries with the stats
  collapsed on top. `gedächtnis` holds the memory master, the Apple Mail cards (moved verbatim,
  `MailConnectorSettingsController.userSet` stays the only writer), the learning switch and the
  embedding model. `protokolle` renders `PasteContextSection` and `ImprovementSection`, both with their
  clear action and scope copy.
- The Apple Mail status pill uses the same connector and permission state in the popover and the
  overview. Only granted automation with the connector enabled shows green `verbunden`. The
  `verlauf an` suffix reflects the independent history switch. When only history is enabled,
  `Mail aus · verlauf an` is an orange status.
- The field-text status counts enabled rewrite modes that opt into field context. No eligible mode
  shows muted `aus`. With eligible modes and no Accessibility grant, show orange `freigabe fehlt`
  and its settings hint. With the grant, show green `1 modus` or `N modi` and the active data path.
- **Dependencies are visible at the switch.** The archive switch carries the permanent line
  `aus pausiert: lernen, gedächtnis-vorschläge`; the learning switch shows `braucht verlauf` when it is
  inert; the memory master caption itemises what it covers (verlauf 90 tage nur text, wörter lernen,
  schreibbeispiele 30 tage/300, mail-gedächtnis plus a one-time ~146 MB model download without
  content). Switching the master off never erases the archive. While the verlauf is off the master's
  flags may stay on but are inert: the status pill then reads `pausiert` (muted) instead of `bereit` or
  e-mail counts. That is presentation only; no stored flag changes.
- **Data-flow honesty.** The old `nichts verlässt deinen Mac` is removed from the archive header.
  `neu umschreiben` states that it runs the active provider on the stored text. Local storage does not
  imply that retrieved context stays local during an online rewrite.
- **Clear actions** use `DestructiveClearButton` with scope copy. The verlauf dialog names what stays
  (protokolle, gelernte begriffe, schreibbeispiele, Mail). Deleting a single verlauf entry asks for confirmation.

### Consent at the control (C1)

- The accessibility card and the permissions step state that the permission also lets rede read the
  field text when a mode uses `feldtext einbeziehen`. The per-mode switch is named `feldtext
  einbeziehen` and shows its destination per path (stays on this Mac / goes to OpenAI).
- A rewrite card shows the chip `feldtext` (`text.cursor`) only when the flag is on AND accessibility is
  granted (effective state). The mode `memory nutzen` switch renders effective-off and disabled with
  the reason when the global gate is off; the stored value is untouched.
- **C1 exception (owner, recorded).** The field-text default is unchanged and its privacy-gate test is
  waived; the window title of the app-protokoll stays shown (C3 exception), pending an owner decision.

### Setup parity (F1)

- The local models step reuses the engine rows of local speech recognition; `canAdvance(.models)` and
  the recap use the engine-aware readiness (`localTranscriptionReady`), so a local wizard completes with
  Apple Speech and no Whisper. The recap derives per-mode rows from `AppStateReadiness`. CTAs read
  `weiter`. Online copy says `OpenAI-Transkription`, never Whisper. Step accents use `RedeBrand.violet`
  (no `.indigo`).

### Status, action colour, motion, accessibility (D1, D2, E1–E3)

- **Status.** The footer pill is `läuft` only when readiness has no issues, otherwise `.warning
  „eingeschränkt“`; the gear dot shows orange (rights) before blue (update) and its help names both.
  `eigene anweisung` is a `.muted` pill, not a warning. One copy-only phrase everywhere:
  `bereit zum kopieren`. The copy action restores the output even after another app changed the
  clipboard. The pill posts a VoiceOver announcement on error, copy-only and
  variant appearance and keeps the last error as one 10.5pt line in the activity status.
- **Primary action colour (E3).** Primary actions, `.tint`, switches and segmented values use
  `RedeBrand.violet` in the popover, hubs and wizard; mode accents and status colours are unchanged.
  Reverting to the system accent is a one-line change in `PopoverActionButtonStyle`/`.tint`.
- **Motion.** Non-essential animation goes through `Motion.swift` (`redeAnimation(_:value:)`,
  `withRedeAnimation`), which honours Reduce Motion. The live waveform meter is essential and exempt.
- **Accessibility and type floors.** No text below 10pt (pill text 10.5pt, tab labels 10.5pt with
  scale ≥ 0.9); icon and chip-remove hit areas are at least 24×24pt via frame and `contentShape`;
  icon-only buttons have explicit labels, decorative symbols are hidden, `InfoDisclosure` exposes
  `offen`/`zu`, mode toggles read `<modusname> aktiv`.
- **Exceptions (recorded).** D1: choosing a variant by keyboard needs a key panel that would take focus
  from the paste target — an owner decision. E1: VoiceOver speech is unmeasured. E2: contrast and dark
  mode are judged visually in previews only, not by instrument. A6: no token budget where no per-artifact
  value exists.


## December 2026 Mac and iPhone

### Shared direction

Keep the writing surface visually quiet. SF Rounded carries the brand and controls. Use the system type size for content, regular or medium weights for labels, semibold for actions and bold for the lowercase wordmark. Keep proper names and user text intact. Describe the next action in plain German. Avoid slogans, decorative stars, gradients and coloured mode cards.

Use the system window and keyboard appearances. The brand accent is violet (#6E56F8) for the primary action, active destination, selection and editing symbols. Ink (#0E0B1A) and lime (#CCFF1A) identify live recording. The dark wordmark also uses a lime dot. Other colours convey actual status. A selected engine uses a radio indicator. A green success mark means the engine is ready.

Use native Liquid Glass for floating controls and navigation. Place reading and writing content directly on the system background. Avoid layered glass, decorative shadows and competing primary actions. Use the system press state and short, interruptible 100–190 ms transitions. Respect Reduce Motion. Every icon-only action needs a spoken label.

### Mac

- The menu opens as a native NSPopover. AppKit draws its arrow, corners and shadow. Standalone windows use the native title bar and traffic lights. Verify the popover from the menu bar, including its first click and corners.
- Use a 410 pt popover with a 16–18 pt horizontal gutter. The header has one wordmark, the processing picker and settings. The mode rows pair one monochrome glyph with the real name and shortcut. Use 45 pt minimum row height and a quiet hover. A missing setup leads to an action. Group further issues in one expandable list.
- The setup window separates step count, progress, current task and navigation. Offer a short path to a first dictation. Skip the installation step when unnecessary. Name, mode customization and extras are optional. Place download controls at the choice they affect.
- Keep the five settings tabs and keyboard shortcuts. Use lowercase 12 pt semibold section labels. Group settings with a subtle outline and 14 pt corners. Cards use 12 pt corners, inner rows 10 pt and floating recording cards 16 pt. Use capsule actions and quiet secondary controls. The recording pill uses a lime dot and waveform only during recording.
- Use the shared glass wrappers in LiquidGlass and LiquidGlassControls. Older systems use native material or the neutral fallback. The secondary action stays secondary on older systems.

- English translation is a writing mode in the menu, settings and archive. Use the translation glyph and leave its shortcut unassigned until the user chooses one. Keep translation independent of the destination language and context. Recognize explicit translation requests in automatic mode after dictation. Keep previous custom modes and writing instructions intact.

### iPhone and iPhone Duo

- Start on the keys in **direkt**. Under the start view picker, offer **diktat starten** with three text segments in settings and on the keyboard. Use **oben** (toolbar only) until a choice has been saved. Reclaim the full grip width for the keys, keep the same alphabet, and ignore all lateral starts. **seite** enables only the side gesture and hides the top indicator. **beide** enables both. Keep the saved choice through switches to **auswahl**. In the two configurations with a lateral gesture, show a violet full-height microphone grip at the right, 7.2% of the field width clamped to 28–36 pt. Omit the waveform key. Give VoiceOver an explicit hands-free action. Keep the whole extension touchable across the gaps between glyphs and beside the grip with one continuous 2% system-background layer. Preserve the system keyboard material.
- With the side gesture enabled, accept leftward pulls across the right 40% of the thumb span, clamped to 124–205 pt, plus the trailing safe margin. Keep the split gutter clear. A thumb can curve up or down. Give feedback after 4 pt on the grip. On letters, let the first 13 pt accommodate a resting thumb, then ramp up feedback gently. Before takeover, a predominantly upward flick on a key with alternatives selects its first alternate. Slide farther sideways to select a different one. Allow a slide to the next letter until 1.18 key widths, clamped to 43–82 pt. Preserve held alternates, space-bar scrubbing and emoji scrolling. A tap on Return still performs its action. A deliberate drag never submits. In the pull zone a short left swipe on backspace deletes one word on release. At 54 pt the pull takes over without deleting. Holding still repeats.
- With the top gesture enabled, the entire 44 pt toolbar is a downward handle in the editor and keyboard extension. Show a 36 × 4 pt rounded grip at its upper edge, one per thumb cluster in split layout. Accept starts on controls, suggestions and blank space. Preserve normal taps. The fold is excluded. Disable downward starts during status messages and alignment selection, keeping the right corner available if lateral swipes are enabled. Show the lock on the side where the pull began. At 16 pt of predominantly downward movement the whole keyboard follows the finger in window coordinates. Reveal the microphone above the keys, show the lock at 56 pt and start recognition there only with lookback off. Release to keep dictating. Returning below 38 pt before release cancels. With Reduce Motion, show the state without moving the board. When the side grip is absent, give the first toolbar control a named hands-free action. Keep the visual pull indicator outside the accessibility tree.
- In an explicitly identified email field, offer only addresses entered by the user. Match an empty field or a typed prefix at the end. Use the center of the toolbar for one address at a time with a separate next action. Keep the last dictation accessible and use the ellipsis to reach editing tools, then @ to return. Recheck the field and the saved value on tap, then insert only the missing suffix. Never append a space or submit the field. Keep saved addresses out of speech hints and writing profiles. Leave password entry to the system.
- For a lateral swipe, keep the coordinates fixed as the glass expands over fading keys. Track the grip at least one-to-one from the outer edge. On starts farther inside, pick up the gap gradually with a 9 pt lead. In other apps, one continuous gesture covers the grip, the extension’s own trailing margin and the right quarter of the toolbar (up to 96 pt). Wait for leftward intent even if the thumb initially moves vertically. Preserve toolbar taps through 15 pt of horizontal drift. Take over at 16 pt and lock at 56 pt there. Starting a new key disarms an unclaimed edge contact. A letter already down before the grip contact can roll over when the pull takes over. Measure the swipe from the first contact delivered by iOS. Set the lock threshold at 10% of the thumb span on the grip (38–50 pt). In the outer key band (up to 44 pt), require 50 pt and at least 8 pt beyond takeover. Farther in, require 18% on the keys (64–88 pt, always at least 12 pt beyond takeover). Use an 18 pt return margin to prevent lock flicker. Release at the lock to keep recording or reverse before release to cancel. Return smoothly in 220 ms. Reduce Motion keeps the grip stationary. Return to the keys after recording.
- **tipphilfe** works directly on touch-down, independently of visible word suggestions. Use local German word prefixes and shorter letter sequences in compounds. Compare the distance to neighboring glyph centers along both axes, including across staggered rows. Keep this adjustment within the shared edge strips. Keep glyphs fixed. Limit horizontal influence to 28% of the key pitch (at most 10 pt) and vertical influence to 23% of row height (at most 11 pt). At the end of a word typed here, give space up to 4 pt of the adjacent period edge. Preserve centers, holds, slides, the split gap and the first tap after deleting or moving the cursor. Never learn from or transmit keystrokes.
- Offer **korrektur bei leerzeichen** separately. Correct only high-confidence errors at the end of a field and only after the user typed the word with rede. Show the original spelling beside a curved undo arrow in the 44 pt rail without moving the mode and revision controls. One backspace restores the original as long as the insertion point is unchanged. Completing an unfinished word requires an explicit tap. Next-word suggestions are optional and off by default.
- Measure small finger drift from the initial contact on every ordinary letter tap. This geometric safeguard also applies when prediction is off. For assisted letters less than 210 ms apart, allow a slightly larger horizontal roll for the first 130 ms (36% of pitch, capped at 13 pt). Keep deliberate slides geometric. At speed, reduce the distance penalty within the existing horizontal edge only when the prefix and spelling pattern prefer the same neighbor, with no measured prefix support for the physical key. Use the full measured distribution from the first letter onward and reduce the weight of fallback suffixes. Keep recognized English spellings and ambiguous short names intact on space. Provide offline attribution under **quellen der tipphilfe** in keyboard settings.
- Give Return a stable position across letters, numbers and symbols. Aim for 25% of the full row for a line break and 27.5% for actions, leaving room for the space bar. Split layouts budget space per thumb. Use a neutral return glyph for a line break. Show the violet send and search actions with a paper plane and magnifier. Drop the word when the pair would be cramped. Retain the spoken label.
- Offer **auswahl** as a second start view with two large targets for typing and speech. Only show essential input and dismissal controls underneath. The revision icons belong in the typing rail. Keep the system keyboard light in light appearance. In dark appearance use a neutral dark key field. Use the same input surface in the editor and extension.
- Use one icon group for proofreading and rephrasing (text.badge.checkmark and pencil.line). Keep VoiceOver labels and the explicit preview, original comparison, replacement and close actions. The four alignment icons share a sliding selection highlight in the keyboard and settings.
- Give the default key field 192 pt in portrait and 156 pt in short windows, plus a 44 pt rail. Offer compact, normal, large and XL heights. Adjust letter size, wider ten-column typing, number row and previews independently. Render the real field in the settings preview. Use measured width for the 380 pt umlaut and 560 pt two-thumb thresholds. Keep the folding region free, preserve the draft on resize and use both lower edges even where the top status area is asymmetric.
- Give buttons around the keys at least 44 pt of touch area. Letter hit areas meet their neighbours. Press and hold to speak. A quick tap shows a hint. Release in place to finish, slide left and release to lock or right to discard. Offer an explicit VoiceOver action for hands-free recording. Let the microphone follow the finger between the lock and cancel targets. Use eleven fixed-width lime marks on ink, driven by measured input. Keep the same trace alive from the glass tile through the 190 ms transition into the finish control. Silence settles to dots. Never use a horizontal level bar. Pause transcript following on manual scroll and offer a jump back to the latest words. Leave the existing document visible. During dictation, keep the keys out of touch and accessibility navigation.
- Use short 150–190 ms transitions to show the relationship between the selection, keys and dictation. With Reduce Motion, switch directly. Keep live controls in place and use the lime check on ink for finishing a dictation.
- A tap on 123 or #+= stays on that page. Slide directly to one character and release to return to the previous page. Keep German punctuation accessible on both pages. Maintain the first touch target through small finger drift. Press feedback starts in 50 ms and settles in 160 ms. Use a 110 ms preview rise. Respect Reduce Motion for all three.
- Let the system supply the extension background, including the home indicator and outside margins. Keep the editor board on the same surface as the document. Avoid a second inset rectangle, a differently tinted backing under the letters or an inner corner mask. Use the full available keyboard width with a 12 pt maximum side inset on tall displays. On short phones respect the camera. Keep the split centrally aligned with both space keys within thumb reach.
- Both input targets yield on press. Keep their hit frames fixed. Flatten the pressed glass toward its neighbour by up to 3 pt and let the peer recoil. Use a firm press impact, a lighter threshold impact and a distinct lock confirmation when haptics are enabled. Preserve 115 ms of press feedback for typing. While held, slide the entire violet microphone surface over the shrinking keyboard surface. Lock and reveal the transcript on left release. Mirror the movement for the keyboard tile. Open keys only on a right pull and release. A tap never opens them except through VoiceOver. Place three inward chevrons below each label. Sweep twice on entry and every eight seconds thereafter. Follow the drag and suppress movement under Reduce Motion. Drag the toolbar left to return. Both gestures can reverse before release. For the two-tile chooser, commit at 32% of available width, clamped to 88–146 pt, and release the latch below 78% of that distance. Keep all key gestures independent. With Reduce Motion, switch directly on release.
- Show the dictation mode in the typing rail, below the chooser and in the hands-free controls. Keep the three general choices (auto, dictation and English) in the top row and the four drafting modes underneath. Keep the two-variant switch in the same chooser. In the result, let the user compare distinct versions with the original without editing the destination until they explicitly accept. Plain dictation can insert immediately at an unchanged cursor. Show a comparison whenever personal style changes a dictation.
- Keep personal style in memory settings on both platforms. Use one explicit, initially disabled switch. Show whether saved material is sufficient, explain provider access next to the switch and keep the mode picker reserved for writing tasks. Per-mode tone and current instructions take priority.
- Use **2 sekunden vorlauf** only in **direkt**. Keep the off switch reachable from **auswahl**. Start off, require confirmation, mention the orange microphone indicator, other voices and optional OpenAI transfer. A solid violet dot beside the grip indicates active buffering. An empty ring indicates startup or unavailable capture. Preserve toolbar height and announce the status with the first control. Keep confirmation and errors inline in keyboard extensions. Only the app can present a system alert.
- Limit the local rolling buffer to two seconds while the direct keys are visible. Never persist audio. With lookback enabled, top and side gestures start recognition and any online session only on release at the closed lock. Reversal, interruption, a change of document or hiding the keys discards the window. An already activated app microphone buffers only with a renewable visibility lease. VoiceOver can still start a fresh dictation without sharing earlier audio.
- Treat microphone permission as one-time setup. Preload only the bundled local page after authorization. Default to foreground-only audio capture on a microphone press. Keep the app-backed keyboard microphone as an explicit fallback under the ellipsis. Never silently substitute the system dictation key.
- Show the active cloud provider with the mode before a press. Provide a one-tap return to local processing. Ask before switching to online speech, sending an existing selection or uploading a file. Show the complete transcript independently of its scroll position.
