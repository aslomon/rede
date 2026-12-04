# Local Models

rede can run speech recognition and text rewriting entirely on your Mac. The app bundles no model; every
model file is fetched only after an action you take. This page covers the three local speech engines,
local live text, and the local rewrite (GGUF) models.

Everything on this page is used only when **verarbeitung** is set to **lokal · sicher**. Online or local
is one exclusive choice: with **online** selected, all transcription, live text and rewriting go to
OpenAI and nothing runs on a local engine in its place; with **lokal · sicher**, all of it runs on your
Mac and nothing goes to OpenAI. Choices you saved for the side you are not using (your speech engine,
the local live switch, the selected GGUF model) are kept and take effect only when you switch to that
side.

## Where Model Settings Live

- **modelle** tab (menu bar popover): the **verarbeitung** switch, one status row per card of the active
  path, and **modelle öffnen**. It reads local state and downloads nothing.
- **rede modelle** window: all model management for the active path only. Under **online** it shows
  online extras, the OpenAI key and the model offer. Under **lokal · sicher** it shows local speech
  recognition, Whisper, the language model and **dieser Mac** (chip, memory and free disk, which the fit
  hints are based on). Cards of the other path are hidden, not dimmed, and your saved choices for that
  path stay stored.
- **rede gedächtnis & privatsphäre** window, facet **gedächtnis**: the embedding model used by semantic
  writing memory. It is auxiliary Memory behaviour, not part of the online or local choice, and it runs on
  this Mac on both paths. The one-time download (about 146 MB, no content of yours) starts when you press
  **laden** in its row or when you switch the Memory master on (or the semantic e-mail memory setting) and
  the model is missing; the master caption names it. Nothing downloads it at launch.

In every installed model row, the green check means *active* only. **nutzen** makes a model the active
one; **nicht nutzen** clears that choice and deletes nothing. An installed but unused model is shown as
plain text. Clearing a choice is not a lasting off switch while a model stays installed: under
**lokal · sicher**, rede may choose the first loaded model again at launch or when a model view opens,
as the note under **nicht nutzen** says.

## Local Speech Engines

Set **verarbeitung** to **lokal · sicher**, then use the **lokale spracherkennung** card in the **rede
modelle** window. The **modelle** tab shows a status row for it and opens that window; it has no engine
chooser of its own. The choice applies to every transcription while **lokal · sicher**
is selected, including the additional dictation shortcut (`fn + Shift + Ctrl`, formerly **Diktat lokal**). That
shortcut follows the global choice like any other dictation; there is no local-only shortcut. With
**online** selected the card is not shown and rede does not transcribe locally.

| Engine | Requirements | Where the files come from | Size |
| --- | --- | --- | --- |
| Whisper (WhisperKit / Core ML) | macOS 14+ | Hugging Face (`argmaxinc/whisperkit-coreml`) | 216 MB to 632 MB, by model |
| Apple Speech | macOS 26+, Apple Silicon | Apple, through macOS (German language assets) | managed by macOS |
| Moonshine · Deutsch (German Small streaming, Moonshine Voice 0.1.6) | macOS 14+ | `download.moonshine.ai`, each file checked against a pinned SHA-256 | about 122 MB, MIT license |

How the choice behaves:

- **Whisper stays the default.** If you never choose another engine, nothing changes for you.
- **Choosing an engine only saves a preference.** It does not download anything, does not change the
  Whisper model you picked, and does not touch the live text switches. rede never switches your engine or
  downloads a model at launch, and a model or engine choice you made earlier is respected.
- **Only explicit actions fetch files:** **laden** (Moonshine, Whisper, GGUF) and **vorbereiten** (Apple
  Speech, which asks macOS to install the German speech assets from Apple). Switching **verarbeitung** to
  **lokal · sicher** never starts a download, not even when Whisper is the chosen engine and its model is
  missing.
- **prüfen** re-checks files that are already installed. It works offline and loads nothing. In a GGUF or
  embedding row, **neu prüfen** is the same kind of check: it re-reads the disk.
- **entfernen** (Moonshine) moves the files to the Trash; the space is freed when you empty it. Whisper's
  **neu laden** removes its files and loads them fresh. macOS manages the Apple assets, so rede cannot
  remove them.
- **lokal · sicher is available once your chosen engine is ready** — Apple Speech or Moonshine as well as
  Whisper. You do not need a Whisper model installed for that; it only serves as the fallback below.
- A row says what is missing and what happens meanwhile. If the chosen engine isn't ready, rede uses your
  installed Whisper model instead; without one it cannot transcribe locally.
- After the files are in place, recognition itself needs no network.

### Local live text

**live-text lokal beim sprechen** is its own switch, off by default. With it on, the floating pill shows
your words while you speak, recognized on your Mac by Apple Speech or Moonshine.

- It is available only with **lokal · sicher** selected, and it uploads nothing. With **online** selected
  the switch is not shown and does nothing; its saved position is kept for when you switch back.
- It is the local counterpart of the OpenAI live text under **online-extras**, which uses a remote
  service, belongs to the online path only and opens no connection in secure local mode. Only the live
  text of the side you selected can run.
- If live finishes cleanly, rede reuses that text and skips the second transcription. "Cleanly" means the
  session ended completely, not that every word is right.
- If live is incomplete or fails, rede does not trust the partial result and transcribes the recording
  afterwards with your installed local Whisper model. There is no cloud fallback from a local engine;
  without an installed Whisper model there is no fallback at all. A cancelled run is discarded.
- Both engines give German text, but names and e-mail addresses sometimes come out wrong, so check
  important details before you send. rede's own vocabulary correction still runs afterwards and helps
  with some names, not all. We make no claim that either engine is more accurate or faster than Whisper.

## Whisper: Recommended First Model

Use Whisper Small for the first local test. It is multilingual, supports German, and is much lighter than the large variants.

- [argmaxinc/whisperkit-coreml: openai_whisper-small_216MB](https://huggingface.co/argmaxinc/whisperkit-coreml/tree/main/openai_whisper-small_216MB)

Local cache path:

```text
~/Library/Application Support/rede/models/whisperkit/openai_whisper-small_216MB
```

Moonshine files are stored under `~/Library/Application Support/rede/models/asr/`.

## Whisper: Other Compatible Models

You can also install larger WhisperKit CoreML models into the same cache directory:

- [openai_whisper-large-v3-v20240930_626MB](https://huggingface.co/argmaxinc/whisperkit-coreml/tree/main/openai_whisper-large-v3-v20240930_626MB)
- [openai_whisper-large-v3-v20240930_turbo_632MB](https://huggingface.co/argmaxinc/whisperkit-coreml/tree/main/openai_whisper-large-v3-v20240930_turbo_632MB)

The app detects installed model folders that contain `AudioEncoder.mlmodelc`, `MelSpectrogram.mlmodelc`, and `TextDecoder.mlmodelc`.

## Install From The App

Open the **modelle** tab in the menu bar popover and click **modelle öffnen**, or open the **rede modelle** window directly. Choose a Whisper model there and click **laden** to install it into the local cache. Picking **lokal · sicher** under **verarbeitung** does not start a download; if Whisper is the chosen engine and its model is missing, use **laden** there as well.

Deleting a Whisper or GGUF model (and the embedding model) asks for confirmation first, then deletes its files from the local cache at once; they do not go to the Trash and the space is free immediately. Only Moonshine files go to the Trash.

After the model is installed, the rede transcription workflow can run in local mode. Rewriting workflows run locally when a local llama.cpp (GGUF) model is selected and **lokal · sicher** is on; the choice between online and local processing is one exclusive global switch, not a per-mode setting, and it covers every rewrite kind and every custom mode. If a step fails, rede stays on the side you chose; it never falls back from local to OpenAI or the other way round. Download and manage GGUF rewrite models in the **rede modelle** window. Under **lokal · sicher** that window also holds the **lokale spracherkennung** card for Apple Speech and Moonshine, next to Whisper and the GGUF models; the embedding model is managed separately, in the **rede gedächtnis & privatsphäre** window (see [Where Model Settings Live](#where-model-settings-live)).

## Optional Manual Install

If you prefer the CLI path, install the Hugging Face CLI so the `hf` command is available:

```bash
python3 -m pip install --upgrade "huggingface_hub[cli]"
```

Create the local model cache:

```bash
mkdir -p "$HOME/Library/Application Support/rede/models/whisperkit"
```

Download the recommended first model:

```bash
hf download argmaxinc/whisperkit-coreml \
  --include 'openai_whisper-small_216MB/*' \
  --local-dir "$HOME/Library/Application Support/rede/models/whisperkit" \
  --max-workers 4
```

Expected folder layout:

```text
~/Library/Application Support/rede/models/whisperkit/
  openai_whisper-small_216MB/
    AudioEncoder.mlmodelc/
    MelSpectrogram.mlmodelc/
    TextDecoder.mlmodelc/
```

If the folder is nested differently, the app will not detect the model.

## Local Rewrite Models (llama.cpp / GGUF)

rede rewrites locally with a bundled llama.cpp server on `127.0.0.1`. The 2026-10-22 refresh adds
**Gemma 4 12B Q4_0** (7.22 GB, approximately 10.5 GB runtime RAM) and **Qwen3.8 27B Q4_0**
(16.06 GB, approximately 19.5 GB runtime RAM), ahead of the other available catalog entries.
Both downloads are pinned to immutable publisher revisions and SHA-256 checksums. Smaller Qwen3.5
(4B, 9B) and Gemma 4 (E2B, E4B) options remain available, as do legacy Qwen3 and Gemma 3 entries.
Presentation order does not change installed-model adoption or saved selections.

The bundled runtime is pinned to **llama.cpp b11808** (2026-10-22). Its official arm64 and x86_64
release archives are combined into a universal helper; the optional Metal backend is arm64-only.
The new model files have not been benchmarked or run through a dictation/rewrite session in rede.
A matching GGUF architecture and a checksum establish format and artifact identity, not quality.

The secondary Hugging Face feed queries the 32 most recently updated `ggml-org` GGUF repos, accepts
single-file Q4_K_M or Q4_0 exports, and pins downloads to the returned repository revision and LFS
hash. It excludes draft/MTP and multimodal projection companion files, and it hides models that are
already installed or too large for your Mac. This bounded discovery pool is not a complete list of the
latest releases or a runtime-compatibility guarantee. The feed shows its scope line, the time of the last check and a reload button.
It tells its outcomes apart: offline, an HTTP error (with the status), an unreadable answer, an
interrupted connection, and a successful answer with nothing left to show, which is not an error. After a
failed check the rows from the last successful one stay, marked with their age. The check time is when
rede asked, not an upstream release date.
You can also load a `.gguf` URL. Normal in-app GGUF downloads require pressing **laden**.

### What the tags mean

- **neu** marks entries added in the current catalog refresh.
- **nicht lokal geprüft** means rede has no recorded load test of that exact file with its llama.cpp build.
- **lädt und läuft** (with the build and date shown) means that exact file loaded and ran with that build.
  It is historical evidence for that file, not a minimum runtime version and not a quality verdict.
- **N von M synthetischen fällen bestanden** appears only for an exact file that rede has checked itself,
  on a small set of synthetic German rewrite cases. It is a neutral count, not a score, a ranking or a
  recommendation.
- Each row also shows the catalog date (**katalogstand**): the day that entry's publisher metadata was last
  verified, not a release or "added" date. Legacy rows show **unbekannt**.

### No automatic quality recommendation

rede reads your chip, RAM and free disk and shows whether a model's estimated memory need fits
comfortably, tightly or not at all; **laden** is disabled when the disk is too small. That is
availability, not quality. rede does **not** currently recommend a model.

The reason is short: a recommendation would need a model that keeps every fact intact when it rewrites
German text, and the candidates we tested in rede's own small rewrite checks did not do that reliably.
So no entry is promoted and no winner is named. Where rede has checked an exact file itself, the models
window shows that check as a neutral count next to the file; it is not a quality score or a ranking. The
other new entries have not been tested for rewrite quality at all. Fitting in memory, or loading
successfully, tells you nothing about how well a model rewrites; try a model on your own text before you
rely on it. RAM figures are estimates, not a speed promise.

If you already use a Gemma 4 E4B Q4_K_M file, it stays valid and selected. The publisher has withdrawn
that quantization, so rede does not offer it as a download or recommend it again.

### Online models and local speech (2026-10-22)

The curated online rewrite choices are **GPT-6 Luna** and **GPT-6.1 Sol**. Luna remains the inexpensive
default; explicit saved models and thinking efforts are preserved. The online prompt-improvement
helper also uses Luna with High effort. Legacy migration uses separate historical model constants,
so it cannot silently move an existing installation to Sol. GPT-4o remains only the missing-ID
decode default for old settings, and GPT-4o mini remains the compatibility fallback when a selected
online model is unavailable. Neither is promoted in the current curated menu. File transcription uses
**gpt-transcribe**; live transcription uses **gpt-live-transcribe**. These IDs are current in the
[official transcription guide](https://developers.openai.com/api/docs/guides/transcription).

For local live German dictation on macOS 26, **Apple Speech** continues to use the OS-managed speech
assets. Moonshine German Small Streaming remains pinned to its 2026-08-24 artifacts. Qwen3-ASR,
Parakeet v3 and Voxtral were researched, but are not advertised as working engines: they require a
separate native adapter/runtime. A newer hosted Qwen ASR service is not a downloadable local model.
The global Online/Local choice is unchanged; updating the catalog never switches providers.

Sources: [Gemma 4 12B](https://huggingface.co/google/gemma-4-12B-it),
[GGUF export](https://huggingface.co/ggml-org/gemma-4-12B-it-GGUF),
[Qwen3.8 27B](https://huggingface.co/Qwen/Qwen3.8-27B),
[GGUF export](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF),
[GPT-6 Luna](https://developers.openai.com/api/docs/models/gpt-6-luna),
[GPT-6.1 Sol](https://developers.openai.com/api/docs/models/gpt-6.1-sol),
[llama.cpp b11808](https://github.com/ggml-org/llama.cpp/releases/tag/b11808).

### Context window

How much text a local model sees at once is decided by the running server, not by the model card. A
"128K" figure on a model card is not the context rede serves.

- Local models run with a conservative **4,096-token** window by default. That includes the Qwen3.5 entries.
- Only one exact file, the Gemma 4 E4B Q4_K_M mentioned above, has a measured larger window: 16,384 tokens
  on the Apple Silicon test Mac with 48 GB of RAM using b9360. This historical measurement has not
  been repeated with b11808. On smaller Macs rede estimates a smaller window.
- Context rede gathers from the app you are in is trimmed to that budget, so local rewriting sees less of
  a long document or mail thread than the online path does.

## Notes

- First use can be slower because the model has to load and prewarm.
- Local transcription avoids sending audio to OpenAI for the rede workflow, including local live text. It applies only with **lokal · sicher** selected; with **online** selected the same steps go to OpenAI instead.
- Local rewriting and semantic writing-memory embeddings use the bundled llama.cpp runtime on this Mac (local servers on `localhost`).
- The app supports local transcription (WhisperKit / Core ML, Apple Speech, Moonshine) and local rewriting (llama.cpp / GGUF).
- Model downloads (Whisper and GGUF from Hugging Face, Moonshine from `download.moonshine.ai`, Apple's speech assets through macOS) run only after an action you take. Update checks run on their schedule unless you turn them off. None of it carries dictation content, and all of it also works in secure local mode.
- Models are downloaded on demand so the repository and app package stay small and auditable.
