# rede design audit: completion and correction addendum

**Final coverage and corrections. Read together with [reviewed findings](2026-10-20-ux-audit-findings.md). Corrections have been applied there; this document records the final source coverage, native limits, additional finding F1, and revised sequence.**

Scope: worktree `cd3d9e5`, Read/Grep/Glob only. The Claude audit used source reads only: no product edits, GUI interaction, functional tests, downloads, or app-provider API requests. Root separately inspected the safe native views listed below. Tags: **[S]** source-proven, **[I]** inference, **[U]** unverified, **[N]** observed natively by Root (light appearance, tool transcript only). Anchors are file names, unique under `RedeMac/`. I read all of DESIGN.md. `AGENTS.md` is 48 lines and defers to `agent.md`. I claim no visual score, contrast measurement or VoiceOver result.

## 1. Refreshed coverage matrix

| Area | Source status | Precise remainder |
|---|---|---|
| Popover, status item, recents, QuickCopy | Covered | none |
| Settings shell, primitives, scroll container | Covered | none |
| Modes, rewrite controls, model picker, hotkey capture | Covered | none |
| Online/local path, offer banner, live and Automatik models | Covered | OpenAI transport (runtime) |
| Local ASR (row, copy, model, content, section) | Covered at the UI seam | `LocalASRManager`, Apple/Moonshine backends (runtime) |
| GGUF, Whisper, embedding models | Covered, plus download service and store (bounded) | WhisperKit download internals (runtime) |
| Vocabulary, replacements, Memory, Apple Mail | Covered: manage view, coverage, copy, both models | `MailMemoryStore`, Automation connector (data layer; code-only by brief) |
| Archive, history, improvements, stats, row actions | Covered | store internals beyond the caps cited |
| System, updates | Covered, incl. `UpdateSettingsModel` | `UpdateService` internals |
| Onboarding: 10 steps, chrome, view model, window, test session | Covered | none |
| Pill: view, live card, fallback, variants, waveform | Covered | `RecordingPillPanelGeometry`, `WaveformView` (geometry and drawing; only a real panel can judge) |
| Tokens, glass | `LiquidGlass.swift`, `PopoverBackdrop` read | macOS 14–25 vs 26 rendering unobserved |

## 2. Native evidence

**Observed [N]** (installed 1.2.0 build 4, light appearance):
- **Modi list:** four collapsed cards. Three rewrite cards show an orange-triangle "angepasst" pill beside online pills while the header says "bereit" (`ModeCardView.swift:137-138`, a `.warning` pill).
- **Colour:** violet tab selection beside system-blue switches and segmented values (E3).
- **Diktat editor:** the header toggle and the recorder toggle are both exposed as "aktiv" in the AX tree.
- **Online Modelle:** exactly Verarbeitung, Online-Extras and a masked key, with no local cards, as the hide-never-dim contract requires. The live, Automatik and field-text switches were already on (owner state, not a default).
- **System:** the Accessibility card says only "direktes einfügen ist freigegeben" (C1). Nine sections sit in one long scroll.
- **Scroll bleed:** Modi opened mid-list after System was scrolled down (B1, direct).
- **AX tree:** decorative symbols carry generic English names. This is not VoiceOver speech.

**Still unobserved:**
- The local path and models window. A1–A6 are source-proven but never seen.
- Vokabular, Archiv, the archive window and the Mail cards.
- The popover main page and every pill state.
- Onboarding.
- Dark mode, Increase Contrast, Reduce Transparency and Reduce Motion.
- VoiceOver speech and keyboard traversal.
- Any contrast ratio or hit-target size.
- macOS 14–25 fallbacks.

## 3. Corrections to the original report

1. **Freshness (executive summary, A2).** "The live feed cannot surface new generations / reflect freshness" overstates.
   - The feed can surface any `ggml-org` repo with a `q4_k_m` file that falls in the 16-most-downloaded pool. It does not systematically track latest releases.
   - "A comparable repo could never appear live" holds only for `unsloth`.
   - The four newer rows are bundled catalog entries, not verified as globally latest [U].
   - "Fails silently" becomes "conflated, not hidden": the empty copy says "(oder offline)" (`LocalModelsView.swift:167-174`) and the fetch flag is set anyway.
   - Live rows carry the Hugging Face LFS `oid` as sha256 (`HuggingFaceModelService.swift:91,112`). A changed upstream file therefore fails verification (`LlamaCppDownloadService.swift:69-73`). Only custom-URL downloads lack a pinned hash (`:67-69`).
2. **A1 acceptance and Phase 1.** Strike "No code path sorts by `qualityRank`".
   - The rank also drives adoption through `llamaCppInstalled.first` (`LocalModelManager.swift:94` → `AppState.swift:1659`).
   - Presentation order and grouping must be a new view-layer sort. `llamaCppInstalled` and adoption stay untouched until the A4 owner decision.
   - Phase 1's "rank-free sort and adoption" is split accordingly.
   - No new default or persisted setting without the owner.
3. **A3.** Strike "never publish pass counts".
   - The "never accuracy figures" rule (`DESIGN.md:379-380`) covers local speech recognition only. No rule forbids measured-workload details for rewrite models.
   - Show three separate statements per row:
     - (a) file/run verification (checksum, loads, runs);
     - (b) the rewrite-quality result, as neutral "8 synthetische fälle · datum · hardware". Qwen3.5 4B's 7/8 shows as not accepted and is never hidden;
     - (c) the recommendation, absent unless accepted.
   - No accuracy or marketing claims.
   - The online "empfohlen · sehr schnell & günstig" label (`ModelPickerModel.swift:42`, `ModeCardRewriteControls.swift:11`) states no basis. Whether one evidence standard covers both is an owner call.
4. **C1.** `AGENTS.md:112` is invalid.
   - The rule is `agent.md:112`: field context must be "opt-in, capped, and clearly described". Also relevant: `agent.md:43` (local/offline claims need proof) and `agent.md:18` (llama.cpp is a localhost server).
   - "Likely include that text [I]" becomes [S] conditional inclusion. The per-mode flag gates capture (`AppState.swift:1555`) and the prompt block (`RewritePromptContext.swift:51-54`), in prompt assembly shared by both providers.
   - The exact outbound payload is untraced, and no API call was made.
   - The name follows the same pattern. `WelcomeStepView.swift:41-42` says it "bleibt lokal in deinen einstellungen", yet it enters the prompt as "Ich schreibe als" (`LLMService.swift:84-91`, `AppState.swift:388-392`).
5. **C2.** Separate two questions.
   - *Content storage:* archive, vocabulary and mail memory are stored locally. This does not mean retrieved context remains local during an online rewrite: selected vocabulary, identity, stored thread excerpts, and semantic matches can enter the provider prompt (`LLMService.swift:67-79`; `RewritePromptContext.swift:25-31,63-84`). The embedding-model download itself is not an upload of that content. No real payload was inspected.
   - *Network/model:* the same switch starts a one-time embedding-model download (`AppState.swift:553-575`). That is model traffic, not a content upload.
   - The master intentionally bundles archive and learning (`DESIGN.md:151-153`). So: no data-model change and no extra confirmation by default. Propose a clearer caption that names the bundle and the download.
   - Strike "contradicts the explicit-tap rule". `DESIGN.md:269-271` is scoped to catalog models.
   - New: switching the master off never switches archive off. Only `AppState.swift:522` writes it, not the setter at `:584-589`. `VocabularySettingsView.swift:254` says so, but the wizard says "aus = es wird nichts gespeichert" (`ExtrasStepView.swift:113-114`).
6. **E1.** Retract "Accessibility infrastructure is thin" as a defect claim.
   - Recount: 87 explicit `accessibility*` modifiers in 32 files. Examples are engine rows (`LocalASREngineRow.swift:48,100`), wizard dots (`OnboardingWizardView.swift:173-175`), coverage cards, recents and the pill.
   - Files with none (models window, Models tab, System, Archiv, Updates, Cleanup, Licenses, `LocalLLMModelPicker`) use native SwiftUI labels. No custom modifier does not mean inaccessible, and I claim no VoiceOver failure.
   - One Reduce Motion read (`RecordingPillLiveCard.swift:15`) beside 52 animation sites shows only that the others don't check. Whether each needs to, and what the platform does, is untested.
   - [N] confirms generic AX names and duplicate "aktiv" as AX-tree facts only.
   - The E2 token arithmetic (white on `#6E56F8` ≈ 4.8:1) is a calculation on the documented hex, not a rendered measurement.
7. **A4.** Not recommended: removing "deaktivieren" so that deletion becomes the only durable "off". An intentional off must not require deleting installed models. Deactivate (selection cleared) and delete (`LlamaCppModelStore.swift:126-150`) stay separate. Owner options:
   - keep adoption as is;
   - skip adoption after an explicit off;
   - persist the explicit off, which is a new setting and so owner-approved.
8. **Terms.** "textfenster" can read as a separate Mac window, and "kontext" is overloaded. Strike both from A6, §4 and the §6 glossary. Write "token budget" in prose. On screen, use a descriptive working label (for example "eingabelänge in tokens") until the owner names it. Estimated and measured values stay distinguishable. No product names are settled.

## 4. New findings (two)

**F1 · P1 · [S] The first-run journey disagrees with the product it configures** (groups with C2, B4, D2)
- The models step offers Whisper and a GGUF picker only (`ModelsStepView.swift:22-24,161-172`), under "deine lokalen engines" (`OnboardingViewModel.swift:91`). Apple Speech and Moonshine are absent.
- `canAdvance` for models requires an installed Whisper in local mode (`:184-189`) and ignores the chosen engine and the language model.
  - The app's readiness is engine-aware (`AppState+Processing.swift:17-22`).
  - The Models tab calls Whisper optional once an engine is chosen (`LocalASRSettingsCopy.swift:62-63`).
- The Finish recap uses the Whisper-only test (`FinishStepView.swift:91-92,103-105`) and hard-codes "modi & hotkeys" as positive (`:36-39`). Meanwhile the first popover can report that E-Mail, Prompt and Social cannot run (`AppStateReadiness.swift:39-46`).
- Online copy names Whisper (`ModelsStepView.swift:77`, `FinishStepView.swift:108`, `DictationTestStepView.swift:59`). `DESIGN.md:331` forbids naming a transcription model. The code lists `gpt-transcribe` before legacy `whisper-1` (`TranscriptionService.swift:44-47`); which one runs per request is untraced.
- "offline aktiv … im nächsten schritt lädst du das lokale Whisper-Modell" (`ProcessingStepView.swift:117`) contradicts itself, because the download needs internet. The precise sentence already exists (`LocalASRSettingsCopy.swift:50-55`). "kein server" (`:20`) ignores the localhost helper.
- "auswahl prüfen" and "modelle prüfen" only advance (`OnboardingViewModel.swift:75-76`, `OnboardingWizardView.swift:208-219`).

*Consequence:* a local newcomer cannot take the engine route in the wizard. They can finish with ticks on a path whose rewrite modes cannot run, and meet an orange banner on first popover open.

*Improve (proposal):*
- Reuse the existing local-ASR content in the step.
- Use one readiness source for gate, recap and popover.
- Derive recap rows per mode.
- Label CTAs "weiter" unless a check runs.
- Fix the copy as in Phase 1.

*Accept:*
- Gate, recap and banner agree for every path, engine and model combination.
- A local wizard completes with Apple Speech and no Whisper.
- No wizard sentence contradicts DESIGN.md or the setter it describes.

**C3 extension · P2 · [S] The improvement log has the same unreachable clear**
- `ImprovementSection.swift:93-101` defines `clearButton`, but the body never renders it. `AppState.swift:658` has no other caller.
- The log keeps verbatim inserted and corrected text (`:159-160`) for 30 days or 200 entries (`ImprovementLog.swift:54-58`).
- The list hides when learning is off (`:13`), so hidden reads as deleted.
- *Improve:* render the existing action with a scope sentence.
- *Accept:* both on-device text logs can be cleared from the UI, and the "off" copy says what stays until expiry.

## 5. Added anchors for existing IDs

| ID | Addition |
|---|---|
| B1 | One `ScrollView` without per-tab identity (`SettingsContentView.swift:24`) explains the observed bleed [N]. |
| B4 | More collisions: "angepasst" (custom-prompt pill `ModeCardView.swift:138`; Automatik note `PurposeRoutingNoteView.swift:21`). "app-kontext" (`MailMemoryCoverageSection.swift:14`). "wörterbuch-wort" vs "ersetzung" (`ImprovementSection.swift:21`, `DictationReplacementsBlock.swift:32`). "lokales LLM", "GGUF-Modell", "WhisperKit" (`AppStateReadiness.swift:44`, `AppState+Processing.swift:35`). Wizard "sicherer lokaler modus" vs "lokal · sicher" (`ProcessingStepView.swift:19`, `DESIGN.md:298`). "fertig" as end-edit, step title and final CTA (`ModesStepView.swift:71`). |
| D1 | `.accessibilityElement(children: .ignore)` (`RecordingPillLiveCard.swift:26`) hides the labelled stop/cancel buttons (`:45-48`), which exist only on hover (`:43`); reachability is [I]. The waveform runs a 30 Hz timer (`PillWaveformView.swift:21`) with no Reduce Motion read; meter versus decoration is a design question. Copy feedback has three idioms: glyph plus announcement (`QuickCopy.swift:50`), text without announcement (`ArchiveEntryRowActions.swift:28`), fallback card (`DictationFallbackCard.swift:77`). |
| D2 | `AppStateReadiness.swift:44,104` yields "… aber kein GGUF-Modell ist nicht geladen." [N]: the neutral "angepasst" state wears the warning semantic (`DESIGN.md:83`; dot `ModeCardView.swift:259-263`). |
| E2 | Replacement remove is a 7 pt glyph with `scale(1.6)` (`DictationReplacementRow.swift:57-61`) [I]. Removal is immediate (`DictationReplacementsBlock.swift:141-145`). |
| E3 | The wizard CTA tints `Color.accentColor` on macOS 26 (`LiquidGlass.swift:275`) beside violet dots (`OnboardingWizardView.swift:179`). The `.indigo` step accent (`OnboardingViewModel.swift:67-68`) is outside `DESIGN.md:440`. |
| E4 | `DESIGN.md:518,539` describe hover morphing; the code is static (`LiquidGlass.swift:371-377`). Stale comments: `LiquidGlass.swift:153`, `AppState.swift:1017` ("Ollama"). "neu umschreiben" appends an archive record when archive is on (`AppState.swift:1064`) and runs the active provider on stored text with no data-flow line (`ArchiveEntryRowActions.swift:76-83`). Download status mixes sentence case and "0,0 / 1.5 GB" (`LlamaCppDownloadService.swift:45,56`). A retry restarts from zero (`:42`). Stop exists (`LocalModelManager.swift:143`). |

## 6. Final recommended direction

Keep D2 as the stepping stone and D3 as the target if the owner agrees, with one change to the order: **truth before structure**.

1. Make copy, status and journey say exactly what the code does. This is cheap and changes no behavior or defaults.
2. Fix model presentation without touching adoption.
3. Fix the consent surfaces.
4. Restructure the information architecture.

These stay unchanged: violet/lime, SF Rounded, glass only on floating chrome, the exclusive global provider with hidden-not-dimmed cards, and every stored choice. So do all opt-ins, hotkeys, installed models and mode settings. There is no rebrand.

## 7. Phased plan (proposals; no implementation this turn)

- **Phase 0 · Owner decisions.**
  - Adoption versus explicit off (A4).
  - Model grouping and the token-budget label.
  - Evidence vocabulary, and whether any recommendation shows, online and local alike.
  - Field-context default and disclosure wording.
  - What "aus" means for the Memory master, and caption versus confirmation.
  - Primary-action colour.
  - Glossary and window names.
  - D2 versus D3.
- **Phase 1 · Copy and status truth (no behavior change).**
  - F1 copy.
  - "OpenAI-Transkription" instead of Whisper naming online.
  - Reuse the precise local-processing sentence.
  - The Memory "aus" sentence.
  - The readiness double negative.
  - Neutral styling for "angepasst".
  - The Accessibility-card and name-card sentences (C1).
  - *Gate:* each sentence is checked against the code it describes, and retired strings grep to zero.
- **Phase 2 · Model presentation (A1–A3, A5, A6).**
  - Preserve installed models outside the disclosure (already implemented).
  - Available models are grouped by family and generation.
  - The feed shows freshness states with retry.
  - Evidence is neutral and in three parts.
  - Rows show compatibility facts and use one row component.
  - `llamaCppInstalled` and adoption stay untouched.
  - Future verification criterion, if authorized: pure-function checks cover grouping and feed states. No tests were run or scheduled in this audit; the owner waived further functional tests.
- **Phase 3 · Consent and data lifecycle (C1–C3, B3).**
  - Disclosure at the controls.
  - Effective-state chips.
  - Render the two existing clear actions.
  - Dependency lines.
  - Preserve the privacy gates required by `agent.md:112,173`. No new test run is authorized by this audit.
- **Phase 4 · Journey parity (F1).**
  - Engine choice in the wizard.
  - One readiness source for gate, recap and popover.
  - Whisper optional when an engine is ready.
- **Phase 5 · IA and terminology (B1, B2, B4, D2, E4).**
  - Per-tab scroll identity.
  - Deep links instead of sentences.
  - Glossary.
  - Hub windows (D2).
  - DESIGN.md reconciled.
  - One deletion pattern per data class.
- **Phase 6 · Future measured accessibility and legibility (D1, E1–E3).** Deferred evidence, requiring a separately agreed session; nothing is running now:
  - VoiceOver and keyboard traversal;
  - Reduce Motion, Reduce Transparency and Increase Contrast;
  - dark mode;
  - measured contrast and hit areas.

  Change tokens only where measurement fails.
- **Phase 7 · Optional D3,** after Phase 5 validates the glossary.

Adoption changes (A4) are only possible after Phase 0.

VERDICT: SOURCE AUDIT COMPLETE; VISUAL COVERAGE PARTIAL