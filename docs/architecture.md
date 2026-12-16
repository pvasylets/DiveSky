# Architecture and quality target

The reference is [Zico's OpenDive recording](https://x.com/zicojiao/status/2132865692789879280). The 43-second recording shows a persistent macOS session opening the existing 2048 web game, moving tiles, staying visible over the browser, and returning to the desktop. Around 0:16 the board shows score 0, and around 0:23 it shows score 24. Those frames establish that the board changed. Measuring individual utterance and input timestamps requires a matched run. [OpenDive source](https://github.com/zicojiao/opendive).

## Design

~~~text
Typed command or VoiceTurn
    └── IntentRouter
        ├── Stop or clarify
        ├── DirectWorkflow → Desktop or WindowReader
        └── PlanRunner → ReviewGate → Desktop or WindowReader
~~~

**Input.** Speech starts only in a user-initiated session. Local audio activity and transcript stability determine the end of a turn. Typed input and completed speech share a router. The console owns one running task and a single replacement slot. Stop clears the slot, cancels the task and releases any pending review.

**Local language.** [The routing guide](language.md) covers ordered English patterns, typed slots, navigation prototypes, score thresholds and refusal cases. Recognized commands run without generative inference. The direct-only setting disables both normal planning and fallback from a failed app lookup.

**Direct commands.** `DiveSkyCore` contains the vocabulary, typed actions and control matching. `IntentRouter` must resolve a complete sequence before dispatching its first step. Literal dictation consumes the remaining text. `CommandContext` holds either one reversible navigation operation or a list of matching controls. Replies expire after 30 seconds and must target the same process. An ordinal reply always opens a review for the saved control. It cannot resume a command chain. An application or tab change invalidates the context when the available window attributes change.

**Execution.** `AppLauncher` uses Launch Services with known bundle identifiers, running applications and exact application names in standard installation folders. `DirectWorkflow` coordinates dispatch, cancellation and optional timing. `Desktop` keeps native Accessibility references isolated in an actor. It checks the process, foreground application, focused window, document and title. Browsers can hide tab identity or reuse a title, so these checks cannot detect every navigation. The only intentional document transition inside a direct sequence is a new document. It must expose a changed identity before a subsequent action.

**Input safety.** `InputGuard` checks physical input before dispatch. Direct controls are checked again against the live element. Ambiguous names stop the action. A partial name requires review. Browser scrolling uses a wheel event over a point in the selected window after checking its Accessibility owner. Returning to the top applies a bounded scroll of 30,000 pixels, which can fall short on long feeds. Measured scrolls also use checked wheel events in other apps. Ordinary page scrolling in other apps uses page keys. Search verification requires focus to move to a search field. It checks field roles and whole words in accessible labels without reading the field value. An unverified search ends the sequence and cannot be repeated or reversed by reference.

**Planning.** `PlannerSettings` holds session credentials and remote image consent. `PlanRunner` observes the target for each step, restricts read-only goals, rejects repeated actions and stops at eight steps. `ReviewGate` binds a response to one pending decision. A remote request and a subsequent action have separate approvals. A draft can return text or ask for clarification. Ollama receives only the writing brief for that path. The app ends a plan immediately after insertion.

**Window images.** `WindowReader` captures the selected window for OCR, optional visual planning or diagnostics. Reviewed clicks and gestures compare a fresh frame, window geometry and a small region around the requested point. Measurements sample pixel changes independently of the receiving app’s actual state.

[Apple Accessibility API](https://developer.apple.com/documentation/applicationservices/axuielement_h), [ScreenCaptureKit filters](https://developer.apple.com/documentation/screencapturekit/sccontentfilter), [Apple on-device model availability](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models), [Ollama structured outputs](https://docs.ollama.com/capabilities/structured-outputs).

OpenDive uses a persistent Gemini Live connection for voice, window images and captions. This approach supports broader interpretation and incurs network and inference time. DiveSky uses a local path for common commands and keeps screenshots out of that path. The current model path makes a request for each proposed action and is intended for bounded tasks.

## English interaction boundaries

- `EnglishTranscription` uses installed on-device SpeechAnalyzer assets. The
  legacy on-device recognizer remains available when the new module cannot
  be prepared. `AnalyzerStream` isolates the tap buffer, bounds backlog and
  fails the turn if processing cannot keep up. Only an explicit stop may
  interrupt while the result is still provisional.
- `Conversation` retains at most ten navigation actions for 30 seconds in the
  same process. `CommandContext` owns the current control choices. A tab
  switch can precede one viewport command in an identified browser, subject
  to a new window observation. Manual input interrupts the chain.
- `SurfaceWorkflow` uses `SiteNavigation` for known HTTPS destinations and
  `SurfaceResolver` for enabled controls. Focus must resolve to a live field.
  Ambiguous controls stop. A generic action button requires fresh approval,
  including when it looks like a composer or playback control.
- `Dictation` stages text and edits in memory. `DraftRevision` accepts
  text-only output from a local planner. `EditorBinding` records process,
  window, focused element and a transient value fingerprint. Insertion
  checks those again after review and verifies the resulting value.
  Partial insertion is possible if focus changes halfway through typing.
- `ModelActivity` owns the active provider and image disclosure. Planner
  settings checks and commands share this lifecycle. Each call has a
  separate identity so a late cancellation cannot hide another request.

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

[OpenAI’s Skydive](https://openai.com/index/meet-skydive/) is the product inspiration. OpenDive is a separate community reference for the 2048 test. DiveSky is an independent implementation. It operates one selected application at a time and asks for review of model-proposed interactions. It does not reproduce Skydive’s continuous multimodal session or guarantee equivalent task coverage.

## Workflow safety and feedback

A browser launch can precede a restricted HTTPS continuation. The app
checks the returned browser process, the committed outer web area and its
URL. A typed address alone cannot establish arrival. A follow-up scroll
can repeat a missing web-area observation three times at 35 ms intervals.
It stops on a conflicting identity. These retries never reissue input.

Every surface press goes through review, including search disclosures and
each step of Instagram creation. Focusing a verified field is separate
from pressing a button. A disclosure can renew the user-input guard only
through the path that checks the new search focus. OCR repeats exact,
unique text matching at the approved position and rechecks window geometry
and the local image region before dispatch.

A draft holds a field reference, window identity, value fingerprint and,
for nonempty fields, a UTF-16 caret offset. Browser drafts also retain the
outer page reference and URL. Missing caret information or a selection in
nonempty text blocks insertion. Verification compares the resulting field
with the entire expected value. Apps that normalize whitespace or change
their title during typing can interrupt verification. Check the editor
before retrying a partial insertion. Accessibility checks and event delivery
are separate operations, so there is still a race with external changes.

The console and nonactivating panel list concurrent requests independently.
Each row identifies the provider, local or cloud execution and whether the
request includes UI labels, an image, both or text alone. The connection
test can be stopped even when there is no active command. Panel ordering,
offscreen layout and the first visible frame are separate measurements.
