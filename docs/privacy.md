# Privacy Notes

rede macOS Preview does not include a hosted backend.

Online or local processing is one exclusive choice (**Modelle > verarbeitung**) and it applies to every mode. rede does not mix the two and does not fall back from one side to the other: a fallback stays on the side you chose.

When you use the online workflows (**online** selected), all transcription, live text and rewriting go through OpenAI, and your Mac sends data directly to OpenAI:

- audio recordings for transcription
- transcribed or typed text for rewriting
- custom terms and prompt context if you configured them

With **online** selected, nothing is transcribed or rewritten on a local engine in its place.

When **Sicherer Lokaler Modus** is enabled and compatible local models are installed, transcription runs on your Mac through a local engine (WhisperKit/CoreML, or Apple Speech or Moonshine if you chose one) and rewriting runs through the bundled llama.cpp runtime (a local server on `localhost`). In that mode the app avoids sending dictation audio or rewrite text to OpenAI, and it makes no OpenAI request for live text or purpose detection. Your saved settings for the side you are not using (for example the Apple Speech engine or local live text) stay stored and have no effect until you switch.

You are responsible for your OpenAI account, API usage, costs, and data handling.

## Optional Live Transcription and Purpose Routing

The two OpenAI-backed master switches are off by default. They send data directly to OpenAI only
when explicitly enabled and permitted by the selected workflow. Secure local mode blocks both
OpenAI features before a remote request or connection is opened. Local live transcription is a
different, on-device feature that belongs to the local path only and is described in its own row.

| Feature | Destination | Data and activation |
| --- | --- | --- |
| Live transcription (OpenAI) | `wss://api.openai.com/v1/realtime?intent=transcription` | Microphone audio streamed **while you speak**, plus configured languages and keywords. Requires the Live opt-in, a remote transcription backend, an API key, microphone authorization, and secure local mode off. |
| Automatic purpose routing (Decisions) | `https://api.openai.com/v1/decisions`, model `gpt-6-luna` | Bounded dictation and allowed app/text context. Requires the routing master switch, automatic routing enabled for the current mode, OpenAI rewriting, an API key, and secure local mode off. |
| Local live transcription | None. Recognition runs on this Mac with Apple Speech or Moonshine. | Microphone audio is recognized on device and not uploaded. Requires its own opt-in (off by default, independent of the OpenAI Live switch), secure local mode (the local transcription backend), a prepared and verified engine, and microphone authorization. With online selected the saved switch is inert and no local recognition runs. |

For OpenAI Live, cancel stops future transfer; audio already sent cannot be recalled. If OpenAI Live
cannot produce a usable final transcript, the existing file-transcription fallback may send the
recorded audio through the configured remote transcription path (OpenAI, never a local engine).

For local live transcription there is no remote path at all. If the session finishes completely, rede
reuses its text. If it is incomplete or fails, rede does not trust the partial result and transcribes
the recording afterwards with the local Whisper model you have installed; there is no cloud fallback,
and without an installed Whisper model there is no fallback. A cancelled run is discarded. Both engines
produce German text that can still get names and e-mail addresses wrong.

Decisions inputs are limited to 2,000 characters of dictation, 800 characters of selected text,
800 characters of focused-field text, and 80 characters of app name, with a 4,000-character total
limit. Routing does not read screenshots, window titles, file contents, or whole-window text, and the
larger rewrite context and Apple Mail threads are never part of it.
Focused secure/password fields skip routing entirely. Focused-field text has its own opt-out;
enabling routing does not enable other context, memory, or semantic-email switches.

An uncertain result, refusal, timeout, or error leaves routing neutral and the existing rewrite
behavior applies. We do not claim that OpenAI will not store Decisions inputs.

## Context From Other Apps

When a mode is allowed to use context, rede builds it from the app you are in:

- the focused field and your selection;
- where the app exposes it through Accessibility, the nearest clearly scoped document or article around
  your cursor. Capture is bounded (128K characters); rede then keeps the most relevant pack, at most
  96K characters for an online rewrite and only what the local model's actual token budget allows for a
  local one.

rede never takes a screenshot of the desktop, does not read a whole web view, sidebars, feeds, navigation
or password/secure fields, and does not change anything in the other app (including its accessibility
settings). An app or field it cannot classify is not read; if an app exposes nothing usable, rede falls
back to the field and selection. This is general support for all apps, not specific to Apple Mail, and not
a guarantee of full context in every app. The handling for Word, Pages and Electron apps is covered by
contract tests only and is not yet proven in those real apps.

On the online path this context is part of the rewrite request to OpenAI. In secure local mode it is
only used by the local model.

## Memory Across Apps

Memory is opt-in and stays on your Mac. Vocabulary (your names and terms) is available to every rewrite
mode that has Memory on. Relevant earlier writing examples that rede itself generated are drawn from
across your ordinary destinations (e-mail, chat, document), not only the same kind; prompt and code
targets only receive prompt-mode examples and never raw mail facts. The store of generated examples is
unchanged: at most 30 days and 300 records. Raw text from general documents, chats or web pages is not
stored permanently.

Stored locally does not mean never sent: when a mode rewrites online and uses Memory, the matching terms
and snippets are part of the OpenAI request. In secure local mode they stay on your Mac.

## Apple Mail Connector (Optional)

An additional, opt-in connector for Apple Mail. It is off by default and does not replace the generic
context above.

- **Permission.** Switching the connector on (Mail has to be running) is the only moment macOS asks for
  Automation permission for Mail; rede never prompts in the middle of a dictation. If you decline, rede
  falls back to field context and shows the reason. rede does not bypass macOS permission checks.
- **When and what.** Only when you start a dictation, rede reads the front Mail viewer: its selected
  messages and the visible messages linked to them by Message-ID, References and In-Reply-To. Metadata
  and headers come first; message bodies are read only for linked messages. There is no passive watching
  and no mailbox crawl.
- **Never read:** attachments, message source, other mailboxes, the Mail database, or the body of an
  outgoing draft. rede does not send, mark, move or script Mail's interface.
- **Reply drafts.** rede matches the draft's subject and participants (and the quoted text, when there is
  one) to a parent message. This is a heuristic. It never injects an unrelated selection, and a
  compose-bound thread is live context only and is never persisted.
- **Bounds.** Up to 200 messages, 200K characters per message, 2M characters in total and 3 seconds. The
  rewrite receives a smaller, relevance-ranked pack. Messages that Mail Thread Memory already holds can
  fill gaps in the references.
- **No completeness claim.** A closed set of references does not mean the thread is complete or the
  latest. Replies you have not opened cannot be detected.
- **Classifier unchanged.** Automatic purpose routing keeps its small payload (above); no thread goes to
  it. The large context goes only to the rewrite itself.
- **Where it goes.** On the online path the thread context that a mode uses is part of its OpenAI
  request. In secure local mode it only reaches the local model. Plain per-mode memory/context switches
  still apply.

## Mail Thread Memory (Permanent, Opt-In)

A second switch, off by default and independent of the connector. Only when it is on does rede keep the
raw text of the Mail threads you opened (from a viewer you were looking at when you started a
dictation).

- **Where.** Private local files under `~/Library/Application Support/rede/mail-memory/v1/`: folders
  `0700`, files `0600`, plus a small metadata index. The store itself uploads nothing (see below for
  what a rewrite request can include).
- **How long.** There is no expiry. Threads stay until you move them to the Trash. At a soft cap of
  2 GB or 20,000 threads new storing pauses and everything already stored stays.
- **Not stored.** Drafts, compose-bound threads, attachments, and messages outside the opened thread.
- **Managing.** In the Memory settings you can move single threads to the Trash and restore them, or
  clear everything after an explicit confirmation. Management also works while storing is switched
  off, and using it does not turn capture or old-archive learning on. Turning the switch off stops
  capture and lookup and leaves the files untouched.
- **Separate from generated memory.** The semantic store of rede's own generated writing keeps its
  30-day / 300-record rules; this store is a different folder with different rules.
- **Using it.** Stored Mail text is background only: dated, marked as untrusted, ranked below the
  current mail, and never a source of commitments. Looking it up while you dictate starts no model and
  downloads nothing. A plain text match is always available; rede ranks with embeddings only when a
  local embedding model is already running. We make no claim about how good the matches are.
- **Stored locally does not mean never sent.** If the current mode is online and its context and Memory
  settings allow it, retrieved Mail context goes to OpenAI with the rewrite. In secure local mode it
  stays on your Mac.

## Update Checks

The app can check for new versions once per day and on manual request (Einstellungen → System →
Updates). The check downloads the public release feed (`appcast.xml`) of this project over HTTPS.
Automatic downloads are enabled by default for every installation without a stored Sparkle
preference, including existing installations. Existing explicit choices are preserved. When enabled,
Sparkle also downloads and verifies the signed update archive
from the project's GitHub releases in the background and prepares it for installation when the app
quits. This does not force the app to quit during dictation. A manual update can also offer an
install-and-relaunch action through Sparkle's standard dialog.

- Transmitted: a standard HTTPS request; the user agent contains the app name and version.
- Not transmitted: no system profile, no hardware data, no identifiers, no usage data. The app
  disables Sparkle's `sendsSystemProfile` before starting the updater, including previously stored
  consent, and its delegate permits no system-profile keys even if an external preference changes.
  `SUEnableSystemProfiling` stays absent to hide Sparkle's optional profiling prompt; that key alone
  does not control whether profile data is sent.
- The daily check can be turned off in Einstellungen → System → Updates; the manual check stays
  available. Disabling it stops all scheduled update traffic.
- Update archives are verified against the app's pinned EdDSA public key before extraction
  (`SUVerifyUpdateBeforeExtraction`), independent of Apple notarization.

## Local Data

The app stores:

- your OpenAI API key in the user's macOS Keychain
- workflow settings in local app support storage
- optional WhisperKit/CoreML model folders and, if you load it, the Moonshine speech files in local app support storage
- optional text archive, context logs, improvement logs, and semantic email-memory records when you enable those features
- semantic email-memory embeddings generated locally through a bundled llama.cpp embedding model; the store keeps finished email text plus vectors for up to 30 days and 300 records
- only if you switch on Mail thread Memory: the raw text of the Apple Mail threads you opened, as private local files with no expiry (see above)
- temporary audio files while a transcription is being processed; the app attempts to delete each recording when the workflow ends or is cancelled

Workflow output may also be placed on your clipboard so it can be pasted into another app. Auto-paste marks the clipboard entry as concealed for compatible clipboard managers, and the final generated text stays on the clipboard after every insertion attempt, including successful auto-paste, until you copy something else. This allows later manual reuse with Cmd+V. Clipboard managers, macOS, or other apps may still observe clipboard contents while they are present.

The app uses the system TLS trust store for OpenAI and Hugging Face requests. It does not currently pin certificates. A user-installed or managed root certificate can therefore affect HTTPS trust decisions on that Mac.

Settings such as custom prompts, custom terms, and context are stored in local app support storage as plain JSON. Do not put secrets into those fields.

## Offline Scope

With secure local mode selected, transcription runs locally through WhisperKit/CoreML, Apple Speech or Moonshine, and rewriting runs through the bundled llama.cpp runtime with the local GGUF model you selected. With online selected, none of that runs: transcription, live text and rewriting go to OpenAI, in every mode including custom ones. Semantic email memory uses a local llama.cpp embedding server. The llama.cpp servers run on `localhost` only.

With online selected, text and prompt context for a mode are sent to OpenAI. If Memory, semantic email memory or Mail thread Memory is enabled for a mode while online is selected, the retrieved background snippets, terms and Mail context that the mode uses are included in that prompt context.

Browsing the live model catalog and downloading GGUF or Whisper models contact Hugging Face directly. Moonshine files come from `download.moonshine.ai` and are verified against pinned SHA-256 hashes; Apple's German speech assets are installed by macOS from Apple. These requests carry no dictation content, and model downloads only start after an action you take. Update checks (see above) contact GitHub in every mode, including secure local mode, unless you turn the daily check off.

Archive, semantic email memory, context logging, and improvement detection are opt-in; so are the Apple Mail connector and Mail thread Memory. Runs targeting secure/password fields are skipped for archive, context, improvement, and semantic-memory storage.

## Permissions

- **Microphone** to record.
- **Accessibility** for global hotkeys, pasting into other apps, and reading the field, selection and nearby document for context.
- **Automation (Apple Events) for Mail**, only if you switch on the Apple Mail connector. The app is not sandboxed; its entitlements are Apple Events (Automation), audio input and network client.

## Sensitive Content

Do not use this preview with confidential, regulated, or highly sensitive content unless you have reviewed the code, your OpenAI settings, and your legal/privacy requirements.
