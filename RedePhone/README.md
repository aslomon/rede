# rede on iPhone

The project builds the SwiftUI editor and an embedded German keyboard. The minimum system is iOS 26. Xcode 27.3 builds the version that reads the iPhone Duo display division. Builds with older compilers use the available width. The keyboard uses UIKit for text input and simultaneous touches, with the same SwiftUI controls in both targets.

## Run locally

From the repository root with XcodeGen installed, run the following commands.

```sh
cd RedePhone
xcodegen generate
xcodebuild -project RedePhone.xcodeproj -scheme RedePhone -configuration Debug -destination 'generic/platform=iOS Simulator' build
```

Open the generated project and run the RedePhone scheme on a simulator. For signing, configure the same development team for both targets. The default identifiers are `app.rede.iphone` and `app.rede.iphone.keyboard`. Both profiles must include `group.app.rede.iphone`. Enabling the App Groups capability alone does not grant access to this specific group. A signed distribution archive and the corresponding App Store Connect app record are needed for TestFlight.

## Write and dictate

- Tap **tastatur** or drag the whole tile right to type. Pull the toolbar above the keys left to return. Reverse either drag before release to stay where you are. Hold **mikrofon** to speak. Release to finish, slide left and release to keep recording hands-free or slide right and release to discard. A tap only shows a hint. Scroll back in the transcript to pause automatic following. Tap the down arrow to catch up. Tap the waveform on the key field to return to the chooser. Hold it to dictate directly.
- Open the keyboard settings under the ellipsis. Choose the height and layout, then try the number row, wider keys, larger letters and previews. The automatic layout uses two thumb clusters on wide displays. Tap **123** for numbers and **#+=** for symbols. For one character, drag from the toggle to the character and release. Drag the space bar to move the cursor, swipe left on backspace to delete words and swipe up on letters for alternatives. Holding an accented key shows more choices.
- Select text and open **tastatur**. Tap the text checkmark to proofread or the pencil to rephrase. Without a selection the app offers the draft, while an external keyboard can use only the last part of the paragraph the host exposes before the cursor. Review the proposal, compare the original and choose **ersetzen**. The app checks the document and selection again before replacing.
- Tap **modus** on the chooser or the mode name during hands-free dictation. **automatisch** classifies the completed transcript, including late corrections. Email and post requests can include directions about tone, brevity and content. Requests addressed to a recipient remain part of the message. An explicit AI prompt stays a prompt. Search, address and numeric fields default to literal dictation. Manual choices override this. **zwei varianten** requests up to two distinct rewrites in addition to the original. Ordinary dictation inserts directly only at an unchanged cursor without a selection. The editor supports audio file import, personal terms, replacements, optional history and editable instructions. App Shortcuts expose dictation and keyboard readiness.

## Personal style

Enable **meinen schreibstil nutzen** under **schreibstil & verlauf**. The switch starts off. Three distinct saved texts with at least five words each are needed to infer sentence length, sentence structure and paragraph rhythm. New generated suggestions are excluded. The optional tone selection works even before enough examples are saved. Current instructions take priority.

Only fixed style hints and the tone choice are shared with the keyboard in the protected App Group. With OpenAI enabled they may accompany writing requests. No sample texts are included by this feature. Changed dictations are offered alongside the original. Literal fields bypass style correction. Disabling personal style clears the shared hints. Removing entries recalculates them.

## Enable the system keyboard

In iOS Settings, go to General → Keyboard → Keyboards → Add New Keyboard and select rede. Use the globe to switch keyboards in an editable field. iOS can substitute a system keyboard in secure fields or apps that restrict extensions.

Typing works without Full Access. The extension keeps size and layout choices in its own sandbox. With Full Access, edits also sync back to rede. A newer layout choice in the app takes precedence. For speech, enable Full Access and grant microphone permission and, for local speech, speech recognition permission via **mikrofon freigeben** in rede. Hold the microphone in the keyboard. The experimental direct path preloads a local WebKit page without starting capture. Only pressing the microphone starts audio. It can fail on some devices or OS versions. The web content never loads remote resources. The direct path uses the same provider as the editor. Local recognition can use personal terms. Open rede once after updating to sync saved instructions. Local dictation rewrites require Apple Intelligence. When it is unavailable the keyboard keeps the original and explains why. Only a temporary interrupted draft is kept in extension memory. For dictionary replacements, free-form app preferences or adding dictations to history, use the app-backed path.

If the direct path is unavailable, choose **… → tastatur-mikrofon** in rede or use the **Tastatur-Mikrofon** shortcut. Return to your app and dictate there. The orange microphone indicator stays visible during readiness. The app discards audio until you start a dictation. The default window for starting a dictation is 15 minutes. Stop it in rede at any time.

In this fallback the main app owns the audio session. The keyboard sends a session identifier, a request identifier, the mode, coarse field type, provider grant ID, variant preferences, selected version and a command through the shared container. Each live dictation can run for up to 15 minutes. The app combines consecutive short recognition tasks into one transcript. The deadline for starting new dictations never cuts off an active one. Once that window has expired, capture stops when the active dictation finishes. A pending result can return to the editor for manual insertion if the keyboard disappears. The editor keeps the screen awake during in-app dictation. Switching away from a dedicated recording or locking stops capture and returns any recognized partial text to the editor for review. An unsaved draft is held in memory and can be lost when iOS terminates the app.

## Data handling and differences from macOS

- Local is the default, including upgrades with an existing key. Live dictation uses SpeechAnalyzer when the matching assets are installed and on-device Speech recognition otherwise. The local mode classifier uses Apple Intelligence with a conservative rule fallback. File import uses on-device recognition. The app writes no microphone recordings.
- Open **einstellungen → modell & OpenAI-schlüssel**, save the key and explicitly enable OpenAI for both targets. The key stays in Keychain. An unlocked, device-only App Group Keychain item and a matching revocable grant are required. The keyboard requires Full Access. Choose **lokal** in the keyboard mode menu or the app to revoke the shared grant. Changing or deleting the key also revokes it.
- While enabled, started dictation sends audio to OpenAI via GPT Live Transcribe, including speech before a discard. Automatic classification sends the completed transcript and a coarse field hint to Decisions with GPT-6 Luna. The selected OpenAI writing model receives the transcript and mode instructions for rewrites. The editor may include the author's name and style settings. Requests can incur API fees. No screen captures, application identifiers, surrounding field text or history are sent for classification.
- Audio file uploads with GPT Transcribe and revisions of existing text need separate confirmation. The revision panel previews the exact text. In local mode typed revisions use Apple Intelligence with a limited spelling and punctuation fallback.
- Preferences and optional history are local and file-protected. History retains up to 300 entries for up to 30 days, pruned on launch, foreground activation and save. Manual saving is available even with automatic history off. The protected App Group files contain the grant reference, model selection, keyboard settings, terms, per-mode instructions, a command and transient recognition status including live text. These files contain neither editor history nor the API key.
- Mac-specific Whisper, Moonshine, llama.cpp, global hotkeys, cross-app Accessibility and Mail context are not part of the phone target. The phone shares dictionary processing, rewrite metadata, OpenAI transport and branding with the Mac.

## Live verification

Use a disposable draft. Check light and dark appearance, both phone orientations, Duo opening and closing without losing the selection, letter and symbol input, one-handed mode, both revision buttons, cancelled previews and cursor changes. In a separate app, verify that the keyboard makes no replacement after the source changes. Check dictation with and without Full Access. On hardware, check short and hands-free speech, dismissal while processing, microphone stop at the deadline, interruption and recovery. Confirm that the release archive embeds the keyboard extension and that both signed entitlements contain the same App Group.
