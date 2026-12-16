# Verification

## Current development branch

The following checks used typed commands on one Apple silicon Mac. The voice demo and speech measurements below belong to the earlier preview.

| Target | Observed outcome | Limitation |
| --- | --- | --- |
| Calendar | Week headings moved forward by seven days and returned after Today. Month view was restored. | Navigation only. No events were edited. |
| GitHub | A specific release opened at the expected tag. Scrolling and returning to the top worked. | GitHub’s latest link can resolve to the release list for prereleases. |
| LinkedIn | The inner feed moved by 616 pixels and returned to zero. | Page Down alone failed in this layout. A wheel event over the verified browser window worked. |
| Instagram and X | Both pages moved and returned to zero. A follow-up after changing tabs was rejected. | Tested in Opera Air. Layouts and focus can change. |
| Spotify | Launch, inspection, window reading and shortcut delivery worked. | Search focus remained unverified. A small vision model gave the same answer before and after Escape. After an unverified search, “а теперь обратно” asked for clarification and sent no Escape. |
| Disposable text editor | A literal phrase containing “then stop” stayed intact. The approved draft matched the preview. An ambiguous button and a cancelled partial match produced no click. | Synthetic document and controls. No messages sent. |

In a warmed run on revision `171949d`, 20 of 20 scroll or return commands moved the expected page region. Checks used the observed scroll offset in the browser, including the nested container on LinkedIn. This run followed fixes and excluded setup failures, page loading, language model inference, parsing and speech. The clock then started at the beginning of command execution. Newer builds start timing before routing.

| Timing with frame diagnostics enabled | p50 | p95 |
| --- | ---: | ---: |
| Execution start to input dispatch | 40 ms | 51 ms |
| Execution start to first observed pixel change | 96 ms | 156 ms |

The first separate set of 16 hand-written Russian and English requests produced 15 expected direct routes. One reading request fell through to the planner. After correcting that phrasing all 16 passed. These small examples measure routing on chosen phrases. They do not measure speech recognition or predict performance on arbitrary tasks.

At revision `1985a41`, all 36 tests passed with optional Ollama checks enabled. In a serial run, qwen3-vl:2b selected a named control in 4.2 seconds, recognized a synthetic image in 1.0 seconds and produced a short draft in 5.0 seconds. Model timings include variable loading and caching. The clean release benchmark recorded a routing median of 0.76 ms and p95 of 6.04 ms over 1,000 warm iterations.

A later disposable-window check used a button and search field with the same label. The unqualified request stopped. An explicit button request clicked once. The Find shortcut followed by text placed the text in the search field only. Changing the window title during a click prevented the next insertion, and a fresh command succeeded.

In Opera Air, a page search on a public GitHub release put the requested term in the Find bar. In the disposable editor, requesting a second search while the same field stayed focused left the original term intact. The command stopped because there was no focus change.

The [Practice exercise](../CONTRIBUTING.md#practice-without-an-account) was run manually. Stopping an ordinal choice left the review count at zero. Some early confirmations failed during app activation. After a rebuild with more specific activation errors, four confirmations selected the requested item. Resetting the window title during a pending review blocked the click. The intermittent activation failure remains unresolved.

After compiling the phrase rules once in `271f475`, the same 1,000-command benchmark measured a routing median of 0.026 ms and p95 of 0.038 ms. This includes neither model inference nor app response.

### Local planner repeatability

An earlier run exhausted the output budget on a short draft after 24 seconds. For text-only requests to `qwen3-vl:2b`, DiveSky now starts the assistant response with a JSON format cue. An experiment applying the same cue to an image sometimes produced an echo of the question. Image requests use the original prompt.

At revision `b3271c0`, six consecutive serial runs passed all 45 tests on the same Mac with Ollama 0.40.22 and a warm model. Each run included four optional integration tests and six local model calls. The following ranges cover synthetic test duration, including request construction and validation. They exclude speech, user review and input dispatch.

| Local test | Elapsed range |
| --- | ---: |
| Pick one enabled button | 0.240–0.317 s |
| Read a red circle in a synthetic image | 0.804–0.940 s |
| Draft a short invitation | 0.321–0.350 s |
| Pick controls in three different lists, including Cyrillic | 0.674–0.691 s total |

These repeated inputs test consistency. A draft can still introduce details missing from the brief. Always review it before insertion.

The later draft review flagged `10:00` when the request spelled out “ten in the morning”. A Russian request containing `14:30` produced no numeric warning and the inserted draft matched the approved preview. One attempt reported a closed target while Practice was running. Refreshing the list and refocusing the draft restored operation.

## Earlier preview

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
