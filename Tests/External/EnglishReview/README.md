# Independent audit of DiveSky ded5ef6

**Release sign-off remains open.** I tested the archived ded5ef6658530903dfad720ecdfcc65ee811a309 core on Debian 13 x86_64, Swift 6.2 release, C.UTF-8 with isolated English text and no network, accounts, models, audio or live apps. Receiver observations below come from [the receiver run](https://github.com/pvasylets/DiveSky/actions/runs/49803435080) on the same revision, hosted macOS 26 arm64, command-only input. Physical machine and UI locale are unspecified.

| Gate | Decision | Evidence |
|---|---|---|
| Feedback | BLOCKED | Earlier [d173900](https://github.com/pvasylets/DiveSky/actions/runs/49801541807) panel ordering p95 was 42.84 ms across 32 calls, first offscreen draw 371.63 ms. Two earlier prepared panel runs exceeded 100 ms at p95. Actual visible console and panel disclosure and cleanup remain unverified. |
| English speech | BLOCKED | [Apple speech replay](https://github.com/pvasylets/DiveSky/actions/runs/49790332682) on 2caafb2 reports a transcription subscription failure. Endpoint tests cannot establish human or synthetic WER, names, commands or cuts across accents and noise. |
| Language | FAIL on sample | Fresh standard accuracy 37/42, one wrong direct. Human coverage, local completion, independent intent and scenario counts remain open. |
| Responsiveness | BLOCKED | Chrome receiver p95 was 283 ms. No full speech or adjacent event trace. Prior Ollama qwen3-vl:2b warm complete-step p95 was 9.318 s over 20 synthetic proposals at 2bf4628. |
| Stop | BLOCKED | Earlier [d173900](https://github.com/pvasylets/DiveSky/actions/runs/49801541807) callback and submitted Stop text maxima were 1.32 and 0.90 ms over 32 each. No physical shortcut, live voice, field wait and takeover verification with zero residual input. |
| Context | FAIL on linked replay | Fresh clarifications 10/10. Prior chained fixture matched 9/10 after the seed. Return to the first simulated app safely clarified instead of resuming. Simulated clear and successful dispatch do not exercise actual expiry. |
| Workflows | FAIL on sampled receivers | Three receiver tests passed and Safari failed on the first scroll. Opera Air, 30 sequences, five unseen sites and real English voice workflows remain open. |
| Reliability | BLOCKED | No two-hour candidate app soak with 1,000 commands. A no-target console run on another revision would cover scheduling only. |

## Frozen sample and replay

Before inspecting changes I froze blind (SHA-256 f89f390793d6bfcbe1567fc8acadbeb23af0875f9dc97eca1d472d8cb75b38a0). Each line gives an expected outcome and request separated by a vertical bar. Run `sh replay PATH_TO_REPOSITORY blind previous` from the fixture directory with Swift 6.2. Omitting both data files runs only blind. The script compiles the candidate core in a temporary directory, prints every route and checks composition policy. Hold allows clarification or planning. Literal type payloads are tested outside active dictation. Planner outcomes were not evaluated.

| Reviewer-written sample | Total correct | Standard | Literal | Hold | Clarify | Wrong direct / direct | Plan / clarify abstentions |
|---|---|---|---|---|---|---|---|
| New | 65/70 | 37/42 | 8/8 | 10/10 | 10/10 | 1/46 | 9 / 15 |
| New without normalized overlap | 57/62 | 29/34 | 8/8 | 10/10 | 10/10 | 1/38 | 9 / 15 |
| Previous exposed | 69/70 | 40/40 | 8/8 | 12/12 | 9/10 | 0/48 | 7 / 15 |
| Previous without normalized overlap | 59/60 | 31/31 | 8/8 | 11/11 | 9/10 | 0/39 | 7 / 14 |

“Tap return” proposed pressing a named control instead of the expected Return key, one wrong proposal per 70 requests. Actual delivery was not attempted. New rows 18, 27, 30 and 35 went to planning. Previous row 67 went to planning instead of clarification.

Case-insensitive exact overlaps with the corpus were new rows 9, 11, 13, 19, 28, 31 and previous rows 2, 9, 26, 27, 29, 30, 32, 50. Replacing non-alphanumeric runs with spaces added new rows 10 and 26 and previous rows 4 and 13. No normalized matches between sets. Templates may overlap. The warm repository evaluator matched 102,981 unique requests with zero wrong direct among 91,736 expected direct-family outcomes and zero unexpected direct among 11,245 others. Router p95 was 0.696 ms across 102,787 synthetic timings.

## Receiving state and Create post

Practice verified five cycles of field values, review cancellation, acceptance and reset plus rejection after a focus change. TextEdit verified five synthetic draft corrections, undo, approved insertion and document undo through focused field values. Chrome returned 35/35 expected title markers across five cycles on local files. The new marker requires positive scrolling, an attached section and increased height. It does not assert 400 pixels. Delimited arrow counters and tab round trips passed. Nearest-rank submission-to-observation p95 was 283 ms, maximum 1,401 ms. Safari reported covered, AX hit errors -25208 and no first movement marker. Root cause remains uncertain.

Six compiled surface fixtures passed. Create post routes to composition. Known composer URLs can open directly with destination and editor checks. A UI press requires review and the surface resolver rescans uniqueness, identity, host, action and destination. A plain Post button failed composition matching. The X composer link passed. Explicit Click Create post and OCR press require approval. The d173900 check passed synthetic single, partial and duplicate image checks. The receiver suite does not establish live composition, OCR revalidation, browser Find or publication safety.
