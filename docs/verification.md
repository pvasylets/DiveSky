# Verification

## English workflows in development

These are development observations from successive candidate builds on an
Apple silicon Mac, macOS 26, Swift 6.4.4. They are not a release sign-off.
Use [the acceptance criteria](acceptance.md) and [the replay guide](../Tests/Speech/README.md)
to repeat the checks. No recordings or account data are included.

| Check | Result | Limits |
| --- | --- | --- |
| Swift tests | 83 passed in the last standard run | Optional integrations and timed trials require environment flags |
| Release text routing | 102,981 expected outcomes, p95 0.249 ms | 102,787 are generated, 194 handwritten. This excludes speech and execution |
| AndroidControl | 1,013 of 1,048 exact, 9 wrong direct, 26 abstentions | Narrow selection, previously seen |
| Broader AndroidControl diagnostic | 11,670 of 12,139 expected, 17 wrong direct, 452 abstentions | 11,166 cases check tap family only. These cannot establish target accuracy |
| Conversational follow-ups | 31 of 70 on first review, 69 of 70 after fixes | The second result reuses the prompts. Obtain a fresh blind evaluation |
| SpeechAnalyzer | 4.19% quiet WER and 9.43% at 15 dB on 108 synthetic clips per condition | In an earlier routing run 89 of 96 quiet commands and 71 of 96 noisy commands matched |
| Read speech | 3.74% quiet WER and 5.74% at 15 dB over 73 clips per condition. A 313 s concatenation had 4.09% WER | Reading differs from spontaneous requests |
| Streaming latency | 108 quiet clips, p95 first transcript 1,087 ms, end decision 462 ms, final 529 ms, no early cuts | Measured before the adaptive noise change. Repeat both conditions |
| Local planning | 20 warm Ollama qwen3-vl:2b text requests, p95 183 ms. Initial request 10.85 s | Synthetic button selection only |
| Thinking indicator | Offscreen p95 1.45 ms, maximum 81.1 ms across 32 draws | Real display presentation remains unmeasured |
| Isolated console | Last checkpoint 1,100 requests, stopped before two hours | No target or real input. Repeat for the full duration |

### Live observations

- On Opera Air the X and LinkedIn editors received a confirmed test string.
  Both fields were cleared afterward without publication. Instagram reached
  its media picker without selecting a file. Site search focus was verified
  on X, LinkedIn, Instagram, GitHub and YouTube. Dynamic feed loading could
  still interrupt follow-up scrolling.
- On Chrome, five six-move batches increased the score on Play 2048.
  Five navigation sequences each on the Python tutorial and WCAG pages
  matched all 50 expected scroll offsets. This is a narrow transfer check.
- TextEdit received the reviewed text in a disposable document. Cold start
  sometimes exposed the file picker late. Maps, Spotify and Reddit search
  were not confirmed. The full cross-application matrix, a balanced blind
  language set and continuous reliability checks are still open.

## Transfer to external instructions

The [optional cross-domain evaluation](../Tests/External/README.md) compares the v0.2.0 router and subsequent changes on the same human-authored steps. The first held-out run matched 1,013 of 1,048 expected decisions, with 9 incorrect direct results and 26 abstentions. Application launches account for 684 cases. This is a narrow transfer check with only 43 distinct masked forms.

## Field focus after v0.2.0

A typed Practice check exposed an important difference between finding a field and actually focusing it. The previous build reported success for Search while the draft editor still received input. The updated build sets and checks Accessibility focus before reporting success. A pending field request protects the next insertion, cut or paste in that process for up to 30 seconds.

To reproduce, reset Practice, open it with “Open the Practice app” and submit each command separately.

| Command | Observed outcome |
| --- | --- |
| Click on the “Search” text box. | Focus moved from Draft editor to Search. |
| type SearchValue | Only Search contained SearchValue. |
| Focus the field named Missing | No matching control. |
| type WrongValue | Blocked. Neither field changed. |
| Focus the field named Draft editor | Focus moved to the draft. |
| type DraftValue | The draft contained DraftValue. Search still contained SearchValue. |

## Local language checks

Run `swift run -c release divesky-bench --language` from the checkout. The command evaluates the router without launching apps or contacting a model. CI checks the expected route for each case. The results below come from the same fixtures applied to both router versions.

| Decision on this development corpus | Earlier router at `0c5fc96` | Current source |
| --- | ---: | ---: |
| Expected direct action sequence | 5,434 / 46,736 | 46,736 / 46,736 |
| Incorrect direct sequence within those requests | 3,400 | 0 |
| Unexpected direct action on stop, clarification or planner cases | 183 / 2,245 | 0 / 2,245 |

The corpus targets gaps identified during development. It contains 119 multilingual requests, 75 additional conversational English requests and 48,787 unique generated English strings after removing overlaps. The latter include 1,152 two-step combinations and 1,386 rejection cases. The additional 75 requests initially scored 47/75, then 75/75 after tuning. These are regression results. Template variants share vocabulary, many differ only by a slot or a polite prefix, and examples informed the implementation. They cannot establish accuracy on unseen speech.

A release run on one Apple silicon Mac measured 0.081 ms median and 0.120 ms p95 for routing generated text. This excludes speech, app activation, Accessibility, model inference, approval and rendering. The earlier router took 0.043 ms median and 0.060 ms p95 on this set, often returning early without resolving the task. The [language guide](language.md) describes the checks and limits. A parsed control name alone does not establish that the target exists.

In a separate typed check with **Direct commands only** enabled, Practice showed the following results.

- “Click the button next to Search” proposed Find. After approval, the Search field received focus.
- “Could you summarize the page for me?” stopped at the disabled planner.
- “Could you type Move left, then press Return.” inserted the entire phrase literally. “Highlight all of this text” followed by “Insert text: Ready” left exactly `Ready`. Individual first-dispatch readings were 54, 38 and 31 ms respectively.

The checks used synthetic data. No microphone or remote API was used for this run.

## Earlier application checks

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
