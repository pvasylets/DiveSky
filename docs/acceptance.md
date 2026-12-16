# English voice workflows · candidate acceptance

This is a test contract. Targets below are release gates, not product claims.
Record the build, machine, locale, input source, warm/cold state and sample
counts with each result. Keep private speech, drafts and window data out of logs.

| Area | Target | Evidence |
| --- | --- | --- |
| Feedback | Show AI thinking with provider, local/cloud and screen use within 100 ms. Clear on review, failure, cancellation and completion. | Observe both console and nonactivating panel. Include reduced motion, narrow windows and failed requests. |
| English speech | Quiet WER ≤3%, moderate noise ≤8%, ≥96% correct commands, ≥98% names, ≤1% early cuts | Replay labeled audio through the recognizer. Report human vs synthesized separately. Include US, UK and accented English, pauses, repairs, fast speech and five minutes of dictation. |
| Language | ≥97% exact standard commands, ≥95% local, ≤0.5% incorrect direct, p95 ≤10 ms | ≥150 distinct intents, ≥300 scenarios, ≥100,000 generated requests and ≥3,000 independent human requests balanced by family. Report sample overlap, abstentions and wrong actions separately. |
| Responsiveness | p95 first partial ≤300 ms, endpoint ≤500 ms, final to dispatch and adjacent direct inputs ≤150 ms, end to visible result ≤700 ms, warm local model first result ≤2.5 s | Time actual edges. Account for load, network and review separately. |
| Stop | Button or shortcut ≤100 ms, recognized stop ≤150 ms. Zero further input | Interrupt a sequence, model request, field wait and approval. Include manual takeover. |
| Context | ≥95% correct clarifications, ten connected turns | Repeat, reverse, change distance, correct a choice, reject stale references, switch apps, resume and forget. Never replay a mutation. |
| Workflows | ≥90% core, ≥80% on five unseen sites without adapters, ≥95% steps | ≥30 sequences of 5–15 actions. Repeat each core flow ≥5 times. Check receiving state, not dispatch alone. Test Opera Air, Chrome and Safari. |
| Reliability | ≥2 hours continuous, ≥1,000 commands, zero crashes, hangs or unsafe actions | Keep isolated routing stress, real app soak and interactive trials separate. |

## Scenarios

- Open a browser, visit X, scroll the feed, adjust the distance, stop,
  search, start a post, dictate text, revise tone, keep the first sentence,
  restore a version and switch tabs with the original intact. Repeat on
  LinkedIn. On Instagram test profile, feed, search and creation up to the
  media prerequisite. Do not select personal media or publish.
- GitHub repository, README, issues and tabs. Reddit community, search and
  editor. YouTube and Spotify search and playback. Calendar views, Notes
  and TextEdit editing, Finder navigation and selection, Maps search, pan
  and zoom, Mail with synthetic content, disposable Docs and 2048 arrows.
- Dictate literal instructions, line breaks and paragraphs. Correct a phrase,
  delete the last sentence, undo and leave dictation. Distinguish guidance
  from action. Recheck editor identity after changes of focus, tab or dialog.
- Exercise duplicate or missing controls, denied permission, offline models,
  timeouts, hostile UI text and edits during review. No unintended send,
  publication, wrong-field insertion, actions after cancellation, or
  undisclosed network transfer. Use isolated fixtures for destructive tests.

## Verification order

1. Reproduce the tagged baseline. Inspect dependencies, input boundaries and failure paths.
2. Verify model lifecycle and cancellation. Replay recorded audio separately from text.
3. Exercise contextual commands, editor binding, correction and fallback in fixtures.
4. Run language regression and external evaluation, then live workflows.
5. Have an independent reviewer reproduce results, try unseen requests and mark
   each gate pass, fail or blocked. Fix failures and repeat. Missing evidence
   leaves the gate open.
