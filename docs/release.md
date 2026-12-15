# DiveSky 0.1.1 developer preview

## Repository description

Local-first macOS voice control with native Accessibility actions, on-device speech recognition, window OCR and optional Apple Intelligence, Ollama, OpenAI and Anthropic planning.

## Topics

`macos` `swift` `swiftui` `accessibility` `voice-control` `speech-recognition` `computer-use` `ollama` `screen-capture-kit`

## Release notes

[Watch the launch film](https://github.com/pvasylets/DiveSky/releases/download/v0.1.1/DiveSky.mp4). This release uses the name DiveSky throughout the app, the build scripts and the documentation. It retains the original bundle identifier.

The developer preview runs on Apple silicon with macOS 26. Start a session from the console or the menu shortcut, open a website by voice, and steer the active window with short spoken instructions. A floating transcript and live microphone meter follow the session. Use the stop shortcut to cancel pending work.

- Combine up to 12 explicit steps. Dictated text stays literal.
- Inspect named controls or read a selected window with Vision.
- Review outgoing remote context and proposed clicks, typing, gestures and key presses.
- Measure time from detected speech end to dispatch and opt in to observing window changes.

Build from source with the [quick start](../README.md). Local builds use ad hoc signing by default. A rebuild may require granting access again in System Settings. This preview has no notarized binary or bundled language model. Review the [test results and limitations](verification.md) before relying on it.
