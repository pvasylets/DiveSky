# Architecture and quality target

The reference is [Zico's OpenDive recording](https://x.com/zicojiao/status/2132865692789879280). The 43-second recording shows a persistent macOS session opening the existing 2048 web game, moving tiles, staying visible over the browser, and returning to the desktop. Around 0:16 the board shows score 0, and around 0:23 it shows score 24. Those frames establish that the board changed. Measuring individual utterance and input timestamps requires a matched run. [OpenDive source](https://github.com/zicojiao/opendive).

## Design

| Path | Decision |
| --- | --- |
| Spoken controls | Capture only in a user-started session. Use local audio activity, a stable partial transcript and a short pause to close a turn. Begin listening again while the command runs. A new complete utterance can replace the queued command. |
| Direct commands | Parse explicit app, URL, navigation, text and control commands before invoking a model. Bounded directional sequences use the same keyboard dispatcher. |
| Accessibility | Read named controls from the selected app. Use a serial actor so the screen observation and the native element references stay together. Revalidate the app, window and element before execution. Abort directional sequences on physical input. |
| Vision | Prefer the Accessibility action. When explicitly enabled, capture one selected window. Local OCR can match visible text. The optional vision planners can propose points and gestures, with a window preview and fresh frame checks before clicking. |
| Planning | Use Apple Intelligence or loopback Ollama locally. Optional OpenAI and Anthropic requests require per-step disclosure and review. Send structured observations and accept a bounded schema. A model may choose a listed control or request a reviewed visual click. User review happens before model-proposed clicks, key presses and typing. |
| Feedback | Keep a non-activating status panel separate from the main console. Show action dispatch, duration, and the transcript. The stop shortcut cancels queued steps and ends audio capture. |

[Apple Accessibility API](https://developer.apple.com/documentation/applicationservices/axuielement_h), [ScreenCaptureKit filters](https://developer.apple.com/documentation/screencapturekit/sccontentfilter), [Apple on-device model availability](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models), [Ollama structured outputs](https://docs.ollama.com/capabilities/structured-outputs).

OpenDive uses a persistent Gemini Live connection for voice, window images and captions. This approach supports broader interpretation and incurs network and inference time. Clearstep uses a local path for common commands and keeps screenshots out of that path. The current model path makes a request for each proposed action and is intended for bounded tasks.

## End-to-end comparison

Use the same Mac, browser, page and audio environment for both agents. Keep a clean test window so unrelated browser tabs and other apps remain outside the test.

1. Begin a voice session and ask it to open the existing 2048 page in the target browser.
2. Say four separate directions, then one phrase with at least three ordered directions. Verify tile movement after each actionable input.
3. Interrupt a directional sequence and check that another move is never dispatched after cancellation is acknowledged.
4. Run both agents through at least 20 utterances. Record success rate, median and p95 from the end of speech to the first visible change, and interruption-to-last-input delay. Record app and page loading separately.
5. Repeat with a second task in TextEdit and one in a browser dialog. Include ambiguous controls, a background target, and permission loss.

The in-app voice timing uses the last above-threshold audio sample and input dispatch as proxies. Use a synchronized recording to measure audible utterance endpoints and visible frame changes in both applications. Treat results from different machines or different tasks as separate measurements.

## Performance budget

The first action on a direct command should typically arrive in under 800 ms after the end of a warmed-up utterance. This is a target. Audio endpoint detection, accessibility round-trips, page response and model inference are tracked separately. The parser benchmark runs without those dependencies.

A benchmark should verify the changed UI, not just the input event. Compare full workflows only after both agents successfully complete the same operation on the same initial state.

## Scope

[OpenAI’s Skydive](https://openai.com/index/meet-skydive/) is the product inspiration. OpenDive is a separate community reference for the 2048 test. DiveSky is an independent implementation. It operates one selected application at a time and reviews each proposed interaction. It does not reproduce Skydive’s continuous multimodal session or guarantee equivalent task coverage.
