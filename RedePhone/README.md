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

- Tap **tastatur** to type. Tap **mikrofon** for hands-free recording, hold and release for a short dictation, slide right to keep recording or slide left to cancel and type. Tap the waveform on the key field to return to the chooser. Hold it to dictate directly.
- Open the keyboard settings under the ellipsis. Choose the height and layout. The automatic layout uses two thumb clusters on wide displays. Drag the space bar to move the cursor, swipe left on backspace to delete words and swipe up on letters for alternatives. Holding an accented key shows more choices.
- Select text and tap **verbessern** or **umformulieren**. Without a selection the app offers the draft, while an external keyboard can use only the last part of the paragraph the host exposes before the cursor. Review the proposal, compare the original and choose **ersetzen**. The app checks the document and selection again before replacing.
- Use the mode menu for dictation, email, prompt, social or a custom instruction. The editor supports audio file import, personal terms, replacements, optional history and editable instructions. App Shortcuts expose dictation and keyboard readiness.

## Enable the system keyboard

In iOS Settings, go to General → Keyboard → Keyboards → Add New Keyboard and select rede. Use the globe to switch keyboards in an editable field. iOS can substitute a system keyboard in secure fields or apps that restrict extensions.

Typing works without Full Access. For speech in other apps, allow Full Access for rede and explicitly start **für andere apps** in the main app. Return to the destination and use the microphone on the keyboard. The orange microphone indicator stays visible during readiness. The app discards audio until you start a dictation. The default window is five minutes. Stop it in rede at any time.

A keyboard extension cannot open the microphone. The main app owns the audio session. The keyboard sends a session identifier, a request identifier, the mode and a command through the shared container. A single utterance ends after 55 seconds at most. When the readiness period ends, the microphone is released and the app finishes processing submitted audio. A pending result can return to the editor for manual insertion if the keyboard disappears. An unsaved draft is held in memory and can be lost when iOS terminates the app.

## Data handling and differences from macOS

- Speech and audio file transcription require on-device recognition. The app writes no microphone recordings. Simulator speech availability is limited. Validate real recognition, background audio, lock handling and handoff on a supported iPhone before distribution.
- Typed revisions use the on-device language model when available. The fallback covers spelling, spacing, punctuation and a small set of phrases. It cannot provide free-form rewriting. Keyboard dictation modes also stay local. The extension has no OpenAI client or key.
- In the editor only, online rewriting is optional and asks for confirmation before sending text and writing instructions to OpenAI. Name and style preferences may be included. The API key uses Keychain.
- Preferences and optional history are local and file-protected. History retains up to 300 entries for up to 30 days, pruned on launch, foreground activation and save. Manual saving is available even with automatic history off. The App Group contains keyboard settings, terms, a command and transient recognition status including live text. It does not contain the editor history or the API key.
- Mac-specific Whisper, Moonshine, llama.cpp, global hotkeys, cross-app Accessibility and Mail context are not part of the phone target. The phone shares dictionary processing, rewrite metadata, OpenAI transport and branding with the Mac.

## Live verification

Use a disposable draft. Check light and dark appearance, both phone orientations, Duo opening and closing without losing the selection, letter and symbol input, one-handed mode, both revision buttons, cancelled previews and cursor changes. In a separate app, verify that the keyboard makes no replacement after the source changes. Check dictation with and without Full Access. On hardware, check short and hands-free speech, dismissal while processing, microphone stop at the deadline, interruption and recovery. Confirm that the release archive embeds the keyboard extension and that both signed entitlements contain the same App Group.
