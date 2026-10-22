# D2 design renewal delivery — 22 October 2026

The app-wide design renewal follows the corrected 20 October audit and the accepted D2 direction. Sonnet 5.5 implemented the UI, Opus 5.5 supplied the design brief, Codex independently reviewed the core and detail phases and verified the corrections. Haiku updated documentation; Sonnet corrected its factual mismatches against the final source. No public push or release was performed.

## Delivered surfaces

- Quick menu with the global processing selector. Build 6 put it in a strip with two window launchers; build 7 replaced the strip with a compact selector in the header (see DESIGN.md, „Start page (revised after build 6)“) and the hubs open from the `modelle` / `gedächtnis` tabs.
- Settings destinations: modi, modelle, wörter, gedächtnis, app; separate scroll identity and keyboard selection. Recording behavior belongs with modes/hotkeys; app maintenance has its own shorter area.
- Persistent models hub with exclusive online/local controls. Installed, current, older and oversized GGUF rows have consistent actions, neutral evidence, source/catalog dates and hardware estimates. Apple Speech and Moonshine also appear in local setup.
- Persistent memory/privacy hub: overview, history, memory and logs. Dependencies, local storage versus provider use, the optional embedding download and clear scopes are explicit. Paused Memory is displayed as paused.
- Setup uses the actual engine readiness. Online requires an OpenAI key and never a local Whisper fallback; route changes are guarded during a running workflow.
- Brand violet primary actions, consistent status/copy, larger small targets, named controls, reduced-motion handling, pill announcements and a persistent error line. The existing pill geometry and soft-shadow contract are preserved.
- README, local-model documentation, website text in both languages and DESIGN.md reflect the source.

## Audit disposition

| IDs | Disposition |
| --- | --- |
| A1, A3, A5 | Implemented model grouping, evidence semantics and common model rows/use actions. |
| A2 | Typed empty/offline/HTTP/invalid/transport outcomes, retry and check dates implemented. Discovery stays bounded; per-row upstream publication dates are unavailable and are not invented. |
| A4 | Selection/adoption and installed order intentionally unchanged. Non-durable clearing is explained; durable deactivation remains an owner decision. |
| A6 | GGUF RAM/disk estimates and disabled reasons implemented; no fabricated ASR RAM figures or token measurements. |
| B1-B4 | Hubs, navigation/scroll identity, task grouping and terminology implemented. |
| C1-C2 | Source-backed disclosures and effective-state indicators implemented; saved consents, retention and collection defaults unchanged. |
| C3 | Both log clears exposed with confirmation and scope. Existing window-title logging unchanged. |
| D1 | Announcements/error readability implemented; keyboard variant choice deferred to preserve paste-target focus. |
| D2 | Status/readiness and copy-only wording aligned. |
| E1-E3 | Labels, shortcuts, reduced motion, type/target floors and brand primary tint implemented; actual VoiceOver speech, contrast, dark-mode rendering and dynamic-size rendering unmeasured. Immediate term removal has no new undo. |
| E4 | DESIGN and destructive-action scope copy reconciled; historical instructions marked superseded. |
| F1 | Engine-aware local setup, online key gate and recap/readiness aligned. |

## Verification and limits

Universal Release 1.2.0 build 6 compiled successfully for arm64 and x86_64. Deep/strict code-signature verification passed using the existing local identity. The existing b11808 helper is retained. Website dictionary ESLint and diff whitespace checks passed. Source review found no remaining blocking findings after corrections.

The owner waived functional tests. No test suite, dictation, microphone, Mail activity, benchmark, provider inference or model download was run for this design delivery. Existing onboarding test expectations were maintained but not executed. Native visual rendering, accessibility speech and real dictation are unverified; compilation and signing do not establish those.

Default SwiftLint over touched files still reports 12 inherited serious style violations and 83 warnings (the old corresponding files had 14 serious violations). No serious violation remains in newly added files; six advisory warnings there concern SwiftUI trailing-closure patterns and the existing master terminology. A global style cleanup is outside this design task.

The previous installed app and a private settings snapshot are retained for rollback. Installation preserves saved processing, model, reasoning effort, speech choices and privacy settings; the installation receipt records the result.

## Start-page follow-up — build 7

The owner rejected the new dashboard-like launcher strip on the menu-bar start page. A focused Sonnet5.5 1M revision removes that strip, puts the existing locked online/local selector in the brand header, and groups recent dictations into one quieter card. Modes now follow the header directly. The settings/hub routes and every stored choice remain available and unchanged. DESIGN.md records the revised hierarchy.

Independent Codex source review approved commit83ffebe. Universal Release build7 and deep/strict signing passed. No functional test or native rendering check was performed; the menu app could not be bound through CUA without an open popover.
