<div align="center">

# 💬 rede

### Sprich. Es wird Text.

**Native dictation on Mac and iPhone. Write in the menu bar, in the iPhone editor or with the rede keyboard.**

No account. No cloud requirement. No telemetry. Bring your own OpenAI key only if you _want_ the online path.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Universal](https://img.shields.io/badge/Universal-arm64%20%2B%20x86__64-blue)
![Swift 5.10](https://img.shields.io/badge/Swift-5.10-orange?logo=swift)
![Local-first](https://img.shields.io/badge/Local--first-no%20telemetry-brightgreen)
![llama.cpp](https://img.shields.io/badge/Local%20AI-llama.cpp-purple)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow)

**[↓ Download](https://github.com/aslomon/rede/releases/latest)** · **[🌐 Website](https://aslomon.github.io/rede/)** · **[📸 Screenshots](#-screenshots)** · **[🛠️ Build from source](#️-build--run-from-source)**

</div>

> **iPhone source preview.** See the [editor and keyboard guide](RedePhone/README.md) for builds, gestures, setup, privacy and differences from the Mac app. The download link and the following release notes refer to macOS.

> 🇩🇪 The app UI is **German** (informal, by design). Code, docs and this README are English.

> **[Version 1.3.1 (build 9)](https://github.com/aslomon/rede/releases/tag/v1.3.1)** restores global dictation shortcuts after a missed key release or a disabled keyboard event tap.
> The macOS ZIP uses the project's local signing identity. Apple has not notarized it.

---

## Why rede is not "just another dictation app"

Most Mac dictation tools stop at speech-to-text. rede starts there and keeps going: it **transcribes**,
then **rewrites** what you said into the thing you actually need — and it can do the AI part **locally**,
on a model it downloads and runs itself. It **learns your words**, **remembers how you write**, and
**shows which models fit your Mac's memory**. It's free, open source (MIT), and German-first.

The honest one-liner: **a local-AI writing workflow that happens to start with your voice.**

---

## 🔥 What makes it special

### 🧠 A bundled local-AI runtime — zero setup

Local rewriting runs on a **bundled [llama.cpp](https://github.com/ggml-org/llama.cpp) server** the app
starts on `127.0.0.1`. **No Ollama, no Docker, no `pip install`, no separate runtime.** rede downloads
GGUF model files, checksum-verifies them, and runs them itself — and in secure local mode
transcription runs on device too: **WhisperKit / Core ML** as before, or the optional **Apple Speech**
and **Moonshine** engines (next section). In secure local mode, your dictation audio and text **stay on
your Mac**; with the online path selected, none of these local engines or models is used. (Model
downloads and update checks are separate network calls that carry no content — see
[Privacy](#-privacy--by-proof-not-by-promise).)

**Online or local is one exclusive choice** under **modelle → verarbeitung** (in the menu bar popover or
the **rede modelle** window). **Online**: all
transcription, live text and rewriting go to OpenAI, and nothing is processed on a local engine in its
place. **lokal · sicher**: all of it runs on your Mac, and nothing is sent to OpenAI. rede does not
switch from one side to the other when something fails — a fallback stays on the side you chose. Your
saved settings for the side you are not using (for example your Apple Speech engine or the local live
switch) are kept and take effect only when you switch to that side.

### 🎙️ Local speech engines and local live text

With **verarbeitung** set to **lokal · sicher**, you choose in the **lokale spracherkennung** card of the
**rede modelle** window what transcribes locally; the **modelle** tab only shows its status and opens the
window. The card, its engines and local live text appear only under **lokal · sicher**; with **online**
selected they are not shown and rede does not transcribe locally in their place:

| Engine                                         | Needs                      | Notes                                                                                                                                  |
| ---------------------------------------------- | -------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| **Whisper** (WhisperKit / Core ML)             | macOS 14+                  | The existing choice and still the default. Also the only fallback.                                                                     |
| **Apple Speech**                               | macOS 26+, Apple Silicon   | Uses the German speech assets macOS itself downloads and manages.                                                                      |
| **Moonshine · Deutsch** (German Small) | macOS 14+                  | About 122 MB, MIT license. Files come from `download.moonshine.ai`; each one is checked against a pinned SHA-256 before it is used.    |

rede 1.3.0 uses Moonshine Voice 0.1.6.

- **Nothing happens by itself.** Choosing an engine only saves your preference. Only an explicit action
  fetches anything: **laden** (Moonshine, Whisper, GGUF models) or **vorbereiten** (Apple's language
  data, via macOS). **prüfen** re-checks files that are already installed, offline. rede never switches
  your engine or downloads a model at launch, and the Whisper model you already chose stays as it is.
- **Removing is per engine.** Deleting a Whisper or GGUF model asks first, then deletes its files at once
  — they do not go to the Trash. Only Moonshine's **entfernen** moves its files to the Trash. Whisper's
  **neu laden** removes the files and loads them fresh; a GGUF row's **neu prüfen** only re-reads the disk.
- **Local live text** (**live-text lokal beim sprechen**, off by default) shows your words in the
  floating pill while you speak — **on your Mac, only under lokal · sicher**. It is the local
  counterpart of OpenAI live text, which belongs to the online path only: just the side you selected
  can run. Your saved choice for the other side stays stored and does nothing until you switch.
- **When live finishes cleanly,** rede reuses that text instead of transcribing again. **A result that
  is incomplete or failed is not trusted:** rede transcribes the recording afterwards with your already
  installed local Whisper model, and with nothing else — local engines never fall back to the cloud.
  Without an installed Whisper model there is no fallback. Cancelling discards the run.
- **Honest limits.** Both engines give German live text, but names and e-mail addresses sometimes come
  out wrong, and "finished cleanly" does not mean every word is right. rede's own vocabulary correction
  still runs afterwards and helps with some names, not all. We don't claim either engine is more
  accurate or faster than Whisper — or accurate in general.

### 🗂️ A model catalog that grows by itself — with RAM-fit hints, not a "best model" verdict

- **A curated, checksum-pinned catalog** from small Macs to large ones. The newest catalog entries,
  Gemma 4 12B (Q4_0, 7.2 GB) and Qwen3.8 27B (Q4_0, 16.1 GB), are shown first among models you haven't
  downloaded; smaller Qwen3.5 (4B, 9B) and Gemma 4 (E2B, E4B) options and the older Qwen3 (1.7B–32B)
  and Gemma 3 (4B–27B) entries remain. The new entries use exact publisher revisions and SHA-256 pins.
  New entries carry the tags _neu_ and _nicht lokal geprüft_ until that exact file has been load-tested;
  _lädt und läuft_ means only that the file loaded and ran with the llama.cpp build shown on its tag,
  not that it writes well. A GGUF file downloads only when you press **laden**.
- **One row per model in the models window.** Each row shows family, generation, parameters, quantization,
  size, license and the catalog date. No marketing blurb and no quality adjective is shown. The window
  groups installed models first, then the current generation, then older generations and models too large
  for your Mac (both collapsed). Grouping does not change which model is active.
- **A live Hugging Face feed** that checks the 32 most recently updated `ggml-org` GGUF repos, a bounded
  discovery pool by update time, not a popularity ranking or a complete release list. It accepts
  single-file Q4_K_M or Q4_0 exports, skips draft/MTP and multimodal-projection companion files, hides
  models already installed or too large for your Mac, and pins each download to the repository revision
  and LFS hash it returned. The feed tells its outcomes apart: offline, an HTTP error, an unreadable answer, an interrupted
  connection and an answer with nothing left to show each read differently. After a failed check the rows
  from the last successful one stay, marked with their age, and the reload button asks again.
- **Any `.gguf` URL** — paste a link to a niche fine-tune and run it on the spot.
- **RAM fit, not a quality recommendation.** rede reads your chip, RAM and free disk and tells you
  whether a model's estimated memory need fits comfortably, tightly or not at all, and disables **laden**
  when the disk is too small. It does **not** pick a "best" model for you: the candidates we tested did
  not reliably keep every fact intact in rede's own small German rewrite checks, so no entry is
  promoted. Where rede has checked an exact file itself, the models window shows that check as a neutral
  count next to the file, not as a score or a ranking. Fitting in RAM or loading successfully says
  nothing about rewrite quality. The Qwen3.5 and Gemma 4 entries are listed for you to try, unranked.
  Sizes and RAM figures are estimates, not a speed promise.
- **Context window.** How much text a local model sees at once is set by the running server, not by the
  model card — a "128K" figure on a model card is not what rede serves. Local models run with a
  conservative **4K-token** window. Only one exact file — a Gemma 4 E4B Q4_K_M you may already have
  installed (the publisher withdrew that quantization, so rede doesn't offer or recommend it, but your copy
  keeps working) — has a measured larger window: 16K on a 48 GB Apple Silicon test Mac, a smaller
  estimate on smaller Macs. Qwen and every other model stay at 4K, so long context is trimmed harder on
  the local path than online.
  The larger-window measurement used llama.cpp b9360; it has not been repeated with b11808.

### 🧩 Context and Memory in every app (opt-in, stored on your Mac)

- **Context from the app you're in** — rede starts from the focused field and your selection and, where
  the app exposes it through Accessibility, adds the nearest clearly scoped document or article around
  your cursor. Capture is capped at 128K characters; from that, rede keeps the most relevant pack — at
  most 96K characters online, and only what the local model's real token budget allows locally. It
  never screenshots your desktop, skips sidebars, feeds, navigation and password fields, and changes
  nothing in the other app. If an app doesn't expose its text, rede falls back to field and selection
  and says so. This is general support — **not Apple-Mail-only, and no promise of full context in every
  app**; the Word, Pages and Electron handling is contract-tested only, not yet proven in those apps.
- **Field text, per mode, with its route shown.** Each rewrite mode has its own switch for reading the
  text of the focused field. New E-Mail and Prompt modes start with it on, other new modes with it off.
  The overview in the **gedächtnis & privatsphäre** window states where that text goes on the active path:
  with **online** it travels with the rewrite request to OpenAI; with **lokal · sicher** it stays on your Mac.
- **Memory in every app** — your **vocabulary** (names, jargon, domain terms, with **fuzzy correction**
  for words speech recognition mangles) and relevant earlier _rede-generated_ writing examples from
  across your ordinary destinations (e-mail, chat, document) inform the rewrite. Prompt and code
  targets never receive raw mail facts. Raw text from arbitrary documents is not stored permanently.
- **Semantic writing memory** — opt in, and rede can recall **how you phrased similar cases before** and
  feed that back as quiet background context. A **local vector store** (a `nomic-embed-text` GGUF on a
  second llama.cpp server) embeds rede's finished drafts on your Mac and keeps them for at most
  **30 days / 300 records**. Its model is managed in the **gedächtnis & privatsphäre** window, not with the
  rewrite models, and it runs on this Mac on both the online and the local path.
- **Correction learning** — rede mines the edits you make to its output and gets better at _your_ style
  over time.

Memory is **stored** locally, but stored locally is not the same as never sent: when a mode rewrites
online and uses memory or context, the matching snippets and terms are part of that request to
OpenAI. In secure local mode they stay on your Mac.

### ✉️ Apple Mail — a deeper opt-in connector and permanent thread Memory

Two additional switches, both **off by default** and independent of each other. Neither limits the
all-app context above.

- **Apple Mail connector.** Switching it on (with Mail running) makes macOS ask for Automation
  permission for Mail — the only prompt; if you decline, rede falls back to field context and says so.
  After that rede reads Mail **only when you start a dictation**: the selected messages
  of the front viewer and the visible messages linked to them by their References / In-Reply-To
  headers — metadata first, bodies only for linked messages. No passive watching, no mailbox crawl, no
  attachments, no message source, and never the text of an outgoing draft. For a reply draft rede
  matches subject, participants and the quoted text — a heuristic, not proof. Earlier messages that
  Memory already holds can fill gaps. Bounds: 200 messages, 200K characters per message, 2M in total and
  3 seconds; the rewrite gets a smaller, relevance-ranked pack. A closed set of references **never means
  the thread is complete or the latest**. How much of a thread Mail exposes can vary; rede reports what
  it could read.
- **Mail thread Memory** (permanent). Only with this second switch on does rede keep the raw text of
  the Mail threads you actually opened — private local files under
  `~/Library/Application Support/rede/mail-memory/v1/` (folders 0700, files 0600), with no expiry until
  you move them to the Trash. At 2 GB or 20,000 threads storing pauses and what is there stays. In the
  **gedächtnis & privatsphäre** window (facet **gedächtnis**) you can trash and restore single threads, or
  clear everything after confirming — also while storing is off, without turning it on. Drafts are never stored. This is separate from the
  30-day / 300-record writing store above.
- **Stored locally ≠ never sent.** Retrieved Mail context goes to OpenAI if the current mode is online
  and its context and Memory settings allow it; in secure local mode it stays on your Mac. Looking up
  Memory while you dictate never starts a model or downloads anything — if the semantic index isn't
  ready, rede falls back to a simple text match. We make no claim about how good the matches are.
- The small excerpt for automatic purpose detection is **unchanged** (below); a Mail thread never goes
  into it.

### Personal writing style

In **gedächtnis**, enable **meinen schreibstil nutzen** to adapt dictation and rewrites to sentence
length, structure and paragraph rhythm. This switch starts off and pauses with history. It needs
three different saved dictations or prompts of at least five words each. Each device derives its
own profile, using up to 40 recent samples. An explicit tone or format takes precedence.
This feature sends only preset style hints alongside the current text to the selected writing
model. It does not attach archive samples. The separate writing examples setting is independent.
With OpenAI enabled, correcting a plain dictation can add a billable request. If correction fails,
rede keeps the original transcript.

### Automatic purpose detection on Mac

In **modelle**, enable **automatik · lokal** for the secure local path or enable the separate
switch under **online-extras** for OpenAI. Then enable **zweck lokal erkennen** or
**zweck mit OpenAI erkennen** in each rewrite mode where you want it. The two paths save separate choices. Plain dictation bypasses purpose detection.

The decision uses the finished transcript. An email draft, a prompt for an AI, or a social post
gets its own formatting instructions. You can dictate a correction at the end or ask for a
friendlier tone. A request to the recipient stays in the message. An uncertain result keeps your
usual rewrite, and your own mode instructions take precedence. Password fields and selection
editing skip purpose detection.

- **Local** uses Apple Intelligence when available. It can use the destination category.
  Offline rules handle unavailable models, timeouts and transcripts over 6,000 UTF-8 bytes.
- **OpenAI** uses Decisions. Its input can include the complete cleaned dictation up to 2,000
  characters, 800 characters of selection, the app name up to 80 characters, and up to 800
  characters of field text with the extra field permissions. Longer dictations use local rules
  for classification. Transcription and rewriting still use their selected providers. A decision
  timeout after 2.5 seconds keeps the normal rewrite.

### ☁️ Online extras

Both live text and the OpenAI decision switch under **online-extras** are off by default.

- **Live text while you speak (OpenAI)** — the floating pill shows your words as they are recognized: settled
  text in solid, still-changing text a little quieter. The result is inserted when you stop, exactly as
  before; the live text is a caption, not typing. If live text can't deliver a usable transcript, rede
  transcribes the recording afterwards as usual. Audio is streamed to OpenAI _while_ you speak, so
  cancelling stops further sending but cannot recall what was already sent.
**Rewrite model and thinking effort (online path)** use a separate setting. New rewrite
modes start on **GPT-6 Luna**, the recommended default; you can pick another OpenAI model per mode. For
Luna, **denkaufwand** (thinking effort) is off by default and can be raised to medium, high or very
high — higher means a longer wait. For modes you already have, rede only _offers_ the switch to Luna
in a banner; it never changes them silently. GPT-6.1 Sol is the other curated choice, optional per
mode: with Sol, rede sends no thinking effort until you choose one (OpenAI's default applies meanwhile);
models you already saved stay as they are. The online prompt-improvement helper uses Luna with High
thinking effort.

### 🎯 Five purpose-built modes — speech in, the _finished thing_ out

Five hotkeys: four modes that each deliver a different finished artifact — dictation, e-mail, prompt, social post — plus an additional dictation shortcut that works like **Diktat**. Each hotkey is fully configurable.

### ✍️ The thoughtful details

- **Two-variant preview** — turn it on per mode and a rewrite pauses with **two versions** in the
  floating pill; pick the one you like.
- **Context awareness** — modes can optionally read the focused field, your selection and the nearby
  document to ground the rewrite (details above). On the online path that context travels with the
  rewrite request.
- **Improve-your-prompt** — every mode's system prompt is yours to edit, with a one-click
  "verbessern" that sharpens it using the same local/online engine.
- **It just pastes** — the result lands in the field you're already in, with a copy-only fallback if
  paste is blocked. Opt-in everything; calm defaults.
- **A calmer cancel** — in the floating pill's cancelled state the ✕ is centered and the shadow gets
  more room to fade.

---

## 🧭 Where things live

The menu bar popover has five tabs, switched with ⌘1–⌘5: **modi**, **modelle**, **wörter**, **gedächtnis**
and **app**. Heavy management opens in two standalone windows, **rede modelle** and **rede gedächtnis &
privatsphäre**, which share one size and the same words in their titles.

| Tab | What it holds | Where the detail lives |
| --- | --- | --- |
| **modi** | Recording and hotkeys (**aufnahme & tastenkürzel**), then every mode with its hotkey, prompt, model and context switches | The mode cards |
| **modelle** | The **verarbeitung** switch, one status row per card of the active path, and **modelle öffnen** | **rede modelle** window |
| **wörter** | Your identity, terms and replacements, and a status row for Memory | The tab itself; Memory in the **gedächtnis & privatsphäre** window |
| **gedächtnis** | Status of the stored dictations, Memory and Apple Mail, and the buttons that open the window | **gedächtnis & privatsphäre** window |
| **app** | Accessibility, installation and start, setup, updates, licenses and clean removal | The tab itself |

The **gedächtnis & privatsphäre** window has four facets:

- **übersicht** lists, for stored dictations, Memory, Apple Mail, field text and the two logs, what is kept
  and where it goes on the active path, with a jump to the place that controls it. It has no switches.
- **verlauf** holds stored dictations as text only, without audio, for 90 days. Its statistics sit in a
  collapsed group on top.
- **gedächtnis** holds the Memory master, the Apple Mail cards, the learning switch and the embedding model.
  Switching the Memory master on starts the one-time embedding model download (about 146 MB, no content of
  yours) if the model is missing; the embedding row's **laden** starts the same download.
- **protokolle** holds the app log (app names and window titles, no dictated text) and the learning log (your
  corrections, verbatim, for 30 days or 200 entries), each with its own clear action.

Dictation and rewriting follow the same processing choice. There is no mixed mode: transcription, live text
and rewriting all run on OpenAI, or all run on this Mac.

## 🎛️ The five modes

| Mode             | Default hotkey      | Speech in → finished thing out                                                              |
| ---------------- | ------------------- | ------------------------------------------------------------------------------------------- |
| **Diktat**       | `fn + Shift`        | Pure speech → clean text on the side you chose: OpenAI online, your local engine under lokal · sicher. Nothing else. |
| **Zusatz-Diktat** | `fn + Shift + Ctrl` | An additional dictation shortcut (formerly **Diktat lokal**). It works like **Diktat** and follows your global choice: OpenAI online, your chosen local engine under lokal · sicher. It is not a local-only shortcut. |
| **E-Mail**       | `fn + Ctrl`         | Rough spoken notes → a structured, ready-to-send e-mail (reads Sie/Du, can use field and document context; in Apple Mail optionally the open thread). |
| **Prompt**       | `fn + Option`       | A dictated task → a precise prompt for AI coding agents like Claude Code or Codex.          |
| **Social**       | `fn + Cmd`          | Spoken text → a social post with tasteful emoji (density adjustable).                       |

Rename any mode, rebind its hotkey, pick its model, rewrite its system prompt, set tone & context,
toggle memory/enrichment — or duplicate it for a different client or context. Online (OpenAI) or
secure local is **one exclusive global switch** under **modelle → verarbeitung**, not a per-mode
setting: every rewrite kind and every custom mode uses the side you selected. The **Zusatz-Diktat**
shortcut (formerly _Diktat lokal_) is just another dictation shortcut and follows that same switch;
there is no local-only shortcut, so if nothing should go to OpenAI, choose **lokal · sicher**. Your
existing modes, hotkeys, history and custom names are kept as they are.

---

### Transcribe a file with Shortcuts

In macOS Shortcuts, search for rede’s **Audiodatei transkribieren** action and pass it an audio file
from the previous step. The action returns text and
leaves the original file intact. In **lokal · sicher**, rede transcribes on your Mac. In **online ·
OpenAI**, rede sends a copy of the audio to OpenAI for transcription.

## 📸 Screenshots

|                     Menu bar                      |                        Local models                        |                       Modes                       |
| :-----------------------------------------------: | :--------------------------------------------------------: | :-----------------------------------------------: |
| ![Menu bar popover](docs/screenshots/menubar.png) | ![Local models manager](docs/screenshots/local-models.png) | ![Mode configuration](docs/screenshots/modes.png) |
|       Pick a mode, see its hotkey & backend       |   Install, activate & recommend GGUF models for your Mac   |  Tune prompt, tone, memory & enrichment per mode  |

_These captures come from an earlier build of the app, from before the rename to rede; the current
interface differs in places — they don't show the local speech card, local live text or the Memory
and Mail switches described above._

---

## 🔐 Privacy — by proof, not by promise

You don't have to trust a marketing claim; **the code is open, read it.**

- **Local-first & fail-closed** — secure local mode never silently falls back to the cloud, and it
  keeps OpenAI live text and automatic purpose detection from opening any OpenAI connection. Local
  speech engines never fall back to the cloud either: their only fallback is your installed Whisper.
  The online path is the mirror image: it never falls back to a local engine, only to another OpenAI
  model (for example `gpt-transcribe` to `whisper-1`).
- **No App Sandbox by design**, but a tight entitlement set: audio input, network client and Apple
  Events (Automation) — the last one is used only by the optional Apple Mail connector, and macOS asks
  you before it does anything.
- **`URLSessionConfiguration.ephemeral`** for network calls; temporary audio files are deleted after
  processing or cancellation (rede attempts this on every run).
- **Keychain-only** storage for your OpenAI key. **No accounts, no analytics, no hosted backend.**

```text
Online path only (verarbeitung = online; nothing below runs on a local engine):
Online transcription:        Your Mac → OpenAI Audio Transcriptions API
Live text, OpenAI (opt.):    Your Mac → OpenAI realtime transcription (audio streams while you speak)
Online rewriting:            Your Mac → OpenAI Chat Completions API
Purpose detection (opt.):    Your Mac → OpenAI Decisions API (bounded excerpt, 2.5 s timeout)

Secure local path only (verarbeitung = lokal · sicher; nothing below goes to OpenAI):
Local transcription:         Your Mac → WhisperKit / Core ML, Apple Speech or Moonshine (on device)
Local live text (opt.):      Your Mac → Apple Speech or Moonshine (on device, nothing uploaded)
Local rewriting:             Your Mac → bundled llama.cpp server (localhost)

On either path:
Embeddings:                  Your Mac → bundled llama.cpp embedding server (localhost)
Apple Mail connector (opt.): rede → Mail via Apple Events on your Mac (read-only, at dictation start)
Mail thread Memory (opt.):   Your Mac → private local files (no upload)
Model downloads:             Hugging Face → your Mac (checksum-verified GGUF files)
                             download.moonshine.ai → your Mac (Moonshine files, pinned SHA-256)
                             Apple → your Mac (Apple Speech language data, via macOS)
Update checks:               Your Mac → GitHub Releases (appcast, plus the signed archive if
                             automatic downloads are on)
```

The online path (optional) goes **straight to OpenAI with your own key** — no proxy, no telemetry in
between. Online or secure local is one exclusive global choice: online sends all speech, live text and
rewriting to OpenAI, secure local sends none of it, and every dictation shortcut follows that choice;
there is no local-only shortcut.

What to keep in mind:

- **Stored locally ≠ never sent.** Memory, vocabulary, field context and — if you turn Mail thread
  Memory on — retrieved Mail context live on your Mac, but on the online path the parts a mode uses
  become part of its OpenAI request. In secure local mode they stay on your Mac.
- **Live text from OpenAI sends audio while you speak.** Cancelling stops further sending; audio that
  has already been sent cannot be recalled. Local live text uploads nothing.
- **OpenAI's retention is OpenAI's.** How long OpenAI keeps requests is governed by your OpenAI
  account and its terms — rede makes no promise about it.
- **Mail thread Memory keeps raw text until you remove it.** It is off by default, opt-in, and
  separate from the 30-day / 300-record writing store. See [docs/privacy.md](docs/privacy.md).
- **Network use beyond your dictation** — update checks and model downloads you start — works in local
  mode too; none of it carries your content.

Read [docs/privacy.md](docs/privacy.md) before using with sensitive content.

---

## 🔄 Updates

rede checks the release feed on GitHub once a day and on demand, powered by
[Sparkle](https://sparkle-project.org) 2: a standard HTTPS request for `appcast.xml` that identifies the
app and its version — no system profile, no identifiers. By default a found update is also downloaded
in the background (the signed archive from GitHub Releases) and installed when you quit rede — rede
never forces a quit during a dictation. Both are switches in the **app** tab under **updates**, and choices you
already made are kept; with the daily check off, no scheduled update traffic remains. Archives are
verified against rede's pinned **EdDSA** key before extraction. That is separate from Apple
notarization, which rede does not have (see [Install & requirements](#-install--requirements)).

---

## ✅ Install & requirements

- macOS **14.0+** (Sonoma or newer). The app and its bundled local runtime are universal binaries
  (Apple Silicon and Intel); the optional Metal backend for local models is Apple Silicon only, and
  local-model speed on Intel Macs has not been evaluated. The Apple Speech engine needs macOS 26 on
  Apple Silicon; Whisper and Moonshine work from macOS 14.
- **Install:** download the `.zip` from the [latest release](https://github.com/aslomon/rede/releases/latest),
  unpack it and drag `rede.app` into Applications. The release is signed with a stable local
  identity (`rede Local Dev`) and is **not notarized**, so on a fresh install macOS may ask for
  confirmation: open **System Settings → Privacy & Security** and choose **Open Anyway**. That is
  not Apple Developer ID trust.
- For **local AI**: a few GB of free disk per rewrite model (about 1.3 GB for the smallest curated model,
  about 20 GB for the largest); the Moonshine speech engine is about 122 MB.
- For the **online path**: your own OpenAI API key (a ChatGPT subscription is not enough).
- **Microphone** permission, and **Accessibility** permission for direct paste and for reading
  context. **Automation** permission for Mail only if you switch on the Apple Mail connector.

The build from `main` pulls four Swift packages, pinned in `RedeMac/project.yml`:
[`argmax-oss-swift`](https://github.com/argmaxinc/argmax-oss-swift) 0.18.0 (WhisperKit),
[`moonshine-swift`](https://github.com/moonshine-ai/moonshine-swift) 0.1.6 (Moonshine speech engine),
[`swift-transformers`](https://github.com/huggingface/swift-transformers) 1.1.9 (Whisper tokenizers), and
[Sparkle](https://github.com/sparkle-project/Sparkle) 2.9.3 (updates).

---

## 🛠️ Build & run from source

Requires full **Xcode 26+** and [**XcodeGen**](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
The macOS 26 SDK is required to compile Liquid Glass APIs; the app still runs on macOS 14+ through availability-guarded fallbacks.
The Xcode project is generated from `RedeMac/project.yml` — edit that, not the `.xcodeproj`.

```bash
git clone https://github.com/aslomon/rede.git
cd rede

# 1. Build the bundled llama.cpp helper (universal binary + companion dylibs)
./scripts/build-llamacpp-helper.sh        # → prints the helper path and its SHA256

# 2. Build, install to /Applications and launch — bundling that helper
./build.sh --debug --install --run \
  --llamacpp-helper="<path-from-step-1>" \
  --llamacpp-helper-sha256="<sha-from-step-1>"

./build.sh --release --llamacpp-helper="…" --llamacpp-helper-sha256="…"   # release build
```

For quick UI iteration without the runtime, add `--allow-missing-llamacpp-helper` (local rewrite is then
unavailable).

**Signing.** `build.sh` signs with the stable local identity `rede Local Dev` when it exists (create it
once with `scripts/create-dev-cert.sh`) and falls back to ad-hoc signing otherwise; the stable identity
keeps Accessibility and Microphone permissions across rebuilds. Releases use that same local identity
plus EdDSA signatures for Sparkle updates. There is no Developer ID signing or Apple notarization yet —
see [docs/release-process.md](docs/release-process.md).

On first launch, the onboarding wizard walks you through permissions, processing path, models and a safe
test dictation. Slower walkthrough: [docs/setup.md](docs/setup.md), [docs/local-models.md](docs/local-models.md).

---

## 🏗️ Architecture (in one breath)

Layered **App → Features → Services**, native Swift + SwiftUI + AppKit:

```text
RedeMac/
  App/        Lifecycle, paste handling, menu-bar/pill/onboarding windows, the two hub windows, AppState
  Features/   Workflows, menu-bar UI, onboarding, settings, the models and memory hubs
  Services/   Recording, transcription (WhisperKit, Apple Speech, Moonshine and OpenAI, incl. optional
              live text), purpose routing, the llama.cpp runtime/catalog/download/embedding stack,
              memory (semantic writing store, vocabulary, correction mining, Mail thread store),
              hotkeys, storage, all-app context capture, the Apple Mail connector, Sparkle updates
RedePhone/
  App/        Editor, speech sessions, local preferences and rewrite choices
  Keyboard/   Custom keyboard controller and speech handoff
  Shared/     Input chooser, key layout, editing, document actions and handoff format
docs/         Setup, privacy, local models, roadmap and planning notes
web/          Bilingual marketing + docs website (Next.js, static-exported to GitHub Pages)
```

> The user-facing brand is **rede**.

---

## 🤝 Contributing

Contributions are welcome — especially anything that makes the project easier to build, understand or
fork. See [CONTRIBUTING.md](CONTRIBUTING.md), [SUPPORT.md](SUPPORT.md) (how to ask without sharing
secrets) and [ROADMAP.md](ROADMAP.md).

## 📄 License & origin

MIT — see [LICENSE](LICENSE); names/logos/icons are not trademarks (see [TRADEMARKS.md](TRADEMARKS.md)).
The bundled runtime is **llama.cpp** by ggml-org; GGUF models come from **Hugging Face** under their own
licenses. Speech engines: **WhisperKit** (Argmax), **Moonshine Voice** by Moonshine AI (MIT) and Apple's
Speech framework. rede is the standalone, heavily extended spin-off of the original open-source **Blitztext** by
[cmagnussen](https://github.com/cmagnussen/blitztext-app). Impressum & privacy for the website live under
`web/` (`/[locale]/impressum`, `/[locale]/datenschutz`) — fill in real details before a public launch.

<div align="center">

**Made for people who'd rather talk than type — and keep their words on their own machine.**

</div>
