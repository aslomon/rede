# Setup

This guide covers building from source and choosing how rede processes dictation.

## 1. Requirements

- macOS 14 or newer
- Full Xcode, with Command Line Tools installed
- XcodeGen
- Homebrew, if you want to install XcodeGen with `brew install xcodegen`
- Optional for online workflows: an OpenAI API key
- Optional for secure local transcription: a local speech engine — a WhisperKit/CoreML model, Moonshine (about 122 MB), or Apple Speech (macOS 26 on Apple Silicon)

Install XcodeGen manually if needed:

```bash
brew install xcodegen
```

## 2. Clone And Build

```bash
git clone https://github.com/aslomon/rede.git
cd rede
./build.sh --debug
```

To launch after building:

```bash
./build.sh --run
```

The [rede 1.3.1 release](https://github.com/aslomon/rede/releases/tag/v1.3.1) is build 9. It recovers global dictation shortcuts after a missed key release and retries a disabled keyboard event tap when access is granted. Its macOS ZIP uses the project's local signing identity. Apple has not notarized it. The build pins the WhisperKit, Moonshine Voice, Swift Transformers and Sparkle packages in `RedeMac/project.yml`.

In macOS Shortcuts, the **Audiodatei transkribieren** action takes an audio file and returns text. The original file stays intact. The action follows the processing setting you choose below.

## 3. Configure OpenAI For Online Workflows

Open the app settings and paste your own OpenAI API key if you want online transcription or rewriting workflows. **Online or local is one exclusive choice** (**Modelle > verarbeitung**): with **online** selected, all transcription, live text and rewriting go to OpenAI and nothing runs on a local engine in its place; with **lokal · sicher** (section 4) all of it stays on your Mac and nothing goes to OpenAI. The key field and **online-extras** are shown only with **online** selected. The additional dictation shortcut (`fn + Shift + Ctrl`, formerly **Diktat lokal**) is not a local-only shortcut: like every other dictation it follows this choice, so it goes to OpenAI with **online** selected and stays on your Mac under **lokal · sicher**.

The app currently uses:

- `gpt-transcribe` for file transcription. If that model is not available to your account, rede retries with `whisper-1`.
- `gpt-6-luna` as the recommended default for rewriting. New modes start on it, and you can pick another OpenAI model per mode. If a chosen model is unavailable to your account, rede falls back to `gpt-4o-mini` and tells you.
- `gpt-6-luna` also supports an optional per-mode thinking effort (**denkaufwand**). It is off by default; higher levels take longer.

Two further OpenAI-backed features are **off by default** and live under **Modelle > online-extras**. Both belong to the online path: they are unavailable in secure local mode and open no OpenAI connection there (local live text, see section 4, is the separate on-device counterpart for the local path):

- **Live text** streams microphone audio to OpenAI (`gpt-live-transcribe`) while you speak and shows the text in the floating pill. The final result is still inserted when you stop. If live text cannot produce a usable transcript, rede transcribes the recording afterwards through OpenAI as usual, never on a local engine.
- **Automatik** (automatic purpose detection) asks OpenAI (`gpt-6-luna`) once per run whether the dictation is an e-mail, an instruction for an AI assistant, or something else, and adapts the rewrite of modes that have a rewrite step. It must also be switched on per mode. See [privacy.md](privacy.md) for exactly what is sent.

You are responsible for API access, billing, and data handling in your own OpenAI account.

Never commit your API key into this repository, issues, logs, or screenshots.

You can skip this step if you only want to test local transcription with a local speech engine.

## 4. Optional Local Transcription

To use secure local transcription, set **Modelle > verarbeitung** to **lokal · sicher**, then open **lokale spracherkennung** and choose an engine. The card is shown only under **lokal · sicher**; with **online** selected rede does not transcribe locally, and your saved engine choice is kept for when you switch back:

- **Whisper** (the default): choose a compatible WhisperKit CoreML model in the app and click **laden**. rede stores models in `~/Library/Application Support/rede/models/whisperkit/`. Recommended first model: `openai_whisper-small_216MB`.
- **Moonshine · Deutsch**: click **laden** (about 122 MB from `download.moonshine.ai`, checked against pinned SHA-256 hashes), then **nutzen**.
- **Apple Speech** (macOS 26 on Apple Silicon): click **vorbereiten** so macOS installs the German speech assets, then **nutzen**.

Choosing an engine only saves a preference; only **laden** and **vorbereiten** fetch anything, and **prüfen** re-checks installed files offline. rede does not switch engines or download models at launch.

The switch **live-text lokal beim sprechen** (off by default) shows your words in the pill while you speak, recognized on your Mac. It is available only under **lokal · sicher**, inert with **online** selected (the saved position is kept), and separate from OpenAI live text, which belongs to the online path. If live does not finish cleanly, rede transcribes the recording afterwards with your installed local Whisper model; there is no cloud fallback.

See [local-models.md](local-models.md) for the exact command, model links, and expected folder layout.

## 5. macOS Permissions

The app needs Microphone permission to record audio.

For automatic paste into the previous app, grant Accessibility permission in macOS System Settings. Without it, you can still copy and paste manually. Accessibility is also how rede reads the field, selection and nearby document for context.

Only if you switch on the optional Apple Mail connector (with Mail running), macOS asks for Automation permission for Mail. rede never asks in the middle of a dictation and does not work around a "no".

rede does not need Full Disk Access. Auto-paste uses the Accessibility permission because the app simulates Cmd+V after putting the result on the clipboard.

## 6. Optional: Context, Memory And Apple Mail

All of this is opt-in and stays on your Mac unless a mode rewrites online (see [privacy.md](privacy.md)).

- **Context from other apps:** modes that use context read the focused field, your selection and, where the app exposes it, the nearby document or article. Apps that expose nothing fall back to field and selection.
- **Memory:** vocabulary and earlier generated writing examples help in every app. The generated-writing store keeps at most 30 days and 300 records.
- **Apple Mail connector** (off by default): when you start a dictation, rede reads the front Mail viewer, read-only, with the limits described in [privacy.md](privacy.md).
- **Mail thread Memory** (off by default, separate switch): keeps the raw text of Mail threads you opened as private local files until you move them to the Trash. You can trash, restore or clear them in the Memory settings.

## Troubleshooting

- If `xcodebuild` reports that the active developer directory is only Command Line Tools, run `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.
- If the build cannot find XcodeGen, install it explicitly with `brew install xcodegen`.
- If online transcription fails immediately, check whether the API key is present and valid.
- If secure local mode is disabled, check the **lokale spracherkennung** card: the chosen engine has to be ready — a WhisperKit model installed in the expected folder for Whisper, or Moonshine loaded or Apple Speech prepared. A Whisper model is not required when you chose Apple Speech or Moonshine and it is ready.
- If you cannot find the **lokale spracherkennung** card or the local live switch, **verarbeitung** is set to **online**: local items are shown only under **lokal · sicher**, and the key field and **online-extras** only under **online**.
- If Apple Speech shows as unavailable, it needs macOS 26 on Apple Silicon and the German speech assets (**vorbereiten**). If an engine shows **nicht geprüft** after an update, use **prüfen**; it works offline.
- If the Apple Mail connector reports that access was denied, enable rede for Mail under **System Settings → Privacy & Security → Automation**, with Mail running. After a denial rede backs off and falls back to field context.
- If transcription works but paste does not, this is not an OpenAI billing issue. Check **Privacy & Security -> Accessibility**, restart rede after changing the permission, and make sure the cursor is focused in a text field before starting the workflow.
- If macOS shows multiple rede entries under Accessibility, remove or disable stale entries, run the app from the final location (`/Applications` if you used `./build.sh --install`), then grant the permission again.
- Every completed dictation stays on the clipboard, including after successful auto-paste, until you copy something else. Press Cmd+V to reuse it later. If insertion is blocked or no target is found, a floating card shows the result and manual paste guidance.
- Opening the menu while recording or processing keeps modes and settings accessible. A compact status line indicates the active run; use the floating pill to stop or cancel it.
- If macOS refuses to open a downloaded release because it is not notarized, open **Privacy & Security** in System Settings and choose **Open Anyway**. Releases are signed with a stable local identity, not with an Apple Developer ID.
- If audio is missing, check Microphone permission and macOS input settings.
- If you see OpenAI errors, verify model access and account billing.
