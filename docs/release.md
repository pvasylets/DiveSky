# DiveSky 0.2.1 developer preview

## Repository description

Local-first macOS voice control with native Accessibility actions, on-device speech recognition, window OCR and optional Apple Intelligence, Ollama, OpenAI and Anthropic planning.

## Topics

`macos` `swift` `swiftui` `accessibility` `voice-control` `speech-recognition` `computer-use` `ollama` `screen-capture-kit`

## Release notes

DiveSky 0.2.1 fixes a focus problem in 0.2.0. Selecting a field could report success while the previous editor still received text. DiveSky now requests focus explicitly and checks which field actually received it.

If a requested field is missing or loses focus, DiveSky guards the next insertion, cut or paste in that app for up to 30 seconds. Select the intended field again to continue.

## More ways to name a target

- “Open the GitHub app” looks for an installed application. “Open GitHub” opens the website.
- “Click the "Review draft" button” and “Click the button named Review draft” both identify a button by its label and role.
- “Go back to the previous screen” requests one navigation step.
- For ambiguous requests beginning with “enter”, DiveSky asks for clarification. Say “type” to insert words or “press Return” for the key.

## Try it without an account

Build from source on Apple silicon with macOS 26+ and Xcode 26+. This developer preview includes no notarized binary or bundled model.

```sh
git clone --branch v0.2.1 --depth 1 https://github.com/pvasylets/DiveSky.git
cd DiveSky
./script/build_and_run.sh
./script/practice.sh
```

Grant DiveSky Accessibility access. Run each command separately in the console.

1. `Open the Practice app`
2. `Click the "Search" text box`
3. `Type Sample`

Check that Search contains `Sample` and the draft stays empty.

## Verification

The optional [external evaluation](../Tests/External/README.md) compares the same 1,048 held-out English instructions across versions. Expected routing improved from 205 matches in 0.2.0 to 1,013. Nine requests produced an incorrect direct route and 26 produced no direct action. Application launches account for 684 cases. This check measures text routing on a narrow selection of human-written instructions. It does not measure live speech accuracy or task completion.

[Verification and limitations](verification.md) · [Language guide](language.md) · [Changes since v0.2.0](https://github.com/pvasylets/DiveSky/compare/v0.2.0...v0.2.1)
