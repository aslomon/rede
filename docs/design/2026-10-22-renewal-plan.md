# rede D2 design renewal: implementation brief for Sonnet 5.5 (single lane)

Base `0578156` on `feature/rede-design-renewal-20261022`. Owner authorization for D2 is already given. Brand, SF Rounded, mode accents and glass on floating chrome only stay as they are. All UI copy is German, lowercase rede voice (DESIGN.md). Code, comments and commits are English.

## 0. Hard invariants (fix the code, not these)
- `ProcessingPath` is the only provider logic: hide, never dim; the selector only edits `secureLocalModeEnabled`; it locks while `blocksNewWorkflowStart`.
- No stored value changes: Apple Speech/Moonshine, local live, Whisper id, `selectedLocalLLM` (localGemma12B), Luna/Sol and effort, Automatik, field-context flags, Memory/archive/Mail opt-ins, hotkeys, mode order.
- Adoption stays unchanged. `adoptInstalledLocalModelsIfNeeded()` is called only where it is called today (Modelle tab `.task`, local path). The hub must not add a call site.
- Model refresh stays: `LlamaCppModelCatalog.displayOrdered` (Gemma 4 12B, Qwen3.8 27B first) and the split between recommended and legacy defaults.
- Pill: do not touch `RecordingPillPanelGeometry`, shadow tokens, `PillGlassModifier`/`CardGlassModifier` or the centring.
- Mail consent: `MailConnectorSettingsController.userSet` stays the only writer. Move these cards verbatim.
- `#available` only in `LiquidGlass.swift`. No `.font` on buttons. No new accent colours.
- macOS 14 target: use `ScrollViewReader`/`scrollPosition(id:)`, never the `ScrollPosition` type.

## 1. Target architecture (D2)
**Popover** (410pt, 5 tabs, same width): **modi · modelle · wörter · gedächtnis · app**
- *Main page*: a quick strip under the header with a `verarbeitung` segmented control (same binding and lock as the hub) and two launchers, `modelle` (`shippingbox`) and `gedächtnis` (`brain`), each with a header status pill. Modes, recents and footer stay as they are. (Superseded after build 6: the strip is gone; the selector is compact in the header and there are no launchers — see DESIGN.md, „Start page (revised after build 6)“.)
- *modi*: a new first card, `aufnahme & tastenkürzel`, moved from System: hold/toggle, length, pauses, sounds. Then the mode cards. The System read-only hotkey table is removed, because recorders and keycaps already live here, so the split task is gone.
- *modelle* (quick): processing selector, caption and stored-choices note, then one status row per path card (pill only), then CTA `modelle öffnen` (`macwindow`). Keep the existing `.task` adopt/refresh here unchanged. Move the OpenAI key entry to the hub; it leaves the transient popover.
- *wörter*: identity, begriffe, ersetzungen (current `VocabularySettingsView` minus Memory/Mail), plus one status row `gedächtnis: an/aus · öffnen`.
- *gedächtnis* (quick, replaces `ArchiveSettingsView`): pills for archiv, Memory and Mail, a `gedächtnis & privatsphäre öffnen` CTA and `verlauf öffnen`.
- *app*: Accessibility → installation & start → einrichtung → updates → über & lizenzen → sauber entfernen.

**Hub 1, `modelle`**: reuse `LocalModelsWindowController` (lifetime and notification kept). New root `ModelsHubView`, one `ScrollView` with `.id(path)`, top to bottom:
1. Header (BrandMark + `modelle`).
2. `verarbeitung` card (shared view extracted from `ModelsSettingsView.processingCard`).
3. Path-exclusive cards from `path.modelsCards`:
   - online: `OnlineExtrasSection`, `OpenAIKeySection`, `RecommendedModelOfferBanner`;
   - local: `LocalASRSettingsSection` (Apple Speech/Moonshine are now in the window, which closes DESIGN's open item), then Whisper, then sprachmodell (installed, aktuelle generation, ältere generationen collapsed, zu groß für diesen Mac collapsed, Hugging Face, eigene URL).
4. `gedächtnis-modell` (embedding), shown on both paths with a caption saying it is not part of the provider choice.
5. `dieser Mac`.

Move the `localASRManager.refresh` read-only task here, local path only.

**Hub 2, `gedächtnis & privatsphäre`**: reuse `ArchiveWindowController` (title `rede gedächtnis & privatsphäre`). New root `MemoryPrivacyHubView` with `RedeTabBar` facets **übersicht · verlauf · gedächtnis · protokolle**. Each facet gets its own `ScrollView` with `.id(facet)`. `.openArchiveWindow` takes an optional facet `object` for deep links (recents `alle anzeigen` opens verlauf).
- übersicht: consent summary, one row each for archiv, Memory, Mail, feldtext (per mode) and protokolle. Each row shows state, where content goes on the active path, and a jump.
- verlauf: entries, with `DictationStatsSection` collapsed on top.
- gedächtnis: Memory master (moved from Vokabular), then `MailMemorySettingsSection` verbatim, then learning toggle.
- protokolle: `PasteContextSection` and `ImprovementSection`, both with their clear actions rendered.

**Shared window constant**: `HubWindow.defaultSize 600×700` and `minSize 540×580`, defined once. Set the NSWindow `minSize` from it and remove the SwiftUI `.frame(min…)` duplicate.

## 2. File ownership and reuse
- **New, pure, no UI**:
  - `Features/Shared/Controls/LocalModelCatalogPresentation.swift`: groups (installed/current/older/tooLarge), fit line, evidence statements, disabled reasons. Uses `displayOrdered` inside the current group; never reads `qualityRank`.
  - `Services/LlamaCppModelPresentationMetadata.swift`: id → family, generation, added date. A lookup table only; `Model` is unchanged.
- **New views**: `Features/Hubs/ModelsHubView.swift`, `Features/Hubs/MemoryPrivacyHubView.swift`, `Features/Settings/ModelManagementRow.swift` (one row for Whisper, GGUF and embedding, extending the `ModelSelectRow` idiom), `Features/Settings/ModelsQuickView.swift`, `Features/Settings/MemoryQuickView.swift`, `Features/Settings/DictationBehaviorSection.swift` (moved out of `SystemSettingsView`), `Features/Shared/Motion.swift`.
- **Edit**: `SettingsContentView`, `MenuBarView` (quick strip, footer, gear dot), `SystemSettingsView` (renamed to the app tab), `VocabularySettingsView`, `ModelsSettingsView` (becomes the quick view or is deleted), `LocalModelsView` (migrated into the hub, then deleted), `ArchiveWindowView` (migrated, then deleted), `WhisperModelsSection`, `LocalModelBadgeRow`, `PopoverControls` (InfoDisclosure AX, pill tokens), `RedeTabBar`, `ModeCardView`/`ModeCardAdvanced`, `AccessibilityPermissionSection`, onboarding steps and VM, `RecordingPillController` (announcements only), the two window controllers.
- **Do not edit**: `ProcessingPath` semantics, `AppState` adoption, `LlamaCppModelCatalog` data and blurbs, the stores, `RecordingPillPanelGeometry`, `LiquidGlass` gating.

## 3. Phased change order (build after every phase)
1. **Shell and scroll (B1, E4-names).** Per-tab `ScrollView` with `.id(tab)` inside `SettingsContentView`; deep links go through `ScrollViewReader.scrollTo`. Set up the five-tab bar and the shared window constant. Names: `modelle` and `gedächtnis & privatsphäre` used identically in title, heading, buttons and AX.
2. **Models hub (A1, A3, A5, A6, E4).** Build `ModelsHubView` and `ModelManagementRow`.
   - Leading green check means *active* only. Installed shows as text (`geladen · 7,2 GB`).
   - The verb is `nutzen` everywhere. Deactivate becomes `nicht nutzen`: same action, new label.
   - Whisper `nutzen` in every surface calls `LocalASRSettingsModel.choosingWhisperModel`, which fixes `WhisperModelsSection.swift:81`.
   - Every type gets delete. Reload means the existing re-check, not a new download API.
   - Rows render a facts line (family · generation · params · quant · size · license · `hinzugefügt <datum>`) instead of `blurb`.
   - Fit line: `passt gut / knapp / zu groß für deine N GB · ~X GB RAM (geschätzt)`.
   - A disabled `laden` always states why (`braucht X GB frei`).
   - Evidence uses a neutral outlined pill, never green: `lädt und läuft · llama.cpp bNNNN · datum · kein qualitätsurteil`. Rewrite cases show as a separate neutral line, never hidden. The recommendation card requires a non-nil basis string, otherwise it is absent.
3. **Memory/privacy hub (B3, C2, C3, B4 data words).**
   - Memory master caption itemises: verlauf (90 tage, nur text), wörter lernen, schreibbeispiele (30 tage/300), mail-gedächtnis plus a one-time ~146 MB model download with no content.
   - Archive toggle shows a permanent line: `aus pausiert: lernen, gedächtnis-vorschläge`. The learning toggle shows `braucht verlauf` when it is inert.
   - Render `clearButton` in `PasteContextSection` and `ImprovementSection` via `DestructiveClearButton` with scope copy. The verlauf clear dialog names what stays (protokolle, Mail).
   - Archive header: drop `nichts verlässt deinen Mac`. Add a data-flow line at `neu umschreiben` (active provider).
4. **Consent at the controls (C1).**
   - Accessibility card and `PermissionsStepView` add: `… und lässt rede den feldtext lesen, wenn ein modus „feldtext einbeziehen“ nutzt.`
   - The per-mode toggle is renamed from `fensterkontext` to `feldtext einbeziehen`, with a path line: on this Mac / goes to OpenAI.
   - Effective-state chip `feldtext` (`text.cursor`) on rewrite cards only when the flag is on and AX is granted.
   - Mode `memory nutzen` renders effective off and disabled with the reason when the global gate is off. The stored value is untouched (the getter is effective, the setter is unchanged).
   - Identity card loses `bleibt lokal`.
5. **Setup parity (F1).**
   - `ModelsStepView` local path reuses `LocalASRSettingsContent` engine rows.
   - The `canAdvance(.models)` local branch uses `appState.localTranscriptionReady` (engine-aware) instead of `selectedLocalModelIsInstalled`.
   - The recap derives per-mode rows from `AppStateReadiness`. CTAs are `weiter`.
   - Online copy never names Whisper (`OpenAI-Transkription`). The `offline aktiv` and `kein server` lines reuse `LocalASRSettingsCopy.secureLocalProcessing`. The `.indigo` step accents become `RedeBrand.violet`.
   - The ExtrasStep Memory sentence is made true (download disclosed; `aus` does not erase).
6. **Status and actions (D2, E3).**
   - Footer pill derives from readiness: `.ready "läuft"` only when there are no issues, else `.warning "eingeschränkt"`.
   - Gear dot: AX orange beats update blue, and the help text names both.
   - `angepasst` becomes a `.muted` pill `eigene anweisung`.
   - Fix the double negative in `AppStateReadiness.swift:44,104`.
   - One copy-only phrase across popover, pill and AX: `liegt in der zwischenablage`.
   - Root `.tint(RedeBrand.violet)` on the popover, hubs and wizard. `PopoverActionButtonStyle(.primary)` and `GlassProminentButtonStyle` switch from `Color.accentColor` to violet.
7. **AX, type and motion (E1, E2, D1-partial).**
   - `Motion.swift` adds `.redeAnimation(_:value:)` and `withRedeAnimation`, which read `accessibilityReduceMotion`. Replace every `withAnimation`/`.animation` in Features/Views/App. The waveform meter is exempt (essential).
   - `InfoDisclosure` gets `.accessibilityValue(offen/zu)`. Mode toggles get the label `<modusname> aktiv`. Every icon-only button gets an explicit label. Decorative symbols get `.accessibilityHidden(true)`. The hidden recorder `übernehmen` is AX-hidden while invisible.
   - `RedeTabBar` gets ⌘1–5.
   - Floors: no text below 10pt (pill text 10.5, tab labels 10.5 with scale ≥ 0.9). Icon and chip-remove hit areas are at least 24×24 via frame and `contentShape`.
   - Pill: post an `AccessibilityNotification.Announcement` on error, copy-only and variant appearance. Keep the last error as one 10.5pt line in `WorkflowActivityStatus` until the next run.
   - Archive single-entry delete gets a `confirmationDialog`.
8. **Copy and glossary sweep (B4).**
   - One noun per concept: `verlauf` (stored dictations), `feldtext`, `app-protokoll` (replaces `kontext · wo du diktierst`), `lernen` (one name), `modelle` (one window name), `nutzen` (one verb), `eigene anweisung`.
   - Fix stale comments (`340pt`, `Ollama`, `spoken punctuation`).

## 4. Codex non-visual patches (bounded, separate lane, before the phase that renders them)
- **NV-1 (A2, before phase 2):** in `LocalModelManager`, replace `try?` with a typed `HuggingFaceFeedState {idle, loading, ok(Date,count), empty(Date), offline, failed}`. Set `didFetchHuggingFace` only on success, so a failed first fetch retries on the next open. Expose the API date per live row. Query, authors and quants are unchanged. The UI renders three distinct states with retry, labelled `nur ggml-org · Q4_K_M · zuletzt geprüft <zeit>`. Fix the docs sentence in `local-models.md`.
- **NV-2 (E2, optional):** a `MemoryStore` un-denylist call for a one-step `rückgängig` after removing a term or replacement. If it is not delivered, keep removal as is and record the exception.

## 5. Acceptance criteria per audit ID
| ID | Done when |
|---|---|
| A1 | In the hub, Gemma 4/Qwen3.8/Qwen3.5 render above Gemma 3/Qwen3. Installed models sit outside any disclosure. Grouping ignores `qualityRank`. Every row has source and date. Older installed models remain deletable. |
| A2 | NV-1 merged. Offline, error and empty are visibly distinct. Live rows show org, quant and date. |
| A3 | No green on evidence. No rendered quality adjective (blurbs not shown). The recommendation card can't render without a basis. |
| A4 | **Exception (owner):** adoption and durable deactivation are unchanged. The UI uses `nicht nutzen`, with an InfoDisclosure saying the first installed model may be picked again. |
| A5 | Check means active only. `nutzen` in hub, tab and wizard yields identical settings (via `choosingWhisperModel`). Delete and re-check exist on every type. |
| A6 | Every row has a fit line with `(geschätzt)`. Every disabled `laden` has a reason. Token budget appears only where a per-artifact value already exists; otherwise this is a recorded exception. |
| B1 | Tab switches never inherit scroll (`.id(tab)`). Key entry lives in a stable window. One name per destination. Window minimum defined once. |
| B2 | No dictation behaviour in the app tab. Hotkeys are edited where they are shown (modi). Cross-links are buttons. |
| B3 | Every dependent switch shows its dependency. The archive-off effect is visible before toggling. |
| B4 | A grep for retired strings (`fensterkontext`, `kontext · wo du diktierst`, `aktivieren`, `deaktivieren`, `transkriptions-archiv`, `lokale modelle`, `angepasst`, `korrekturlernen`) returns no UI string. |
| C1 | Permission step and card name feldtext reading. The toggle shows the destination per path. The chip shows the effective state. **Exception:** the privacy-gate test is waived by the owner; the default is unchanged pending the owner. |
| C2 | The master copy lists every effect, including the download. A mode Memory toggle never reads `an` while inert. |
| C3 | Both logs are clearable with scoped copy. **Exception:** window titles stay shown pending the owner, recorded in DESIGN.md. |
| D1 | Announcements are posted, and the last error stays readable after the capsule is gone. **Exception:** keyboard variant choice needs a key panel, which would steal focus from the paste target; this is an owner decision. |
| D2 | No ready signal next to a not-ready signal. One copy-only phrase. |
| E1 | All non-essential motion goes through the wrapper. Labels, disclosure state and ⌘1–5 are in place. **Exception:** VoiceOver speech is unmeasured. |
| E2 | Type and hit floors are met (grep for `size: [7-9]` returns zero in Features). **Exception:** rendered contrast and dark mode are measured visually only (previews), not by instrument. |
| E3 | Violet primary everywhere. DESIGN.md states the rule. **Owner veto:** reverting to the system accent is a one-line change. |
| E4 | DESIGN.md is reconciled by the docs worker. Single archive delete is confirmed. Stale comments are fixed. |
| F1 | A local wizard completes with Apple Speech and no Whisper. Gate, recap and popover banner agree. No wizard sentence contradicts DESIGN.md. |

## 6. Validation (no functional tests)
- Compile-only build of the existing scheme after every phase. Zero new warnings in touched files.
- `#Preview` blocks with synthetic `AppSettings` and fixture models only. No Keychain, network, stores, Mail or history. Inspect hubs and popover tabs on both paths, in light and dark, at Dynamic sizes and with Reduce Motion.
- Static greps:
  - `qualityRank` in `Features/` = 0;
  - `.glassEffect` or `#available` outside `LiquidGlass.swift` = 0;
  - `.font(` inside `Button` labels = 0;
  - raw `withAnimation(` outside `Motion.swift` = 0;
  - retired terms = 0;
  - `adoptInstalledLocalModelsIfNeeded` call sites unchanged (diff check).
- A diff review confirms that no `appSettings.*` write was added, apart from the routed `choosingWhisperModel`.
- Not allowed: no tests written or run, no recordings, inference, downloads, benchmarks, model or network calls, no Mail UI, no private data.

## 7. Risks
- Moving the key card and local cards changes *when* local model state is read. Keep the hub's local-only `.task` guards so online never reads local state.
- Facet-scoped scroll in the hub may reset Mail manage expansion. Keep `MailMemoryManageView` state where it is today.
- 5-tab width with `gedächtnis`: check truncation in previews before shrinking the type.
- Violet `.tint` changes toggle and segmented colour app-wide: visible, but reversible.
- The docs worker runs after the implementer and updates DESIGN.md's tab definition, hubs, glossary, E3 rule and exceptions. Public website: no changes.