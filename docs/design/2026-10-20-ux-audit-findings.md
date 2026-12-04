> Reviewed detailed findings, 2026-10-20. Read [final coverage and completion](2026-10-20-audit-completion.md) for additional finding F1, the C3 extension, and the revised sequence. Product directions remain proposals. No product changes were made.

# rede design audit: read-only UX and design review

**Scope.** I inspected `/Users/jasonrinnert/Entwicklungsprojekte/rede-design-audit-20261020` (version 1.2.0 build 4, `RedeMac/project.yml:14-15`) with Read, Grep and Glob only. Commit `cd3d9e5` and the four filenames found in the installed executable come from the brief; I did not re-check them. There were no screenshots, GUI, tests, network or Keychain access.

**Evidence tags.**
- **[S]** source-proven: I read the file and line.
- **[I]** inference that needs a visual, VoiceOver or pointer check.
- **[U]** unverified.

No visual scores are given. The two skills' generic advice (serif display type, warm single accent, "no purple") is overridden by the binding DESIGN.md: violet/lime, SF Rounded, glass only on floating chrome.

## 1. Executive summary

- **The catalog doubt is justified, but the cause is presentation and discovery, not only stale data.** [S] The four new entries exist (`LlamaCppCurrentModels.swift:7-88`). They are appended after eight legacy rows (`LlamaCppModelCatalog.swift:169`), shown unsorted (`LocalModelsView.swift:214-216`) inside a collapsed disclosure (`:123`), with no generation, date or status. The secondary discovery feed can surface qualifying newer repos, but does not systematically track new releases (see A2). The "empfohlen" path is dormant, so a first-time local user gets a 12-row list with no guidance (A3).
- **Three P1 findings:**
  - A1: new models are buried.
  - A2: the live feed cannot reflect freshness and fails silently.
  - C1: Accessibility consent is described as paste-only, while two seeded modes read field text by default.
- **Root cause across the app:** one concept is shown with different markers, verbs and words on different surfaces. Examples are "active", "installed", "kontext", "archiv" and "nutzen". Settings are spread across a transient popover plus two windows.
- **Recommendation:** Direction D2 (hub windows) as a stepping stone toward D3 (one native settings window). Phases 1 and 2 are identical under every direction, so they carry no regret.
- **What already works and should be copied:**
  - The Apple Mail consent pattern (`MailMemorySettingsSection.swift:38-147`): independent switches, retention caption next to the switch, an explicit manage gesture, Trash instead of delete.
  - The single-marker `ModelSelectRow` (`SettingsPrimitives.swift:144-181`).
  - The secure-field guard (`AppState.swift:2131-2136`).
  - The exclusive-provider implementation (`ProcessingPath.swift`).

## 2. Current workflow map (actual navigation and windows)

| Surface | How reached | Facts [S] |
|---|---|---|
| Status item | Always | Template icon. Idle, recording and processing show a pulsing dot; success and error show a badge. Tooltip text only (`MenuBarStatusController.swift:71-90`). Click toggles the popover. |
| Popover | Status item | `NSPopover` `.transient`, 410×500 (`RedeMacApp.swift:38-39`); settings page min height 600 (`MenuBarView.swift:66`). |
| Popover, main | Default | Header with gear. The gear dot is orange for missing Accessibility, else blue for an update (`:162-173`). Banners: install, Accessibility, readiness. Mode rows, up to 3 recents, footer ("läuft" pill, update hint, "beenden"). |
| Popover, settings | Gear | Back, five `RedeTabBar` tabs (modi · modelle · vokabular · archiv · system), footer (`SettingsContentView.swift:10-19`). |
| Popover, workflow | Mode start | Recording, processing, done, error and variant hint. |
| Reset on close | Any close | `popoverDidClose` resets to main (`RedeMacApp.swift:227-237`). |
| "rede modelle" window | Buttons in Modelle tab, mode editors, wizard | 560×660, min 520×480 (SwiftUI min 540×580). Whisper, GGUF and embedding. Opening it closes the popover (`:119-125`). |
| "rede archiv" window | Archiv tab, "alle anzeigen", suggestion nudge | Facets: verlauf · diktate · kontext · verbesserungen. |
| "rede einrichten" window | First run, System tab, setup nudges | 660×700, 10 steps, "später" escape. |
| Floating pill | Hotkey or mode start | Capsule. Cancel flash. Live card 340 pt. Error capsule hides after 4.2 s. Copy-only card 340 pt, 18 s timer. Variant card 620 pt until dismissed (`RecordingPillController.swift:119,148`). |
| Cross-links | n/a | Notification posts that close the popover. Several are plain sentences with no button (B2, E4). |

## 3. Coverage matrix

See the [completed source coverage matrix and native limitations](2026-10-20-audit-completion.md#1-refreshed-coverage-matrix).

## 4. Local model catalog: what I verified

- **Entries.**
  - `models` is 8 legacy rows (Qwen3 1.7B/4B/8B/14B/32B, Gemma 3 4B/12B/27B) plus `currentModels` (`LlamaCppModelCatalog.swift:24,169`).
  - `currentModels` is Qwen3.5 4B/9B (publisher `unsloth`) and Gemma 4 E2B/E4B (Q4_0, `ggml-org`), all revision-pinned with `qualityRank: 0`.
  - Their metadata comment says "verified on 2026-10-19" (`LlamaCppCurrentModels.swift:4`).
  - I cannot check upstream, so whether newer families exist is [U].
- **Evidence.**
  - Only two benchmark records exist (`LocalRewriteBenchmark.swift:43-54`).
  - Gemma 4 E4B Q4_K_M (8/8, not a current publisher artifact) matches no catalog row, because the catalog's E4B is Q4_0.
  - Qwen3.5-4B has 7/8, so `canRecommend` is false.
  - Therefore `recommendedModel()` returns nil for every catalog row. This matches docs/local-models.md:143-157.
- **Ranking.**
  - `qualityRank` is documented as a legacy discovery order (`LlamaCppModelCatalog.swift:17-19`).
  - It still drives three things: installed-list order (`LocalModelManager.swift:94`), the live-feed order (`HuggingFaceModelService.swift:52,121`), and, via `.first`, auto-adoption (A4).
- **Doc drift.** `LocalModelManager.swift:64` still says "best-quality catalog entry"; the code now selects by warm-median speed (`SystemCapabilities.swift:54-57`).

**Proposed five-concept model state.** Shown per row with a fixed order and no combined adjectives. "Active" stays a single marker on the installed row.

| Concept | Meaning | Example content |
|---|---|---|
| Installed | File on disk, manifest-verified | size, source, install date |
| Available | Catalog row not installed | family, generation, source (curated, pinned) or live feed, upstream status (offered, withdrawn, unknown) |
| Compatibility | Fit for this Mac | RAM estimate vs this Mac, disk, served token capacity (measured or estimated), minimum runtime build |
| Evidence | What was tested, on which exact artifact | "lädt und läuft · llama.cpp b9360 · date · kein Qualitätsurteil" or "nicht lokal geprüft"; neutral style |
| Freshness | How current the information is | catalog date, per-row "added", live-feed "zuletzt geprüft" plus ok, offline, error or unchanged |

Chronology is not quality. Labels must say "Generation", never "besser".

## 5. Findings (19, grouped by root problem)

### Group A: local model system

**A1 · P1 · [S] Newer bundled models are buried and nothing states generation, date or status.**
*Anchors:* `LlamaCppModelCatalog.swift:24,169`; `LlamaCppCurrentModels.swift:7,26`; `LocalModelsView.swift:123,130-132,214-216`; `LocalModelManager.swift:94`.
*Consequence:* The window lists Qwen3 1.7B, Gemma 3 4B and so on in ascending legacy rank, then Qwen3.5 and Gemma 4 last, all behind "alle modelle anzeigen". An installed Qwen3.5 sorts below any installed Qwen3. "Qwen3 appears first" is the predictable reading.
*Improve:*
1. Preserve the installed-model list outside the disclosure (already implemented).
2. Group available models by family, newest generation first, with source and an "added <date>" label.
3. Collapse older generations but keep them downloadable.
4. Sort by declared metadata (family, generation, size), never `qualityRank`.
*Accept:*
- Gemma 4 and Qwen3.5 render above Gemma 3 and Qwen3 in "available".
- Installed rows are visible without opening a disclosure.
- Display order and grouping are independent of `qualityRank`. Automatic adoption remains unchanged in this presentation-only phase; see A4 for the separate behavior decision.
- Every row shows source and an added or verified date.
- Older installed models stay listed and individually deletable.

**A2 · P1 · [S] The discovery feed does not track release freshness, and error and empty states are conflated.**
*Anchors:* `HuggingFaceModelService.swift:9,34-53,59,61-63,85,111,117,121`; `LocalModelManager.swift:169-182`; `LocalModelsView.swift:152,167-174`; docs/local-models.md:133-135.
*Consequence:*
- Only `ggml-org` is queried. An `unsloth` repo cannot appear through this query; qualifying newer `ggml-org` repos can appear.
- Only filenames containing `q4_k_m` qualify, so Q4_0 builds are excluded.
- The pool is the top 16 by download popularity, then re-sorted by `Int(params*2)`. The largest model leads, not the newest.
- `try?` turns network, HTTP and decode errors into `[]`, and `didFetchHuggingFace = true` is set anyway (`:181`). An offline first open never retries, and the UI says "keine zusätzlichen modelle gefunden (oder offline)".
- Live rows use mutable `resolve/main`, while curated rows are revision-pinned. Live rows still have the LFS SHA-256; changed file bytes fail verification. Custom URL downloads lack that checksum guarantee.
- Docs promise "newly published models without an app update".
*Improve:*
1. Label the feed as a secondary source: "nur ggml-org · Q4_K_M · zuletzt geprüft <time> · ok/offline/fehler/keine neuen".
2. Show distinct empty and failed states, with retry.
3. Show API dates; do not size-sort.
4. Widening authors or quants is a trust and security decision for the owner, not a UI fix.
*Accept:*
- Offline, HTTP error and empty are three visibly different states.
- A failed first fetch retries on the next open.
- Each live row shows org, quantization and a date.
- The docs sentence is true or removed.

**A3 · P2 · [S] Evidence labels over-signal, and the dormant recommendation is speed-ranked.**
*Anchors:* `LocalModelVerification.swift:21-24`; `LocalModelBadgeRow.swift:11-17`; `LocalRewriteBenchmark.swift:22-27,43-54`; `SystemCapabilities.swift:49-72`; `LocalModelsView.swift:283,350`; `LlamaCppModelCatalog.swift:40,58,94,112,130,148,166`; docs/local-models.md:143-157.
*Consequence:*
- Any benchmark record becomes `.loadTested`, so Qwen3.5-4B (7 of 8 internal cases) shows the same green "lokal geprüft" pill as a clean pass. Green means ready or success in DESIGN.md.
- If a record later passes, the card picks the fastest warm median on one M3 Max / 48 GiB workload and titles it "empfohlen für deinen Mac".
- Legacy blurbs make quality claims ("Spitzenqualität", "exzellente Texte", "sehr stark im Deutschen"). These contradict docs ("no entry is promoted") and DESIGN.md:274-275 ("nothing new is claimed" about older rows).
*Improve:*
1. Give evidence its own neutral, outlined style.
2. Keep the existing honest tooltip text as the visible detail.
3. Any future recommendation names its measurement basis, or stays off.
4. Replace legacy blurbs with verifiable facts (family, parameters, license, size).
5. Show neutral, dated evidence details, including adverse synthetic-case counts when useful; do not turn them into marketing accuracy or quality claims.
*Accept:*
- No green or ready styling on evidence.
- No quality adjectives on any row.
- A recommendation card cannot render without naming its measurement basis.
- Blurbs contain only verifiable facts.

**A4 · P2 · [S] A hidden rank decides which model is adopted, and "deaktivieren" is not durable.**
*Anchors:* `LocalModelManager.swift:94`; `AppState.swift:1644-1665`; `LocalLLMModelPicker.swift:37-41`; `ModelsSettingsView.swift:56-61`; `LocalModelsView.swift:236-241,257-259`.
*Consequence:*
- After "deaktivieren" or deleting the active model, opening the Models tab in local mode runs `adoptInstalledLocalModelsIfNeeded`. It selects `llamaCppInstalled.first`, which is the highest legacy rank.
- An implicit quality ranking silently picks a model, and new or custom rank-0 models always lose.
- The deactivation is undone without notice.
*Improve:*
1. Adopt automatically only when exactly one model is installed.
2. Otherwise show a calm "wähle ein modell" state.
3. Make "kein modell gewählt" a stable, valid state.
4. Any adoption shows a dismissible note saying what was chosen and why.
This is a behavior change and needs an owner decision. It must not rewrite valid saved selections.
*Accept:*
- Deactivation survives tab changes and relaunch.
- No rank field participates in selection.
- Every adoption produces a visible note.
- Existing valid selections never change.

**A5 · P2 · [S] The same state has different markers and verbs on five surfaces.**
*Anchors:* `LocalModelsView.swift:221-223,235-249,303`; `SettingsPrimitives.swift:152,172`; `ModelsSettingsView.swift:168-169,302`; `WhisperModelsSection.swift:58-60,79-87`; `LocalASRSettingsModel.swift:209-214`; DESIGN.md:123,196-200.
*Consequence:*
- The green check means installed in the window (every installed row) but active in the Models tab.
- Verbs differ: "aktivieren/deaktivieren" in the window, "nutzen" in the tab, "gewählt" on the LLM pill.
- Window "nutzen" for Whisper only sets the model id. The tab version also clears the Apple Speech or Moonshine choice (`selectedLocalASR = nil`). So clicking "nutzen" in the window can leave another engine active.
- GGUF rows have no reload button, though DESIGN.md requires one for every model type.
*Improve:*
1. Use one row component for Whisper, GGUF and embedding.
2. The leading marker means active only; show installed as text.
3. Use one verb, one destructive icon and a reload on every type.
4. Route Whisper selection through `choosingWhisperModel`.
*Accept:*
- A model row never shows a green check unless it is active.
- "nutzen" yields identical settings from the tab and the window.
- Every installed model type has delete and reload.

**A6 · P2 · [S]/[I] Compatibility (RAM, disk, token capacity) is invisible or inconsistent.**
*Anchors:* `LocalModelsView.swift:130-132` vs `146-149`, `269-337`, `321`; `SystemCapabilities.swift:38-47`; docs/local-models.md:164-166.
*Consequence:*
- Fit filtering applies only to the live list. The curated list offers the 32B model on small Macs with an enabled "laden".
- Only disk gates "laden", and the disabled state gives no reason.
- RAM estimate, served token budget (4,096 by default; measured for one artifact) and minimum build exist in data but never in the UI.
- Together with A3, first-run local users get neither a recommendation nor any fit signal.
*Improve:*
1. Show one compact facts line per row: "passt komfortabel/knapp/zu groß für deine X GB · ~Y GB RAM geschätzt · textfenster 4.096 (geschätzt)".
2. Keep "zu groß" rows reachable in a collapsed group, with the reason.
3. Disabled "laden" always states why.
4. Use a name for the window that does not reuse "kontext" (see B4).
*Accept:*
- Every row carries a fit statement.
- No disabled primary action lacks a reason.
- Estimated and measured values are visibly distinct.

### Group B: information architecture

**B1 · P2 · [S]/[I] Settings live in a transient 410 pt popover, and window hops lose the user's place.**
*Anchors:* `RedeMacApp.swift:36-41,119-141,227-237`; `MenuBarView.swift:63-66`; `OpenAIKeySection.swift:119-135,151-177`; `LocalModelsWindowController.swift:36,44-46`; `ArchiveWindowController.swift:32,41-43`; `LocalModelsView.swift:46`.
*Consequence:*
- All configuration lives in a `.transient` popover that closes on any outside click and resets to main on close.
- API-key setup means opening platform.openai.com in a browser, copying, and returning. The typed field state is probably lost [I], because the settings subtree is rebuilt.
- Opening the models or archive window closes the popover, so the user loses their tab.
- Window titles ("rede modelle", "rede archiv") differ from in-window headings ("lokale modelle", "transkriptions-archiv").
- The SwiftUI minimum (540×580) overrides the window `minSize` (520×480).
*Improve:* See §7. Move dense tasks to stable windows, remember the last settings destination, and use real links instead of sentences.
*Accept:*
- Leaving for a browser and returning restores the same destination.
- One window name per destination, used in title, heading and button.
- The window minimum is defined once.

**B2 · P2 · [S] The System tab bundles nine unrelated sections and splits the hotkey task.**
*Anchors:* `SystemSettingsView.swift:27-54,201-242,237-240`; `ModeCardView.swift:104`.
*Consequence:*
- System holds permissions, install and start, hold/toggle, recording length, pause trimming, sounds, onboarding re-run, updates, licenses and cleanup.
- Hold/toggle lives in System, recorders in Modi, and the System list is read-only. The only route is the sentence "ändern kannst du … im tab modi", with no button.
- Dictation behavior (length, pauses, sounds) is filed under "system".
*Improve:* Regroup by task. "Diktat" gets hold/toggle, a hotkey overview with a working "bearbeiten" link, length, pauses and sounds. "App" gets permissions, install and start, updates, about and licenses, cleanup.
*Accept:*
- The hotkey overview links to the exact mode recorder.
- No dictation-behavior setting sits in the app-plumbing group.

**B3 · P2 · [S] Vokabular is a privacy console under a vocabulary name, and the Archiv↔Memory coupling is invisible.**
*Anchors:* `VocabularySettingsView.swift:21-26,202-275`; `MailMemorySettingsSection.swift:38-45`; `AppState.swift:522,554,591,603,648-651`; `ArchiveSettingsView.swift:37-50`; DESIGN.md:28.
*Consequence:*
- One tab holds the Memory master, three Mail cards, identity, terms, replacements, fuzzy correction, learning suggestions and two destructive clears.
- `archiveEnabled` has five writers.
- `isImprovementDetectionEnabled` reads false whenever archive is off, even if stored on (`:648`). Turning off the Archiv-tab switch therefore silently disables learning and memory readiness, and the Archiv card's copy never says so.
*Improve:*
1. Split by intent: "Wörter" (terms, replacements, identity) and "Gedächtnis & Privatsphäre" (archive, memory, Mail, context log, clears).
2. Replace silent coupling with a visible dependency line ("braucht archiv").
Names are working titles.
*Accept:*
- Every switch whose effect depends on another shows that dependency.
- Turning archive off shows which features it pauses before it applies.

**B4 · P2 · [S] Terminology collisions (see §6).**
*Anchors:* `ModeCardAdvanced.swift:67,79,120`; `OnlineExtrasSection.swift:109`; `PasteContextSection.swift:15`; `ArchiveWindowView.swift:83`; `VocabularySettingsView.swift:51,264`.
*Consequence:* "kontext" names six different things, several of which read other apps' content. "archiv", "verlauf", "diktate" and "transkriptionen" overlap, as do four verbs for "make active". This lowers trust exactly where consent matters.
*Improve:* Adopt a one-page glossary (proposal in §6) and apply it to labels, window titles, accessibility labels and DESIGN.md. No new brand voice is needed; lowercase rede voice stays.
*Accept:* Each glossary term maps to exactly one concept in UI strings, and a grep for retired terms returns nothing.

### Group C: privacy and consent

**C1 · P1 · [S]/[I] Accessibility is explained as "paste", yet two seeded modes read field text by default.**
*Anchors:* `AccessibilityPermissionSection.swift:24-30`; `OnboardingViewModel.swift:107-108`; `ModeConfig.swift:313-324`; `AppState.swift:1162-1178,1551-1556`; `RewritePromptContext.swift:43,51-60`; `ModeCardAdvanced.swift:118-126`; agent.md:112.
*Consequence:*
- The permission copy says only "direktes einfügen". E-Mail and Prompt modes are seeded with `useAutomaticFieldContext: true`, and a migration forced that on once for stored modes.
- One capture gate is that per-mode flag (`:1555`). The toggle sits three levels deep (card, editor, "erweitert") with no data-flow note.
- The source conditionally adds captured field text to the rewrite context used for online requests. This audit did not inspect a real outbound payload or establish that any private text was transmitted during this session.
- agent.md:112 requires field context to stay opt-in and clearly described. Whether the OS grant counts as the opt-in is the owner's call. The UI never says it.
*Improve:*
1. Put one honest sentence at the permission step and on the Accessibility card: it also lets rede read the field text for the modes where "fensterkontext" is on.
2. Add a data-flow line at the toggle (on this Mac, or sent to OpenAI when online).
3. Show an effective-state chip on mode cards.
4. Pattern: copy the Apple Mail card.
5. The default for new installs is an owner decision. Do not flip stored values.
*Accept:*
- Permission step and card name the reading.
- The toggle shows where text goes for the active path.
- No stored per-mode value changes.
- A privacy-gate test pins the decision.

**C2 · P2 · [S] The Memory master bundles several consents and an automatic download, and per-mode toggles hide their effective state.**
*Anchors:* `AppState.swift:553-576,578-596`; `ExtrasStepView.swift:104,112-115`; `ModeCardAdvanced.swift:128-148`; `AppState.swift:2261-2263`; DESIGN.md:151-157,269-275; docs/local-models.md:176.
*Consequence:*
- One switch turns on archive, vocabulary memory and semantic mail memory, and starts an embedding-model download from Hugging Face.
- The onboarding copy says "nichts geht online". This model-download path is network traffic, not an upload of dictated content; its network effect should be disclosed clearly.
- Per-mode "memory nutzen" shows its own stored flag, though retrieval also needs the global gates.
*Improve:*
1. Show an itemised explanation next to the existing switch: archive (90 days, text only), vocabulary learning, mail memory (~146 MB model download, no content).
2. Reflect the effective state on mode cards.
3. Correct the onboarding sentence.
*Accept:*
- The switch's copy lists every effect, including the download.
- A mode toggle never reads "an" when the global gate makes it inert.
- Nothing is enabled that the user did not see listed.

**C3 · P2 · [S] The context log has no reachable clear action, and its posture contradicts the Mail coverage card.**
*Anchors:* `PasteContextSection.swift:11-29` vs `73-81`, `171-176`; `AppState.swift:609-611,641,2121-2145,2301-2317`; DESIGN.md:428-429.
*Consequence:*
- `clearButton` is defined but never rendered, so `clearPasteContexts()` is unreachable.
- "archiv löschen" does not touch the log, which stores app names and window titles.
- Entries are recorded only while archive is on, so switching archive off leaves old titles visible with no way to delete them.
- The Mail "zuletzt gelesen" card deliberately shows no window titles.
*Improve:*
1. Render the clear button in the facet, using `DestructiveClearButton` or the Trash pattern.
2. Decide whether window titles belong in this view at all.
3. Make the "archiv löschen" dialog say what it does and does not remove.
*Accept:*
- The context log can be cleared from the UI.
- The clear dialog names its scope.
- Window titles are shown or hidden by a recorded decision.

### Group D: run-time feedback

**D1 · P2 · [S]/[I] Pill states are hard to perceive without sight and hard to operate without a pointer.**
*Anchors:* `RecordingPillController.swift:119,148,483-503`; `RecordingPillView.swift:116-125`; `DictationFallbackCard.swift:77`; `RecordingPillVariantChoiceView.swift:36`; DESIGN.md:661-663.
*Consequence:*
- The error capsule disappears after 4.2 s with no persistent record, though eyes-off hotkey runs are the main use.
- `AccessibilityNotification` is posted only after the copy button, not when a failure, copy-only or variant card appears [I: needs a VoiceOver run].
- The panel is non-activating and only becomes key after a click, so a keyboard-only user probably cannot choose a variant [I].
*Improve:*
1. Post a concise announcement on each state change.
2. Provide keyboard choice for variants (1/2, Return, Esc) through the existing key-handling panel.
3. Keep the last error reachable (for example from the popover status line).
*Accept:*
- A VoiceOver user hears each state.
- A variant is selectable and copyable by keyboard alone.
- The last run's error is readable after the capsule is gone.

**D2 · P3 · [S] The popover shows contradictory status and three phrasings of one state.**
*Anchors:* `MenuBarView.swift:125-130` vs `535-537`; `MenuBarView.swift:856,875`; `DictationFallbackCard.swift:36-38`; `RecordingPillView.swift:120`; `MenuBarView.swift:162-173`.
*Consequence:*
- A green "läuft" pill appears beside the orange "modell oder zugang fehlt" banner.
- The gear shows a single dot, with Accessibility hiding the update dot.
- Copy-only reads three ways: "kopiert — liegt bereit", "dein text liegt bereit", "nicht eingefügt — liegt in der zwischenablage".
*Improve:* Make the footer status derive from readiness. Choose one phrase per state in the glossary. Decide the gear's dot priority and show the count.
*Accept:* No simultaneous ready and not-ready signals. One phrasing per state across popover, pill and VoiceOver.

### Group E: design-system quality

**E1 · P2 · [S]/[I] Accessibility semantics need targeted review; overall accessibility failure is unproven.**
*Anchors:* Reduce Motion is read only at `RecordingPillLiveCard.swift:15,54`. A grep finds 52 animation or transition sites in `Features/Views/App`. `InfoDisclosure` is at `PopoverControls.swift:196-225`. Hotkey recorder: `HotkeyRecorderView.swift:63-75`. `RedeTabBar.swift:9-11`. Mode toggle: `ModeCardView.swift:365`. Grep found only three `.keyboardShortcut` uses.
*Consequence:*
- One explicit Reduce Motion read was found in the initial search. This does not establish that every other animation ignores the preference; platform handling remains unverified.
- Several inspected surfaces have no custom accessibility annotations. Native SwiftUI controls can still supply useful semantics; missing modifiers alone do not establish inaccessibility. Icon-only actions and repeated generic labels need targeted review.
- `InfoDisclosure` has no explicit custom expanded/collapsed accessibility value; actual spoken behavior was not tested.
- Every mode's enable toggle is labelled just "aktiv".
- Tabs have no arrow-key or shortcut navigation (a documented trade-off).
- The hidden-opacity "übernehmen" button stays in the accessibility tree [I].
*Improve:*
1. Add a shared Reduce Motion wrapper for all animations.
2. Give every icon-only button an explicit label.
3. Expose `InfoDisclosure` state.
4. Label per-mode toggles with the mode name.
5. Add arrow-key or ⌘1–5 tab navigation.
*Accept:*
- A VoiceOver pass reaches every control with a meaningful label.
- Reduce Motion removes all non-essential motion.
- Tabs and disclosures work by keyboard.

**E2 · P2 · [S]/[I] Legibility depends on very small type, small hit areas and unmeasured colour pairings.**
*Anchors:* Fixed sizes 7–9.5 pt appear 27 times in 16 files (grep count). Tab labels are 10 pt with `minimumScaleFactor(0.8)` (`RedeTabBar.swift:48-50`). The chip remove glyph is 7 pt with `contentShape(Circle().scale(1.6))` (`VocabularySettingsView.swift:398-402`). Variant buttons: `RecordingPillVariantChoiceView.swift:119-129`. Status pills: `PopoverControls.swift:177-193`.
*Consequence:*
- The chip remove target is probably ≈11–13 pt, not the 18 pt its comment claims [I].
- Removing a learned term denylists it permanently, with no undo.
- White text on orange or cyan mode accents, and accent-on-12%-accent, are classic low-contrast pairings [I: measure].
- 10 pt coloured text on 10% tints is similar [I].
- Arithmetic from the DESIGN.md hex (not a visual score): white on `#6E56F8` exceeds 4.5:1, so the active tab is sound.
*Improve:* Set a documented minimum type size and hit-target size. Measure contrast on real screenshots in light, dark, Increase Contrast and Reduce Transparency, and adjust tokens only where it fails. Add undo or a confirmation for term removal.
*Accept:* No interactive target below the documented minimum. Every text and background pair meets AA in both schemes. Term removal is reversible.

**E3 · P3 · [S]/[I] The primary-action colour is undecided and blue is overloaded.**
*Anchors:* `PopoverControls.swift:58,125`; no root `.tint` and no AccentColor asset (grep: none); `RedeTabBar.swift:71`; `MenuBarStyle.swift:27`.
*Consequence:*
- Primary buttons use the user's macOS accent, while tabs, wizard dots and the pill use brand violet.
- Blue also means transcription mode, download and online status, and several banners.
- On non-default system accents, primary buttons change colour with the system setting.
*Improve:* The owner decides whether primary actions follow the system accent or brand violet, and documents it in DESIGN.md. Nothing is rebranded.
*Accept:* DESIGN.md states the rule, and the code follows it everywhere.

**E4 · P3 · [S] Design-doc drift and inconsistent destructive patterns.**
*Anchors:* DESIGN.md:196-200, 382-383, 566-573; `LocalModelsView.swift:24-35`; `ArchiveEntryRow.swift:105-110`; `ArchiveWindowView.swift:3`; `VocabularySettingsView.swift:9-12`; `MenuBarView.swift:63`.
*Consequence:*
- DESIGN.md says GGUF downloads sit behind an inline "weiteres modell laden" picker. The code opens a window.
- DESIGN.md says every model row has reload; GGUF rows do not.
- The models window still lacks Apple Speech and Moonshine (DESIGN.md:382-383, acknowledged).
- Stale comments remain ("340pt", "spoken punctuation").
- A single archive entry is deleted instantly with no confirmation or undo, unlike Mail (Trash) and other clears (dialog).
*Improve:* Reconcile DESIGN.md with the final behavior after the phases below. Use one deletion pattern per data class: Trash with undo for single items, a dialog for bulk.
*Accept:* A doc-versus-code check passes at each phase end. No irreversible single-item delete without confirm or undo.

## 6. Duplicated or conflicting settings and terminology

| Concept | Where it appears | Conflict |
|---|---|---|
| Hotkeys | Modi recorder; System hold/toggle plus read-only list; onboarding read-only; popover badges | Split task, no working link (B2) |
| Local LLM selection | Models tab; every local rewrite-mode editor (`ModeCardView.swift:111-113`); models window | One global value (`selectedLocalLLM`) shown inside "per-mode" editors, with two verbs |
| Whisper selection | Models tab; window; onboarding picker | Window "nutzen" does not clear the engine choice (A5) |
| Archive on/off | Archiv toggle; Memory master; memory-context; improvement; Mail/embedding prep | Five writers, invisible coupling (B3) |
| Clear/delete | Archive, Memory (two buttons), Mail Trash, models, context log (none) | No consistent scope text; one has no path (C3) |
| "kontext" | Mode field `ModeCardAdvanced.swift:67`; "markierten text einbeziehen" `:79`; "fensterkontext" `:120`; "text aus dem aktuellen feld" `OnlineExtrasSection.swift:109`; archive facet `ArchiveWindowView.swift:83`; "zuletzt gelesen" / "kontext · wo du diktierst" `PasteContextSection.swift:15` | Six meanings (B4) |
| History | tab "archiv"; card "transkriptions-archiv"; facet "verlauf"; "diktate" (stats); popover "letzte diktate" | Overlapping nouns |
| Learning | "aus korrekturen lernen"; "lern-vorschläge"; facet "verbesserungen"; "korrekturlernen" in copy | Four names |
| Models window | "rede modelle" (title); "lokale modelle" (heading); "modelle verwalten …"; "weitere modelle"; "modelle laden …" | Five names |
| Make active | aktivieren / deaktivieren; nutzen; gewählt; aktiv | Four verbs (A5) |
| Prompt | "eigene anweisung" (UI); "systemprompt" (tooltip); the mode named "Prompt" | Three names |
| "prüfen" | recheck installed (Whisper); refresh hardware (Memory); wizard CTA "auswahl prüfen" | Three actions |

**Proposed glossary (names are proposals).**
- *Active* is a state marker only.
- Use "nutzen" as the one verb.
- A distinct term for model token capacity is still needed; "textfenster" is only a working proposal and can be confused with an app window.
- "feldtext" names text read from the focused field.
- "fensterinhalt" names reading the window.
- "protokoll" names the destination log.
- "verlauf" is the single noun for stored dictations.

## 7. Design directions (within the existing brand)

**D1: Tighten in place.** Keep five popover tabs and two windows. Fix model rows, vocabulary, consent copy and links.
- *Pro:* lowest risk, no structural DESIGN.md change.
- *Con:* the popover stays the home of the densest tasks (B1 persists).

**D2: Hub windows.** The popover keeps status, modes, recents and quick toggles.
- A "Modelle" hub window becomes the single home for processing path summary, Whisper, local ASR engines, GGUF and embedding.
- A "Gedächtnis & Privatsphäre" hub window combines archive, memory, Mail, the context log, improvements, clear actions and one consent summary.
- System shrinks to app plumbing.
- *Pro:* matches how tasks are done; both windows already exist; privacy gets one honest overview.
- *Con:* more windows to navigate; the "Modelle tab" definition in DESIGN.md changes.

**D3: One native settings window.** A sidebar in SF Rounded with the violet selection tint (`RedeTabBar` tokens).
- Sections: Diktat, Verarbeitung, Gedächtnis & Privatsphäre, App.
- The popover is reduced to status, modes and recents.
- *Pro:* the standard macOS pattern; scales; better keyboard and VoiceOver structure.
- *Con:* largest build; touches DESIGN.md invariants (410 pt popover, five tabs); an accessory app has no main menu for ⌘, unless one is added.

**Recommendation: D2, with D3 as the explicit target IA if the owner agrees.** Phases 1 and 2 below are the same under all three, so starting there carries no regret. Glass remains confined to the popover, pill and wizard root; windows use the existing token surfaces. The final product naming and navigation decision remains with the owner.

## 8. Phased plan (draft, no code)

**Phase 0: Decisions.** Owner decides:
- generation and sort policy, and whether older generations are collapsed by default;
- the evidence vocabulary, and whether any recommendation is shown;
- the field-context default for new installs and the disclosure copy;
- the glossary;
- direction D1, D2 or D3.

*Risk:* stalled decisions. All P1 work can proceed under D1.

**Phase 1: Model truth (A1–A6).**
- *Scope:* add catalog metadata (family, generation, added date, upstream status); a pure view-model producing installed, available and older groups; a freshness state for the feed; one row component; compatibility facts; presentation grouping independent of legacy rank. Adoption is a separate, owner-decided change (A4).
- *Dependencies:* Phase 0 (a, b).
- *Risks:* users who know the old order are surprised, so nothing is removed and installed models come first. The adoption change is separate and owner-approved. Tests must be pure functions for sort, grouping, adoption and feed states; I ran none.
- *Acceptance:* the A1–A6 criteria.

**Phase 2: Consent surfaces (C1–C3, B3 coupling).**
- *Scope:* disclosure at the control, itemised Memory master, effective-state chips, reachable context-log clear.
- *Dependencies:* Phase 0 (c).
- *Risks:*
  - Copy honesty: no "local" claim where a download occurs.
  - No stored value or default changes without a decision.
  - Add opt-in gate tests per AGENTS.md.
- *Acceptance:* the C1–C3 criteria.

**Phase 3: IA and terminology (B1, B2, B4, D2).**
- *Scope:* glossary applied, deep links, window names, System regrouped, DESIGN.md updated.
- *Dependencies:* Phase 0 (d, e).
- *Risk:* documentation churn across the web docs.
- *Acceptance:* the B1, B2, B4 and D2 criteria.

**Phase 4: Accessibility and legibility (D1, E1, E2).**
- *Scope:* Reduce Motion wrapper, labels, disclosure state, keyboard variants, type and hit-target floor, contrast measurement.
- *Dependencies:* a GUI session with screenshots, which this audit could not run.
- *Acceptance:* the D1, E1 and E2 criteria.

**Phase 5 (optional): Direction D3.** Only after Phase 3 validates the glossary and groupings.

## 9. Priorities

| Priority | Findings |
|---|---|
| P1 | A1, A2, C1 |
| P2 | A3, A4, A5, A6, B1, B2, B3, B4, C2, C3, D1, E1, E2 |
| P3 | D2, E3, E4 |

## 10. Invariants preserved by every proposal

- The global exclusive provider (`ProcessingPath`, DESIGN.md:296-333) is untouched, and hidden-path values stay stored.
- Saved choices stay as they are: local LLM and Whisper selection, hotkeys, modes, Apple Speech and Moonshine choice, Automatik, live settings.
- No privacy opt-in is flipped, and no default changes without an owner decision.
- Older installed models stay installed and selectable; no bulk deletion is proposed.
- No local model is named a quality or speed winner. Chronology is shown as generation only.
- No rebrand: violet/lime, SF Rounded, mode accents and floating-only glass are unchanged.

## 11. Final coverage and limitations

Source UI coverage is complete within the scope recorded in the [completion report](2026-10-20-audit-completion.md). Runtime services, real provider payloads, unobserved views, dark appearance, contrast, keyboard traversal, and spoken VoiceOver behavior were not validated. The safe native observations are recorded separately. The revised phased plan in the completion report supersedes §8 above. No additional functional tests, downloads, setting changes, Mail interaction, or publication were performed.

VERDICT: SOURCE AUDIT COMPLETE; VISUAL COVERAGE PARTIAL
