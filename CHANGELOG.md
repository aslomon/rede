# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- **Archive Window Redesign (Modelle-window pattern)**: The archive window now shares the Local Models window scaffold — one ScrollView with a `VStack` (BrandMark header + subline first, then the tab bar) instead of a fixed header over a separate scroll area; window minimum size unified to 540×580 like the Modelle window
  - Stable header: the "archiv löschen" action no longer jumps in and out of the header per tab — it sits right-aligned below the history list
  - "neu umschreiben …" now renders via the shared `PopoverActionButtonStyle` (was hand-built background/border chrome with custom colors) and matches the adjacent copy buttons; the settings archive tab delete action uses the shared `DestructiveClearButton` instead of a re-implemented confirmation flow
  - Empty states across all four archive facets (history, stats, paste contexts, improvements) are now `EmptyStateCard`s with each facet's concept icon instead of bare text lines; duplicated title/caption phrasing cleaned up
  - DESIGN.md documents the shared window-scaffold and empty-state patterns

- **Recent Dictations Section (popover)**: Removed the divider above "letzte diktate" — the section now sits seamlessly under the workflow rows; the "alle anzeigen" action is now a text-only tertiary affordance (same quiet style as the footer "beenden") instead of a filled quiet button, documented in DESIGN.md as a deliberate header cue rather than a CTA
- **FooterTextButtonStyle**: Promoted from private to module-level in `MenuBarView.swift` so the text-only tertiary style can be reused (footer "beenden", recents "alle anzeigen") instead of introducing a second near-identical style

- **Complete Blitztext → Rede Rebranding**: Fully renamed the application from "Blitztext" to "Rede" across the entire codebase
  - **Directory Structure**: `BlitztextMac/` → `RedeMac/` (project folder, Xcode target, build scheme, entitlements file)
  - **Module Name**: `Blitztext` → `Rede` (all imports, test dependencies updated with `@testable import Rede`)
  - **Type Names**: All classes and structs renamed: `BlitztextMacApp` → `RedeMacApp`, `BlitztextSurface` → `RedeSurface`, `BlitztextInstallLocationService` → `RedeInstallLocationService`, `BlitztextCleanupService` → `RedeCleanupService`, `BlitzStatusPill` → `RedeStatusPill`
  - **Methods & Properties**: `blitztextSurface()` → `redeSurface()`, environment variable `BLITZTEXT_LLAMA_SERVER` → `REDE_LLAMA_SERVER`
  - **Documentation & Configuration**: Swept all `docs/`, scripts, GitHub Actions workflows, and helper scripts to remove stale Blitztext references and ensure consistent Rede branding throughout
  - **Git URLs & Paths**: Updated repository URLs from `aslomon/blitztext-app` → `aslomon/rede` in configuration files and documentation
  - **Attribution**: Preserved MIT license header ("Copyright (c) 2026 Blitztext contributors") per open-source requirement; maintained single README reference to original Blitztext project and upstream contribution acknowledgment
  - **Build Verification**: Successful debug builds produce `rede.app` with correct module exports and no build regressions

- **AppState Dependency Injection**: Refactored `AppState.init()` to accept optional dependency parameters (`appSettings`, `transcriptionSettings`, `textImprovementSettings`, `dampfAblassenSettings`, `emojiTextSettings`, `localModelManager`, `prewarmEnginesAtLaunch`) with sensible defaults, improving testability and enabling fine-grained control over engine prewarming in launch sequences
- **LocalModelManager Initialization**: Added `store` parameter to `LocalModelManager.init()` (defaults to `.default`) for dependency injection in tests and custom scenarios
- **Local Model Auto-Adoption on Launch**: Added `adoptInstalledLocalModelsIfNeeded()` call during app initialization to automatically select the first installed local model if the persisted selection points to nothing on disk, improving UX on first launch after model installation
- **Tab & Toggle Icon Rollout (RedeTabBar)**
  - New `RedeTabBar` component: horizontal icon+label pills with the active tab in rede-violet on a violet tint capsule; replaces the native segmented pickers for the five settings tabs (rectangle.stack/shippingbox/character.book.closed/archivebox/gearshape) and the four archive-window facets (clock.arrow.circlepath/chart.bar/scope/wand.and.stars) — the verbesserungen facet carries a live violet count badge instead of the "(n)" text suffix
  - Toggles carry their concept icon via the new `QuietToggleLabelStyle` (scope, brain, square.split.2x1, textformat.abc.dottedunderline, wand.and.stars, power, calendar, scissors, key.fill); master toggles directly under a same-concept section header stay icon-free (documented rule)
  - System tab hotkey table and the onboarding hotkeys step now share one `ModeHotkeyRow` (mode icon in accent + name + keycaps) instead of two diverging tables
  - Completed the action-verb icon language: zurücksetzen/beispiel = arrow.uturn.backward, kopieren = doc.on.doc, übernehmen/verwerfen = checkmark/xmark, rerun menu items show their mode icons, mic/system-panel buttons in onboarding, custom-GGUF "laden" gets the canonical download icon; popover gear unified to `gearshape`
  - Vokabular: E-Mail-Memory status block sits on the shared flat token row like the Modelle tab

- **Modelle Tab Cleanup (installed models first-class)**
  - Installed Whisper and GGUF models now show as directly selectable rows in the tab (green check + "aktiv" pill / "nutzen" button via the shared `ModelSelectRow`) — no window round-trip to activate a model that is already on disk; `LocalLLMModelPicker` gained the same inline rows everywhere it appears (mode cards, onboarding)
  - Auto-adoption: when the persisted selection points at nothing on disk but models are installed, `adoptInstalledLocalModelsIfNeeded()` selects the first installed one (both engines; Whisper adoption skipped mid-download)
  - Downloads moved behind a quiet "weiteres modell laden …" button with a dedicated download picker, separate from the active selection (browsing downloads no longer flips the engine in use); loading a model activates it on success
  - Removed the redundant state line, the mixed installed/not-installed picker and the permanent caption from the Whisper card

- **Design Consistency Pass (surface hierarchy + button typography)**
  - **One surface rule**: Glass is now reserved for floating chrome (popover backdrop, pill, onboarding backdrop and elements directly on them); ALL content nested in section cards or window lists sits on the new flat token primitives `tokenCard`/`tintBanner` (`DesignTokens.swift`) — fixes glass-on-glass stacking inside cards and the two competing row looks in the archive window
  - **One button size**: PopoverActionButtonStyle/Glass styles own the type (11pt semibold); removed ~30 dead or overriding `.font(...)` modifiers that made identical buttons render at 10/10.5/11/11.5pt, plus no-op `.controlSize` calls
  - **Fixed double-styled retry button** in the popover error view (manual card label stacked on the primary fill)
  - All list rows app-wide (archive entries, paste contexts, improvements, replacements, model rows, stat tiles) share `tokenCard(8|10)`; all nested banners (empty states, suggestions, hotkey conflicts, stale-grant hint, recommendation, rerun result) share `tintBanner`
  - DESIGN.md: new "Flächen-Hierarchie" hard constraint + button-typography rule

- **rede Icon Language**: One SF Symbol per concept across the whole app (documented in DESIGN.md)
  - **Section headers**: `SectionLabel`/`SettingsSection` gained an icon slot — every section in all five tabs, both windows and the onboarding cards now carries its quiet concept icon (brain=memory, waveform=Whisper, text.bubble=LLM, keyboard=hotkeys, archivebox=archive, accessibility, …)
  - **Action verbs on buttons**: Consistent Label icons app-wide (load, check, delete=trash incl. `DestructiveClearButton`, open window=macwindow, open system panel, paste from clipboard, analyze); wizard continue gets a trailing chevron
- **Onboarding Wizard Chrome (v2)**: Real macOS setup-assistant pattern instead of a sidebar window
  - Centered hero per step (64pt accent icon tile + bold lowercase headline + one-line subheadline), step views render only their controls in a 440pt column
  - Brand-violet progress dots (active = wide capsule), back/continue footer, quiet "später" in the top-right, portrait window (~660×700)
  - Headline/subheadline live as step metadata in `OnboardingViewModel` (tested)
- **Legibility fixes**: Accent-tinted Liquid Glass surfaces now tint at 0.35 opacity on macOS 26 (full-strength accent glass made `.secondary` captions unreadable); `TextEditor`s sit on real `textBackgroundColor` field surfaces instead of a `primary.opacity(0.03)` wash that vanished in dark mode
- **Less permanent text**: Identity explanation moved behind an info disclosure; headings + icons carry the meaning

- **Unified Settings Surface (polish pass)**: One section card across all five settings tabs
  - **SettingsSection**: Now renders the shared `settingsGroupBackground` card (12pt radius) with label, optional status pill, header action and caption inside — replaces the GroupBox styling that mixed three different container looks across tabs and nested box-in-box
  - **Mode cards (Prompts)**: Header moved inside the card (GroupBox floated it above), hotkey shown as quiet mini keycaps instead of near-invisible quaternary text, divider before the editor footer
  - **Modelle tab flattened**: Processing → OpenAI key → Whisper → local LLM as a clean card list with pills in the card headers; removed the band headers and the duplicate status badge; the card not matching the chosen path dims to 0.45; the local LLM card is never dimmed (per-mode local rewrite works in both paths) and says so
  - **Archiv tab**: Finally carded like every other tab, with a live status pill (aus · aktiv · N einträge)
  - **System tab**: Long explanation paragraphs moved behind `InfoDisclosure` per the design rule (install rationale, dictation details); privacy notes stay visible as compact captions; install section gains a status pill
  - **Vokabular tab**: Stray divider removed — cards separate themselves

- **Onboarding Redesign (9 steps)**: The first-run wizard now covers every key setting in one pass
  - **Welcome + Identity merged**: The intro step asks for the user's name directly (one decision per step, no read-only marketing page)
  - **New "hotkeys" step**: Hold-vs-toggle trigger decision plus a read-only keycap overview of all mode hotkeys (editing stays in the per-mode card)
  - **New "extras" step**: Opt-in comfort toggles for launch-at-login, sound feedback (earcons), and the local archive & memory master switch — privacy copy stays sober and explicit
  - **Extended recap**: The finish step now summarizes processing, Whisper, modes & hotkey mode, and chosen extras
  - **Visual polish**: Sidebar carries the `rede.` wordmark, the primary footer CTA uses `GlassProminentButtonStyle`, the wizard root renders in SF Rounded, and the processing choice cards use color-scheme-aware `MenuBarTokens` fills
- **rede Voice Rollout (lowercase UI copy)**: Completed the brand-wide lowercase sweep across the popover, all five settings tabs, the onboarding wizard, the archive and local-models windows, the recording pill cards, picker enum labels (hotkey mode, tone, emoji density, rewrite backend, reply context), and workflow status lines — proper nouns/compounds (OpenAI, Whisper-Modell, E-Mail-Memory) and mode names keep their casing; error texts may keep sentence casing (documented in DESIGN.md)
- **System Tab Hotkey Section**: Single section heading with the halten/umschalten picker, its explainer line, the read-only per-mode table and a cross-reference to per-mode editing (removed the nested double label)
- **Local Models Window Consistency**: All model rows (installed GGUF, catalog, embedding) now sit on `liquidGlassCard(cornerRadius: 8)`, deletes route through the shared confirming `DeleteModelButton`, the embedding row shows the "embedding" pill instead of a bare trash button, and the window renders in SF Rounded (same for the archive window)
- **Popover Cleanup**: Removed the dead engine-footer/engine-panel code path left over from the engine bar's move to Einstellungen → Modelle

### Added

- **Automatic App Updates via Sparkle**: Self-hosted update mechanism for macOS (feature-gated with `SPARKLE_ENABLED` for App Store variant compatibility)
  - **UpdateService**: Centralized wrapper around Sparkle framework with gentle daily checks and manual refresh capability
  - **Update Checks**: Scheduled daily HTTPS requests to public release feed (appcast.xml) with no profiling or system data transmission
  - **EdDSA Signature Verification**: Update archives signed with EdDSA keys and verified before extraction (independent of notarization)
  - **Update UI Integration**: New "Updates" section in **Einstellungen → System** showing current version, last check time, daily toggle, and manual check button; secondary entry point via "Update verfügbar" button in menu bar footer
  - **Menu Bar Indicator**: Quiet blue dot on settings icon when update is available (visual cue, no interruption)
  - **Release Pipeline**: GitHub Actions workflow (release.yml) and detailed runbook (docs/release-process.md) for App Store and direct distribution
  - **Privacy Documentation**: Honest disclosure in README and docs/privacy.md covering update traffic, what is/isn't transmitted, and toggle control
  - **Unit Tests**: 11 UpdateServiceTests covering version parsing, app version text, EdDSA key contract enforcement, and plist configuration

### Added

- **Updated README Screenshots**: Current UI captures showing the llama.cpp-based local model runtime
  - **Local Models Window**: Unified interface displaying Gemma 4 model loaded live from Hugging Face catalog
  - **Mode Configuration**: Shows "läuft lokal über llama.cpp" subtitle confirming local-only processing
  - **Menu Bar Popover**: Displays modern menu bar interface with model and mode management
- **Live Hugging Face Model Catalog**: Dynamically fetch and browse chat models directly from Hugging Face (ggml-org)
  - **HuggingFaceModelService**: Fetches live GGUF models from trusted orgs with heuristic parameter parsing and deduplication
  - **Dynamic Expansion**: New models (Gemma 4, gpt-oss) automatically appear as they're published without app updates
  - **Quality Filtering**: Automatically excludes embedding, vision, test, and audio models; filters oversized models for user's RAM
  - **Manifest-based Resolution**: Uses HF file LFS metadata (SHA256) for integrity verification, avoiding re-hashing large downloaded files
  - **UI Integration**: New collapsible "Aus dem Hugging-Face-Katalog" section in Lokale Modelle window with refresh button and loading state
- **HuggingFaceModelServiceTests**: Unit tests covering parameter parsing, model derivation, deduplication, and junk filtering

### Fixed

- **Local Model Download Progress Reporting**: Fixed frozen-looking model downloads by implementing real progress updates
  - **Download Delegate Implementation**: Replaced `URLSession.download(from:)` (which reports no progress) with custom `URLSessionDownloadDelegate` that streams incremental progress via `didWriteData` callbacks
  - **Progress UI**: Now shows "Lädt … X.X / 1.3 GB" with accurate progress fraction (throttled to ~8 MB steps to avoid excessive updates)
  - **Ephemeral Session**: Uses ephemeral `URLSession` for download task management, properly bridging completion to async/await via `CheckedContinuation`
  - **Verified Checksum**: Validated downloaded GGUF files against HuggingFace catalog checksums to ensure integrity before installation

### Changed

- **Onboarding Window Title Bar Modernization**: Redesigned title bar for contemporary macOS appearance
  - **Transparent Full-Size Content View**: Added `.fullSizeContentView` and transparent titlebar so glass surface extends to the top window edge
  - **Floating Traffic Lights**: Traffic lights now float over content instead of sitting in an opaque title band above each step
  - **Movable by Window Background**: Enabled window dragging from the background area; adjusted left sidebar padding to accommodate floating controls
  - **Visual Consistency**: Matches modern macOS design language seen in apps like Safari and Preview, eliminating the opaque title bar that interrupted the glass surface
- **Settings Popover Density & Layout**: Optimized for more content without scrolling
  - **Increased Minimum Height**: Settings page now enforces `minHeight: 600pt` (vs. 410pt main page width) to display more controls before scrolling
  - **Engine Bar Relocation**: Removed engine/model selection footer from main popover page; now lives exclusively in Settings → Modelle tab
- **Processing Mode Selector**: Clear visual choice between Online (OpenAI) and Local (Secure) processing
  - **Mode Toggle**: New segmented picker at top of Modelle settings: "Online · OpenAI" vs. "Lokal · Sicher" driving `secureLocalModeEnabled` flag
  - **Visual Dimming**: Non-selected mode section (Online or Local) now dims to 0.4 opacity, making active choice obvious at a glance
  - **Auto-Install on Switch**: Selecting "Lokal · Sicher" now automatically installs the selected local model (Whisper + Ollama) if not yet installed
  - **Configurable Offline Setup**: Users can still configure OpenAI key (or vice versa) ahead of time despite dimming, for smooth mode switching
- **Menu Bar Headers Redesign**: Complete visual overhaul across Main, Settings, and Workflow headers
  - **Brand Identity**: Integrated rede brand logo (BrandMark component) into Main and Settings headers for consistent visual anchor
  - **Main Header**: Reorganized from multi-line to single clean row: `[Logo] rede [Bereit Status] … [⚙]` with inline status pill (removed separate status line)
  - **Settings Header**: New format: `[← Back] [Logo] Settings [Right Actions]` with brand mark for consistency
  - **Workflow Header**: Preserved existing mode-icon design; logo integration optional for future refinement
  - **Simplified Layout**: Removed header divider (no visual separation); transparent background using standard surface color
- **Window Headers with BrandMark**: Added rede brand logo (18pt BrandMark) to three window headers
  - **Transcription Archive Header**: Logo now displays before "Transkriptions-Archiv" title for visual consistency
  - **Local Models Header**: Logo now displays before "Lokale Modelle" title for visual consistency
  - **Onboarding Header**: Logo now displays before "rede einrichten" title for visual consistency
  - **BrandMark Accessibility**: Made BrandMark component public (module-level) for reuse across window headers (previously private to MenuBarView)
- **Local Whisper Model Loading**: Enhanced user feedback during model initialization
  - **Model Loading State**: Added `localModelPreparing` flag to surface slow first-load initialization (ANE compilation on large models can take minutes)
  - **Model Switching Behavior**: When user explicitly switches Whisper models, new model now preloads immediately with visible status instead of blocking on next dictation
  - **Status Visibility**: Prevents user confusion about hang/error when large models take time to compile and load into memory
- **Improvement Detection Section**: Updated privacy disclosure text from "Lokal protokolliert (0600)" to "Lokal protokolliert (nur du)" for clarity
- **Paste Context Section**: Updated privacy disclosure text from "Lokal protokolliert (0600)" to "Lokal protokolliert (nur du)" for consistency
- **Improvements List**: Removed clear button from bottom of improvements list (clutter reduction)
- **Onboarding Wizard Layout Redesign**: Complete restructuring from horizontal top-header + content layout to left-rail + content design
  - **Brand Rail (Left)**: New persistent left sidebar (196pt width) displaying rede logo, full step list with icons, current step highlighting (accent color + background), completed steps marked with checkmark, and "Schritt X von Y" counter at bottom
  - **Step List Visual Hierarchy**: Current step emphasizes name in semibold with accent color background; completed steps show green checkmark; upcoming steps appear faded; all steps navigable via click
  - **Content Area (Right)**: Removed top header entirely; content now full-width with consistent glass surface throughout; footer buttons remain at bottom
  - **Visual Cohesion**: Wizard now reads as one uniform surface rather than a page with separate header; unified glass backdrop across entire window
  - **Window Sizing**: Adjusted minimum width to 680pt (from 600pt) to accommodate left rail; height reduced slightly to 520pt (from 540pt) for better screen fit
  - **Animation**: Retained asymmetric push transitions for step content; updated spring animation for smoother step navigation
- **Local Models Settings Reorganization**: Restructured hardware-aware model management and recommendation flow
  - **Hardware Specs First**: New "Dieser Mac" section moved to top with system capabilities card (RAM, GPU, architecture) — shown directly, not collapsed
  - **Catalog Filtering**: "Verfügbare Modelle" section now filters out models too large to run on device (tooLarge fit rating) preventing download of unrunnable models
  - **Ollama Recommendation Card**: New blue-accented recommendation banner in Models tab shows hardware-recommended model with direct download button when no local LLM is selected yet
  - **Duplicate Size Removal**: Removed redundant size display in LocalModelRowView (size already shown in hardware specs card)
- **Model Activation Button Clarity**: Changed all model "Nutzen" (activate) buttons from primary to secondary button style
  - **Visual Distinction**: Secondary style clearly differentiates activation from primary "Laden" (download) action
  - **Affected Areas**: LocalModelRowView, LocalModelsView (Whisper and Ollama sections), WhisperModelsSection
  - **UX Clarity**: Users no longer confuse downloading a model with activating an already-installed model

### Added

- **BrandMark Component**: New reusable SVG logo renderer for menu bar headers; loads rede brand icon from bundled resource with template rendering for foreground tinting
- **LocalTranscriptionService Model Selection Helper**: New `selectionAfterDeleting()` static method to intelligently choose the next model after deletion, preserving current selection if still available or falling back to recommended/remaining models
- **LocalTranscriptionService Model Deletion**: New `deleteModel()` method to safely remove installed Whisper models from disk and unload from in-memory pipeline
- **Liquid Glass Design System (macOS 26+)**: Centralized Glass-effect component library with native `.glassEffect` support and intelligent fallbacks
  - **glassRowBackground Static Fallback**: Simplified hover behavior to calm, static accent tint on all macOS versions (removed overly animated interactive morph that read as gimmicky on dense utility lists)
  - **LiquidGlass.swift**: Core module providing unified glass modifiers and container views (`.liquidGlassCard()`, `.liquidGlassCapsule()`, `.liquidGlassTintedCard()`, `.liquidGlassKeycap()`, `.glassRowBackground()`, `GlassEffectContainerView`)
  - **GlassActionButtonStyle & GlassProminentButtonStyle**: Consistent button styles across glass surfaces
  - **Fallback strategy**: Native glass effects on macOS 26+; transparent `.regularMaterial` + `MenuBarTokens` fills on macOS 14–25 (no degradation, smooth appearance on all supported versions)
- **DESIGN.md**: Comprehensive Liquid Glass design documentation with visual guidelines, component catalog, and implementation patterns

### Changed

- **Popover Engine Panel**: Redesigned with collapsed `RedeStatusPill` footer (status → action → details); workflow rows now use morphing glass-hover effects; status unified as pill throughout
- **Prompts & Modes UI**:
  - `ModeCardView` upgraded with glass-card background and visual mode accent stripe
  - Hotkey recorder buttons now fixed-position with improved visibility
  - Single unified edit entry point per mode
  - **Modi-Karten UI-Cleanup**: Removed colored accent bar, changed mode name from uppercase to regular styling with larger font weight (more prominent as section title), removed redundant "Aktiv" status pill (toggle already indicates active state), fixed control alignment in disclosure group (now all controls line up flush left)
- **Models Settings**:
  - Removed redundant top status (status now unified in section header pills)
  - Explanatory text moved behind interactive `InfoDisclosure` components
  - Delete action redesigned as `.danger` icon with accessibility labels
- **Vocabulary Settings**: Reordered to show memory-learned terms first; "Jetzt analysieren" as primary action; improvement nudge as tinted banner
- **Archive & System Settings**:
  - Privacy disclosure text moved behind `InfoDisclosure`
  - Action bar now shows disabled states instead of hiding actions
  - Permission button hierarchy corrected per platform conventions
  - Permission blockers now listed first
  - **Archive Window**: Fixed ScrollView width so card shadows display without lateral clipping (cards now visually flush with window edges)
- **Onboarding Wizard**:
  - Glass-backdrop introduction step
  - Progress indicator changed from 8-capsule strip to segmented counter with step label
  - Fixed Escape key conflict with step navigation
  - Directional push transitions between steps
- **Recording Pill Simplification**:
  - Reverted to original minimalist design (single pill state without GlassEffectContainer morphing)
  - Removed namespace-based morphing between pill/card/variant states
  - Kept visual simplicity: hover-driven affordance animations (scale, opacity) without complex state transitions
  - Error state continues to use red tint for visual feedback
- **build.sh**: Added `ENABLE_DEBUG_DYLIB=NO` to prevent Xcode 26 signature mismatch on debug builds (affects `--debug` flag only; Release/Signing unaffected)

### Fixed

- **MenuBarStyle Glass Modifiers**: Eliminated duplicate `RedeSurface`, `PillGlassModifier`, and `CardGlassModifier` definitions by consolidating into unified LiquidGlass.swift module
- **glassRowBackground Hover Behavior**: Disabled interactive morphing Liquid Glass hover effect (macOS 26+) in favor of calm, static accent tint on all macOS versions; interactive morphing was overly animated for dense utility lists and conflicted with nested glass in popovers
- **Grammar Fix**: Corrected "1 Einträge" → "1 Eintrag" singular form in email semantic memory status label
- **ModeCardView Advanced Controls Alignment**: Fixed DisclosureGroup wrapping that left-aligned wide controls but centered narrow ones; now all controls line up flush left via explicit leading VStack
- **LocalLLMModelPicker Duplicate Status Pill**: Removed redundant "Aktiv" pill in inline status row (model name only); the active state is already shown by the header status pill, eliminating visual duplication

### Added (Previous Phases)

- **Silence Trimming & Long Dictations**: New opt-in feature to cut long speech pauses from recordings before transcription
  - `SilenceTrimmer`: On-device pause detection and removal (audio never leaves the device)
  - `AppSettings.silenceTrimmingEnabled`: New toggle; default OFF (conservative, avoids clipping quiet word edges)
  - Dramatically shortens audio files (faster/cheaper online uploads) while preserving content fidelity
  - Configured via `AudioRecorder.audioForTranscription()` static method; seamless fallback to original if trimming fails
- **Configurable Dictation Duration Cap**: Replaces hard-coded 180-second limit with user-configurable `AppSettings.maxDictationMinutes`
  - Default 30 minutes (generous, covers typical long-form dictation); synced to `AudioRecorder.maxRecordingDuration` at startup and on settings changes
  - Cap guards against runaway/forgotten recordings, not a feature limit — users can record for hours if needed
  - Existing installs immediately gain long-dictation support without re-configuration
- **Improved Transcription Timeout Handling**: Separate inactivity vs. hard timeout for OpenAI uploads
  - `TranscriptionService.requestTimeout` (120s): Per-request inactivity window; resets while data flows
  - `TranscriptionService.resourceTimeout` (600s): Hard cap on entire transfer (upload + server-side transcription)
  - Enables multi-minute dictations to complete on slower connections without premature truncation at 60s

### Changed

- **AppState Recording Settings Sync**: New `applyRecordingSettings()` method syncs `AudioRecorder` globals from persisted settings
  - Called at launch and on every settings change; recorder reads these values when arming the next recording
  - Ensures duration cap and silence-trimming preferences take effect immediately
- **TranscriptionWorkflow Silence Trimming Integration**: Workflows now run finished audio through `SilenceTrimmer` when enabled
  - `AudioRecorder.audioForTranscription(original:)` returns trimmed or original URL; caller cleans up temp files if different
  - Graceful fallback: trimming failure returns original audio, never costing the user their recording
- **User Identity for Email Context**: New onboarding step (IdentityStepView) to collect user's display name
  - Used in email rewrite prompts to generate responses from the correct perspective
  - Injected as stable vocabulary term to help Whisper recognition
  - Stored locally in user settings
- **Memory Auto-Confirmation**: Recurring domain terms now automatically promote to confirmed vocabulary when they meet frequency thresholds
  - Names and foreign words auto-confirm after 2 document appearances
  - Generic terms require 3 document appearances to avoid normal noun contamination
  - Common word denylist (200+ German + 200+ English words) prevents noise terms from auto-learning
- **MemoryCommonWords**: Comprehensive denylist of high-frequency language words to prevent normal vocabulary from contaminating learned terms
- **Selection Context Enhancements**: Improved detection and capture of document context (filename, window title, content type) for intelligent prompt adaptation
- **LLMService Vocabulary Injection**: New support for stable user-term injection in prompt generation
- **Fallback Pill Card (Copy-Only Mode)**: When automatic paste fails due to missing accessibility permissions or target app focus issues, the recording pill now transitions to a copy-only state with:
  - Expanded scrollable card displaying the recorded text
  - Copy button for easy clipboard transfer
  - Cmd+V hint text to guide manual pasting
  - Prevents dictation text from being silently stuck in clipboard

### Changed

- **Memory System Semantics**: Terminology shifted from "confirmed" to "learned" terms to reflect auto-promotion behavior
  - Learned terms remain active for transcription/rewrite even when Memory master toggle is off
  - Removing a learned term now denylists it to prevent immediate re-learning
  - Recognition/vocabulary lists always show learned terms (they're stable vocabulary, not ephemeral suggestions)
- **AppState Vocabulary Terms**:
  - User's display name is now automatically included in `effectiveCustomTerms` and `effectiveRewriteTerms`
  - Memory terms are always injected (no longer gated by `memoryContextEnabled` toggle)
  - New property `recognizeTerms` provides unified "richtig erkennen & schreiben" list combining manual terms and learned vocabulary
- **Vocabulary Settings UI**: Redesigned for clarity with explicit source tags (manual vs. learned)
  - Learned terms show auto-promotion logic and denylist behavior
  - Denylisting prevents terms from auto-learning again
- **Paste Reliability**: `attemptPasteTrusted` now uses `.activateIgnoringOtherApps` to reliably activate target applications
  - Fixes silent paste failures on recent macOS where background .accessory app's plain `activate()` is unreliable
  - Ensures valid pastes don't degrade to copy-only fallback unnecessarily
- **Recording Pill Centering**: Fixed pill positioning and sizing issues
  - Removed 4-edge host pin constraint that caused incorrect width calculation
  - Now uses `intrinsicContentSize` with leading/top pins for proper centering
  - Orders panel before positioning to ensure `panel.screen` is available on first show
- **Memory Recomputation**: Now triggers auto-confirmation of recurring candidates when recompute runs

### Fixed

- **MenuBarStyle Glass Modifiers**: Consolidated duplicate `RedeSurface`, `PillGlassModifier`, and `CardGlassModifier` definitions into unified LiquidGlass.swift module to eliminate code duplication and simplify macOS version targeting
- **AppState Code Formatting**: Improved indentation consistency and multi-line parameter alignment across workflow instantiation and helper methods
- **Accessibility Fallback Flow**: No longer just flashes red when accessibility permission is missing; now gracefully transitions to copy-only pill with guiding text
- **Recording Pill Visibility**: Resolved NSHostingView sizing collapse where pill was invisible due to missing constraints
- **Memory Term Deduplication**: Fixed handling of lemma-based deduplication to prevent already-learned terms from reappearing in suggestions

### Added (Previous Phases)

- **Local Model Manager & Window**: Standalone UI for Ollama model discovery, download, and lifecycle management
  - **LocalModelManager**: Orchestrates Ollama connectivity, installed model inventory, and download/delete operations
  - **LocalModelsWindowController**: Resizable standalone window (separate from popover) accessible via "Modelle verwalten & laden …" button
  - **System Info Card**: Displays user's hardware (chip, RAM, free storage) with intelligent model recommendations based on available memory
  - **Model Catalog**: Browsable library of 30+ curated models (gemma3, qwen3, llama3.2, llama3.1, phi4, mistral, deepseek-r1, 1B–30B variants) with:
    - Download size per model, estimated RAM footprint
    - Suitability badges (Passt locker / Knapp / Zu groß) based on system memory
    - Live download progress (% per layer) with cancel button
    - Installed model deletion with verification
  - **Freetext Model Input**: Support for arbitrary Ollama tags (e.g., `llama3.1:70b`) beyond curated catalog
  - **Ollama Connectivity**: Honest status messaging and "Ollama öffnen" button when Ollama is offline
  - **OllamaService Expansion**:
    - `pull(tag, onProgress:)`: Stream-based model downloads with task cancellation support
    - `delete(tag)`: Model deletion endpoint
    - `installedModelsDetailed()`: Fetch installed models with on-disk sizes and parameter/quantization metadata
    - Long-lived `transferSession` (6h timeout) for downloads and deletes separate from status polling
    - `InstalledModel` struct with `sizeBytes`, `parameterSize`, `quantization` for UI display
    - `PullProgress` struct for streaming progress updates
    - `OllamaTransferError` for pull/delete-specific error handling
- **Phase 1 – Code-signing & Accessibility**: Robust self-signed code-signing with stable identity support and stale-grant detection
  - **AccessibilityPermissionService**: Enhanced monitoring system with transition-only notifications (no spurious re-fires)
    - `startMonitoring(onChange:)` + `stopMonitoring()`: Low-frequency timer + workspace app-activation listener for grant state changes
    - `requestPermissionPrompt()` & `openSystemSettings()`: Explicit user-driven grant request and system settings navigation
    - Transition detection: only fires `onChange` on actual `AXIsProcessTrusted()` state changes, not every poll cycle
  - **build.sh**: Stable local code-signing with optional ad-hoc fallback
    - `resolve_codesign_identity()`: Detects "rede Local Dev" identity and validates it can actually sign (covers key-access blockers)
    - `sign_app_bundle()`: Dual-mode signing—stable mode (hardened runtime + entitlements, constant CDHash across rebuilds → TCC grants survive) vs. ad-hoc fallback
    - Guides users to optional `scripts/create-dev-cert.sh` for persistent TCC grant survival
  - **AppSettings.hadAccessibilityGrant**: New persistence flag to track if accessibility was ever observed; enables stale-grant UX hints
- **Phase 4 – Archive & Memory**: Text-only archive store with intelligent Memory context system (opt-in, disabled by default)
  - **ArchiveStore**: Persistent storage of run records with raw transcripts for offline indexing
  - **MemoryStore**: Candidate-based memory system with confirmed/denied term curation, category-aware ranking, and injection cap
  - **MemoryCoordinator**: Orchestrates daily maintenance, hash-gated app-launch catch-up, and on-demand recomputation
  - **Memory context injection**: Structured context blocks passed to rewrite workflows (TextImprover, DampfAblassen modes only)
  - **effectiveCustomTerms**: Combined ranking of user custom terms + confirmed memory terms for Whisper hint injection
  - **Memory UI**: Archive view with suggestion scoring, confirmation/denial workflow, and clearance options
- **Mode System**: New configurable text rewriting modes (API-based + Apple Foundation Models) with curated email and prompt defaults
- **ModeConfig.swift**: Core mode model and mode registry with per-mode email templates and prompt settings
- **RewriteModelRegistry.swift**: Real OpenAI model IDs, dynamic `/v1/models` API client for model availability checking
- **RewriteProvider.swift**: Unified provider abstraction supporting OpenAI, Apple Foundation Models, and provider selection context
- **SelectionContextService.swift**: Captures selection context (filename, window title, content type) for intelligent prompt adaptation
- **ModeCardView.swift**: UI component for browsing and selecting rewriting modes with visual mode presentation; added Memory context toggle for rewrite modes
- **DESIGN.md**: Comprehensive architecture and design documentation covering mode system, provider implementations, and UI patterns
- **docs/PLAN-v2.md**: Implementation plan for rede v2 with phased feature roadmap (stable signing, accessibility grants, local LLM, Prompts tab)
- **docs/PLAN-modi-und-features.md**: Detailed planning document for the mode system infrastructure and feature implementation
- **LLMError**: New error cases `modelUnavailable` and `localModelUnavailable` for better error handling and user feedback
- **Recording Pill Overlay**: Floating top-center UI pill for visual recording feedback
  - **RecordingPillController**: Manages pill window lifecycle and positioning
  - **audioLevel** property added to **WorkflowProtocol**: Exposes live microphone level (0...1) for waveform visualization
  - Integrates with **MenuBarStatusController** for dual visual feedback (menu-bar waveform + floating pill)

### Changed

- **RecordingPillView**: Complete visual redesign for minimalist elegance
  - Removed "Aufnahme" text label entirely for cleaner interface
  - **Pulsing accent dot** replaces static indicator: gentle breathing scale+opacity animation (1.1s cycle, ±25% scale, ±30% opacity)
  - **Center-mirrored waveform** (PillWaveformView): 22 thin bars rendered on Canvas, mirrored horizontally from center axis with edge-fade and per-mode accent color for live audio feedback
  - Improved hover affordances: asymmetric insertion/removal transitions (scale 0.92 for waveform, 0.88 for buttons), refined button styling (hairline-ring borders, adjusted opacity)
  - Enhanced color refinement: affordance button tint changed from `.secondary` to `Color.primary.opacity(0.55)` for better visual hierarchy
- **RecordingPillController**: Fixed NSHostingView sizing issue where pill was invisible due to zero-size collapse
  - Changed from `translatesAutoresizingMaskIntoConstraints = false` (had no constraints, causing collapse) to `sizingOptions = [.minSize, .intrinsicContentSize]`
  - AppKit now respects SwiftUI's intrinsic content size for proper layout
  - Added screen fallback (`NSScreen.main ?? NSScreen.screens.first`) for edge-case multi-screen scenarios
  - Added comprehensive logging via `pillLogger` for debugging panel visibility and frame issues
- **AppState.swift**:
  - Added `localModelManager` property to back the standalone "Lokale Modelle" window
  - Added `.openLocalModelsWindow` notification name for communicating window open requests
- **RedeMacApp.swift**:
  - Instantiated `localModelsWindowController` in AppDelegate to manage the model manager window
  - Added notification observer for `.openLocalModelsWindow` to show the model manager window and close popover
- **ModeCardView.swift**:
  - Added "Modelle verwalten & laden …" button in `LocalLLMModelPicker` that posts `.openLocalModelsWindow` notification
  - Button uses blue accent color and subtle button style for consistent UI presentation
- **WorkflowProtocol.swift**: Extended with AppSettings support and mode management (`modes` property, `updateMode` handling); added `onRun` callback for archive ingestion; added `audioLevel` property for microphone level feedback
- **AppDelegate**: Integrated RecordingPillController for floating recording UI; wired status change callbacks to update pill visibility and state
- **AppState.swift** (earlier phase): Major refactoring to support mode infrastructure and Phase 4 Memory/Archive
  - Added mode state management and migrations
  - Integrated provider factory with backend gating
  - Implemented selection context capture
  - Updated all workflow instantiation to use provider-based approach
  - Integrated ArchiveStore, MemoryStore, and MemoryCoordinator initialization
  - Added Memory maintenance methods: `runMemoryLaunchMaintenanceIfNeeded()`, `recomputeMemory()`
  - Added Memory curation methods: `confirmMemory()`, `denyMemory()`, `unconfirmMemory()`
  - Added Archive/Memory toggle properties with privacy controls
  - Wired archive ingestion callback to workflows (opt-in when archiveEnabled)
  - Threaded `memoryContext` and `effectiveCustomTerms` into all rewrite workflows
  - Code formatting: consistent indentation and import organization
- **LLMService.swift**: Refactored as provider-agnostic prompt builder
  - Removed OpenAI-specific request/response structs (moved to provider implementations)
  - New `rewriteSystemPrompt()` method supporting custom terms and selection context integration
  - Added default rewrite temperature constant (0.3)
  - Preserved system prompt builders for email, prompt, and generic improvement modes
- **DampfAblassenWorkflow.swift**: Migrated from hardcoded provider to dynamic provider selection; threaded memoryContext parameter for archive-aware context injection
- **EmojiTextWorkflow.swift**: Migrated from hardcoded provider to dynamic provider selection
- **TextImprovementWorkflow.swift**: Migrated from hardcoded provider to dynamic provider selection; threaded memoryContext parameter for archive-aware context injection
- **TranscriptionWorkflow.swift**: Updated to use effectiveCustomTerms (combining user custom terms + ranked memory terms) for Whisper hint injection
- **ModeConfig.swift**: Extended with `useMemoryContext` flag per rewrite mode to gate Memory context injection (TextImprover/DampfAblassen only)
- **SettingsContentView.swift**: Added mode management UI with ModeCardView integration; added Archive and Memory toggle controls with privacy/clearance options; code formatting improvements
- **ModeConfig.swift**: Renamed `RewriteBackend.appleIntelligence` → `.local` with user-facing label "Lokal" for clarity; added tolerant decoder to safely migrate legacy settings files that reference the old "appleIntelligence" key
- **DESIGN.md**: Clarified picker guidance to use `.segmented` only for 2–3 short options (with long labels defaulting to Menu-Picker); renamed "Apple-Intelligence-Hinweis" section to "Offline-/Lokal-Hinweis" for terminology consistency
- **AppSupportPaths.swift**: Added paths for archive storage (history.json) and Memory store (memory.json) with 0600 file permissions for privacy

### Fixed

- Provider selection now respects backend configuration and availability
- **Privacy fix**: Transcription now runs locally in secure offline mode using WhisperKit — audio no longer leaves the device
- **Fail-closed**: macOS < 26 with forced offline mode no longer silently falls back to OpenAI — strictly enforces local-only processing
- **Silent downgrade prevented**: Migration no longer forces `secureLocalModeEnabled=false` — user's offline choice is preserved
- **Default names**: Correct fallback names when selection context is unavailable
- **EditSelection guard**: `editSelection` workflow only activates with genuine text selection, not empty selections
- **Reply context path**: Cleaned up reply context path handling in workflow execution
- **Clipboard fallback**: Improved handling of auto-paste fallback mechanism

## [1.3.1] - 2026-12-05

Build 9.

### Fixed

- Global dictation shortcuts recover after a missed key release. A fresh press of the same key can trigger the shortcut again.
- rede checks its keyboard event tap while running and restores it if macOS reports it as disabled or invalid.

## [1.3.0] - 2026-12-04

Build 8.

### Added

- **Audio files in Shortcuts**. The “Audiodatei transkribieren” action returns text using the active
  secure local or OpenAI processing mode and leaves the original audio file intact.

### Changed

- **Offline Whisper preparation**. Installing or repairing a supported model stores the tokenizer
  files needed for offline use. An older installation with missing files reports that it needs repair.
- Update the bundled Moonshine Voice dependency to 0.1.6.

### Fixed

- When online live transcription is still connecting at hotkey release, rede waits up to 250 ms for
  the session handshake before switching to the saved recording. Preview-only local sessions finish
  through the saved recording as soon as the preview closes.
- Retry the OpenAI file model after dropping an explicitly rejected optional hint. Use Whisper-1 only
  when OpenAI reports the current model unavailable.
- Clearing writing memory blocks pending analysis from recreating deleted entries. A cancelled
  transcription stops before any further upload attempt.
- Dictation hotkeys work with Caps Lock enabled, and the menu’s quit action stays reachable in a short popover.
- When the clipboard changes before a delayed paste, rede offers manual copying of the result.
- Moonshine verifies each model file when opening it.

## [1.2.0] - 2026-12-04

Build 7 moved the processing switch to the main menu and added dedicated model and memory windows.
It expanded context from the active app and added opt-in Apple Mail thread context and local thread
history. Local live text is available through Apple Speech and Moonshine German Small. This release
ships Moonshine Voice 0.1.5.

[1.3.1]: https://github.com/aslomon/rede/releases/tag/v1.3.1
[1.3.0]: https://github.com/aslomon/rede/releases/tag/v1.3.0
[1.2.0]: https://github.com/aslomon/rede/releases/tag/v1.2.0
