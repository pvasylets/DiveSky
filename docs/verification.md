# Verification

The 0.1.1 preview built from a clean source export on an Apple silicon Mac running macOS 26.6.2 with Xcode 27.3 and Swift 6.4.4. The staged app passed local signature verification. All 22 Swift tests passed with both Ollama test variables set to qwen3-vl:2b. Two model tests are optional in a default run.

## Recording

The [launch film](https://github.com/pvasylets/DiveSky/releases/download/v0.1.1/DiveSky.mp4) adds a rendered title, an end card and original sound design to the 0.1.0 recording. The floating speech panel is enlarged from the same frames for smaller screens. The game and commands retain their original timing.

The [Opera Air demo](https://github.com/pvasylets/DiveSky/releases/download/v0.1.0/DiveSky-Opera.mp4) shows one uninterrupted session on [play2048.co](https://play2048.co/), by Gabriele Cirulli. Right, down, left, up, right, down, left. The board changed after each move and the score rose from 48 to 76. “Stop” ended the session. A [synthetic voice](https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/ljspeech/high/MODEL_CARD) played through the speakers into the Mac microphone. The same clean audio was aligned to the recorded meter to avoid publishing room audio. The toolbar profile image is masked. There are no cuts between commands or speed changes.

This was a selected take. An earlier run misheard “Go up” as “Hold up”. “Move up” worked in the published run. Recognition depends on the voice, microphone, background noise and installed speech assets.

## Measurements

In a separate development run, the optional change detector observed the browser window following 20 spoken arrows. The elapsed time starts at the last above-threshold microphone buffer and ends at the first detected pixel change. Nearest-rank p50 was **718 ms** and p95 was **1,010 ms**. The score rose from 40 to 196. Raw samples in milliseconds, in order, were

```
828 907 909 838 680 837 1010 610 716 718
921 641 697 802 897 664 622 685 1186 595
```

The audio endpoint is approximate, and unrelated animation can register as a change. These measurements do not establish parity with Skydive or OpenDive. See the [matched-run protocol](architecture.md#end-to-end-comparison).

The release parser and resolver benchmark measured 1,000 iterations with 120 named controls. p50 was 0.153 ms, p95 was 0.187 ms and p99 was 0.291 ms. It excludes speech, model inference, Accessibility IPC, dispatch and rendering.

## Coverage

- Calculator opened and exposed 28 named controls. Denied Accessibility access produced a recovery message.
- Ollama chose the correct named button in a synthetic control list and recognized a red circle in a generated image. These tests took about 15 and 11 seconds respectively when run together. Model planning is much slower than direct commands.
- Remote requests and responses were tested with fixtures. Live OpenAI, Anthropic and Apple Intelligence inference remain unverified.
- Unit tests cover cancellation and takeover between actions. Cross-app email, calendar rescheduling and 3D terrain workflows have not been verified end to end.
