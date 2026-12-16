# Verification

## Cloud checks for 0.3.0

Candidate `ded5ef6` on `feature/english-voice-workflows` descends from
`59557d8`. All results below are diagnostics. Release remains blocked.
No live accounts, paid inference, real microphone input or user desktop
windows were used. The CI app and its temporary signature stay on the runner.

### Portable results

Debian 13, x86_64, Swift 6.2, C.UTF-8. Release text timings include the
first call in a batch, with no recognition, inference or desktop dispatch.
Shared runner load varies. The tagged comparison used an isolated export
with the CoreGraphics import replaced by Foundation for Linux.

| Build and input | Observed result |
| --- | --- |
| v0.2.1, original corpus | 48,981/48,981 expected, p95 0.412 ms |
| 96995af, handoff router with Linux support | 102,981/102,981 expected, p95 0.747 ms |
| ded5ef6, same development corpus | 91,736/91,736 expected direct sequences, 0 unexpected direct of 11,245 other cases, p95 1.250 ms |
| AndroidControl dev, previously seen | 380/390 exact, 0 wrong direct, 10 abstentions |
| AndroidControl test, previously seen | 1,015/1,048 exact, 9 wrong direct, 24 abstentions. Two screen scrolling forms improved |
| Broader transfer, previously seen | 11,660/12,139 expected, 30 scored wrong direct, 449 abstentions. Only the tap family is checked in 11,166 cases |

The broader result regressed from 11,670 expected in the handoff notes.
The evaluator counts a choice reply as a direct mismatch. A comparison
with the Linux handoff router found ten ordinal click requests routed to
choice handling in place of seven presses and three clarifications.
A choice without a current list stops in the console. The evaluator was
left unchanged. The Android examples are heavily skewed toward launches
or taps. They cannot establish accuracy for 3,000 balanced human requests.

`WorkflowMatrixTests` checks 30 five-step route sequences and six draft
sequences across browser and social site combinations using a fixed revision.
The five additional hosts exercise generic URL parsing. These tests never
load the pages. No workflow success rate can be inferred.

### Speech

The portable detector replay used the 73 public read-aloud clips from
`Tests/Speech/read_speech.py` with and without 15 dB noise. Each clip starts
with a new detector, a virtual 32 ms clock and no partial transcripts.
The clean reference endpoint is an energy proxy. Long prose contains
internal pauses and is particularly unlike a short command.

| Input | Command cuts | Dictation cuts | Timeouts |
| --- | ---: | ---: | ---: |
| Quiet before and after the onset hysteresis change | 37/73 | 4/73 | 0 |
| Noisy before | 44/73 | 6/73 | 0 |
| Noisy after | 40/73 | 4/73 | 0 |

Completed endpoints had p95 384 ms in command mode and 864 ms in dictation
mode. Early cuts are excluded from these percentiles and counted above.
The readings were used for tuning. The early-cut target remains open.

[Apple speech diagnostics](https://github.com/pvasylets/DiveSky/actions/runs/49790332682)
on `2caafb2` generated 36 English examples for each of Samantha, Daniel and
Aman locally. Detector-only replay in each mode completed 108/108 in quiet
and 107/108 at 15 dB with no early cuts and one noisy timeout. Completed
virtual p95 was 384 ms for commands and 864 ms for dictation.

The recognition stage failed. SpeechTranscriber reported unavailable,
and AssetInventory reported unsupported. Despite a successful locale
reservation, the disposable application and SwiftPM helper both reported
that they were not subscribed to transcription.en. No post-change WER,
name accuracy, first partial or real recognizer endpoint can be reported.
Earlier Apple silicon results below predate these changes.

### Independent checks

Successive reviews used frozen, reviewer-written English prompts. Once
inspected, a set was used only for regression. Guidance scores cover
delegation, not answer quality. Context tests simulate a successful move.
A choice with no current list counts as a clarification.

* On `7019f05`, 44/50 matched. Three wrong direct decisions among 40
  standalone examples included a spurious application name and unresolved
  references. A synthetic browser focus check also accepted address or tab
  search labels. Subsequent changes require explicit consistent Find labels
  and a complete path outside web content to the pinned window. This may
  reject unlabeled or unfamiliar localized Find fields.
* On `377d54d`, all 200 prior cases matched. All 16 synthetic Find checks
  matched. The new set scored 45/50 including 27/30 standard, 4/5 ambiguous,
  9/10 dictation, 3/3 guidance and 2/2 prohibitions. Removing three normalized
  corpus overlaps left 42/47, 25/28 standard and zero wrong direct among 37
  standalone cases. The linked replay matched 9/10 after the seed. Returning
  to an app cleared history and requested clarification instead of resuming
  a movement. The next revision added possessive sentence edits, keyboard
  modifiers and a guard against replaying an unspecified target.
* On `235b648`, a new reviewer froze 70 requests before reading the code.
  The previous 50 matched in full. The new set matched 68/70. After removing
  ten corpus matches, 58/60 matched (27/28 standard, 8/8 literal, 23/24
  expected holds, 14 planner referrals and 10 clarifications). One further
  normalized overlap with the prior review leaves 57/59 and 26/27 standard.
  "Press backspace" went to planning. "Click Create post" yielded a named
  press rather than the expected hold. Approval remains mandatory. This is
  a route mismatch and no publication was attempted. The reviewer also
  reproduced the 9/10 dialogue and 16/16 Find checks and exercised 100
  isolated review cancellations. The language and context samples missed
  their gates. Six other areas lacked complete release evidence.

* On `d173900`, 60/70 matched, 50/60 excluding normalized corpus
  overlaps. Standard commands scored 24/31 without those overlaps, with
  two wrong or unexpected direct proposals out of 60 total. "Tap the
  right arrow" was treated as a control label, and "Click that other
  button" as a definite target. The following change distinguishes
  unquoted arrow keys and rejects ambiguous references.

* On `ded5ef6`, the prior set matched 69/70 with 40/40 standard and no
  wrong direct. A fresh set matched 65/70 (37/42 standard). Excluding
  eight normalized corpus overlaps left 57/62, including 29/34 standard,
  8/8 literal, 10/10 holds and 10/10 clarifications. Nine went to planning
  and 15 to clarification. One of 38 direct proposals was wrong.
  "Tap return" targeted a control instead of the Return key. Delivery
  was not tested. See the [independent report and replay](../Tests/External/EnglishReview/README.md).
  The release decision below incorporates the subsequent macOS rerun.

### Apple checks

[macOS checks](https://github.com/pvasylets/DiveSky/actions/runs/49803434879)
on `ded5ef6`, hosted arm64 macOS 26, Xcode 26.6, Apple Swift 6.3.3.
The offline invocation reported 108 tests. Counting individual results
gives 96 passed and 12 skipped, with opt-in measurements run separately.
The 102,981-case release run had router p95 0.571 ms. The app
passed strict signature verification in CI and Practice built successfully.
No distribution signature or notarization was attempted.

* In 32 samples the first offscreen draw took 276.66 ms and p95 was
  6.30 ms. The two widths and motion settings exercise rendering only.
  AppKit setup took 264.23 ms before requests. The prepared nonactivating
  panel ordered and cleared 32 times, first 65.31 ms, p95 65.31 ms,
  maximum 134.86 ms. Earlier runs with the same panel code reached
  [p95 125.75 ms](https://github.com/pvasylets/DiveSky/actions/runs/49799581884)
  and [155.99 ms](https://github.com/pvasylets/DiveSky/actions/runs/49800466490). Ordering does not time the first displayed frame.
* Stop callback, already-recognized Stop, suspended planner cancellation,
  between-action cancellation and pending review cancellation had p95
  0.421, 0.340, 0.451, 0.202 and 0.167 ms respectively (32 each).
  These timings exclude keyboard delivery and speech recognition.
* Vision matched an isolated full Create post label at the expected
  position and rejected partial and duplicate labels on in-memory images.
  No captured content or click was involved.
* [Local planning](https://github.com/pvasylets/DiveSky/actions/runs/49792275299)
  on `2bf4628`, hosted arm64 macOS 26.7.3, Ollama 0.40.22, qwen3-vl:2b
  (manifest 0635d9d857d4), cloud disabled, no image. All 21 complete
  proposals selected the correct synthetic button across four repeated
  names. The first call took 43.48 s and the following 20 had p95 9.32 s,
  above 2.5 s. This narrow test cannot establish model accuracy.

### Isolated receiving windows

[Receiver run on ded5ef6](https://github.com/pvasylets/DiveSky/actions/runs/49803435080)
used English typed commands with the planner disabled. These are actual
application observations in disposable hosted sessions. Only fixture
markers and aggregate measurements are reported. The job failed on Safari.

| Target | Observed outcome | Limitation |
| --- | --- | --- |
| Practice | 5/5 sequences with verified draft value, native Find value, cancelled review, title change on approved review and reset. Switching focus to a second field during draft review left both fields unchanged and retained the draft. | Explicit selection of Draft editor was needed. Cancellation checks the title after 250 ms. |
| TextEdit | 5/5 separate empty files. Bound draft, replacement, draft undo, approved insertion, exact field value and application undo observed. | Earlier reuse of one document produced stale binding errors. Separate file trials with overlapping app lifetimes also failed intermittently. |
| Chrome | 35/35 expected markers across five sequences. Scroll, delayed document growth, return to top, three arrow inputs, switch to another local tab and return with the original counter intact. | Positive displacement and growth verified, not exact pixels. No remote sites or authenticated composers. |
| Safari | 0/5 sequences completed. Stopped on the first scroll. | Both AX hit tests returned -25208. The top window at the test point had a different owner and bounds. No input was forced through. |

The local page changes a delimited title marker after receiving input. For
the downward scroll it also requires an attached new node and an increase
in document height. Chrome command submission through console completion
and observed marker had nearest-rank p95 283 ms (35 samples, first 1,401 ms).
The receiver clock excludes STT and does not measure screen presentation.
Earlier 25-marker trials on the same application code varied. One reached
p95 1,328 ms, and one missed the first movement. See the [earlier run](https://github.com/pvasylets/DiveSky/actions/runs/49800466584).
No browser was controlled outside the hosted runner.

The synthetic matrix covers the requested application names. Actual X,
LinkedIn, Instagram, GitHub, Reddit, YouTube, Spotify, Calendar, Maps,
Finder, Notes, Mail, Docs, Play 2048, Opera Air and five unseen sites have
no new end-to-end pass. Neither Chrome's local page nor the desktop test
draft establishes that a social draft is retained in a real browser tab.

### Isolated reliability

The [two-hour run](https://github.com/pvasylets/DiveSky/actions/runs/49788975438)
on the earlier `4d1e03d` completed 1,728 requests in 7,200.638 seconds
without a crash or a failed assertion. The first attempt could not obtain
a hosted runner. The successful retry used one ConsoleModel, ten rotating
English inputs, a four-second sleep and cancellation every seventh iteration.
Each iteration required no target, no lingering busy state within two seconds,
no pending review or disclosure, no first action and at most 40 records.
This is isolated scheduling evidence. It does not measure continuous input
delivery, observation of unsafe effects or stability of the final candidate
with a live target.

### Release decision

| Gate | Decision and missing evidence |
| --- | --- |
| Feedback | Over budget on some panel calls. Measure the first visible frame and cleanup on both views, including errors and reduced motion. |
| English speech | Blocked by an unsupported transcription asset. The detector also cuts long readings early. No post-change recognizer pass. |
| Language | Below target on the independent sample. Still missing 3,000 balanced human requests and verified coverage of 150 intents and 300 scenarios. |
| Responsiveness | Warm complete proposals exceed budget. Speech, adjacent input and end-to-visible timing remain open. |
| Stop | Handler and review checks only. Physical shortcut, spoken Stop, interrupted field wait, manual takeover and absence of late input still need verification. |
| Context | Linked replay below 95%. Confirm real expiry and correction across ten delivered turns without replaying mutations. |
| Workflows | Safari failed. The repeated three-browser, 30-sequence and five-unseen-site matrix remains incomplete. |
| Reliability | Keep isolated console scheduling separate from continuous live target control and interactive testing. |

## Earlier English workflows in development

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
