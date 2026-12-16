# DiveSky

Voice control for macOS, inspired by [OpenAI’s Skydive](https://openai.com/index/meet-skydive/). DiveSky is an independent open-source developer preview.

[![DiveSky — control your Mac by voice](docs/DiveSky.gif)](https://github.com/pvasylets/DiveSky/releases/download/v0.1.1/DiveSky.mp4)

**[Watch the launch film with sound · 25s](https://github.com/pvasylets/DiveSky/releases/download/v0.1.1/DiveSky.mp4)** · [Uncut Opera demo · 17s](https://github.com/pvasylets/DiveSky/releases/download/v0.1.0/DiveSky-Opera.mp4) · [Test results](docs/verification.md) · [Design](docs/architecture.md)

Seven spoken moves and a stop in one take. The Mac microphone picked up a synthetic voice. Speech recognition, command parsing and dispatch ran locally. DiveSky sent ordinary arrow keys to Opera Air. The [game by Gabriele Cirulli](https://play2048.co/) runs in the browser.

## Build and run

Use an Apple silicon Mac with macOS 26+ and Xcode 26+.

```sh
git clone https://github.com/pvasylets/DiveSky.git
cd DiveSky
./script/build_and_run.sh
```

This launches `dist/DiveSky.app`. The build uses ad hoc signing by default. To retain a stable identity across builds, set `DIVESKY_SIGN_IDENTITY` to an existing Apple Development identity. After an ad hoc rebuild, macOS may still show enabled permissions for the old binary. If access fails, remove the old entry in Privacy & Security, add the current app and follow any restart prompt.

## Try it in a minute

1. Type `Open Calculator` and press **⌘Return**. Calculator becomes the target. Grant **Accessibility** in DiveSky settings to operate other apps. Try `Show controls`.
2. Select **Speak**, allow Microphone and Speech Recognition and say “Computer, open 2048”. Keep the game in front. Say “Computer, move right”, pause, then “Computer, move down”.
3. Say “Stop” or press **⇧⌘.** to stop listening and cancel pending work. **⌥⌘.** starts a voice session targeting the frontmost app, or ends the active session.

Speech requires on-device recognition assets for your chosen language. In a quiet room you can switch off **Require “Computer” before each spoken command** for the session, as in the recording. Many direct commands execute immediately. Editing shortcuts and relative clicks can ask for confirmation. Nearby speech or audio can trigger them. Stop before entering credentials or changing tasks.

To try typing, search and interrupted commands without a personal account, run `./script/practice.sh` and follow the [six-step exercise](CONTRIBUTING.md#practice-without-an-account).

## English drafts and local speech

Choose **Settings → Prepare English speech** to install Apple's on-device English
transcription assets. When the newer recognizer is unavailable DiveSky tries
on-device Speech Recognition. While a planner runs, **AI is thinking…** names
the provider and indicates local or cloud processing and any window image.
Direct commands do not call a planner.

Try these commands separately. If addressing is on, say “Computer” before
each navigation command. During active dictation, speak the text directly.

1. **Open my browser** and **Open X** or **Open LinkedIn**. Wait for sign-in and page loading.
2. **Scroll down 300 pixels**, **A touch more**, **Go the other way**.
3. **Start a post**. Check for **Dictation · In DiveSky only** before speaking.
   On Instagram, stop at the photo or video picker.
4. **We ship on Friday.** Then **New paragraph** and **Any thoughts?**
   Say **Replace Friday with Monday** or **Undo that** to edit locally.
   Say **Literal stop** to add the word “stop”.
5. **Make it sound more casual** asks the selected local planner to revise the draft.
   **Undo that** restores the previous version. **Command mode** pauses dictation.
6. **Insert draft** opens a review. Check the recipient and text, then choose
   **Allow once**. Switching fields or changing the editor can invalidate the
   insertion. Check the field before retrying. Insertion never requests publication.

Drafts live in memory. Keep the app open and do not clear activity until you
have finished. Website layouts, language, authentication and Accessibility
support affect these workflows. See the [acceptance criteria](docs/acceptance.md)
and [speech checks](Tests/Speech/README.md) for what is measured.

## What you can say

Type these phrases first. In a voice session, add “Computer” or “Компьютер” when addressing is enabled. The examples below describe the current source branch.

| Phrase | Expected behavior |
| --- | --- |
| “Could you open GitHub?” · “Перейди в инстаграм” | Opens a new page in the selected supported browser or the default browser. |
| “Open release v0.2.1 for DiveSky” | Opens a specific GitHub release. Try “Show releases for owner/repo” for other projects. |
| “Покажи следующую неделю” · “Back to today” | Uses Calendar’s week view and date shortcuts. |
| “Scroll down a bit” · “А теперь обратно” | Scrolls a short distance and reverses it on the same target. |
| “Scroll down 300 pixels twice” · “Another 90 pixels” | Requests two measured scrolls, then reuses the direction. |
| “Click the button next to Search” | Looks for a single nearby button, shows its name and waits for approval. |
| “Highlight all of this text” · “Copy what I selected” | Uses named Mac shortcuts. Review the copy before it runs. |
| “Find DiveSky on this page” · “Найди в окне DiveSky” | Opens Find and inserts the literal term only after verifying a change to a search field. No Return key is sent. |
| “Open Spotify then search” | Requests quick search. If DiveSky cannot confirm focus, it stops before the next step. |
| “Click the "Search" text box” | Explicitly requests focus in the named field and checks which element received it. |
| “Show controls” · “Click the button Continue” | Matches an enabled control by name and optional role (button, link or field). Buttons, links and partial labels require review. |
| “Прочитай экран” · “Click text Continue” | Runs local OCR. Clicking requires one complete matching text region. |
| “Open TextEdit then new document then type Hello from DiveSky” | Creates an empty document and inserts the literal text after “type”. |

When a single click request matches two to six controls, DiveSky shows a numbered list. Say “the second one” or “вторую” within 30 seconds. Review the full label and target app before selecting **Allow once**. The number refers to the displayed list, separate from control IDs like `#12`.

A sequence can contain up to 12 steps. Use “then” or “затем” between steps. Open a website separately and check the loaded tab before the next request. “Again” and “обратно” use up to 30 seconds of recent navigation context. Clicking and typing cannot be repeated by reference. Change the console size with **⌥⌘1** and **⌥⌘2**.

For a model-free session, turn on **Settings → Direct commands only**. Unrecognized tasks stop before planning. The [language guide](docs/language.md) covers English phrase patterns, semantic navigation, context and limits.

## Choose a model for other requests

Direct commands work without an API key or a language model. The default planner is **Apple Intelligence**, when available. It uses named controls. For local vision, start Ollama on your Mac in one terminal and pull a model in another.

```sh
OLLAMA_NO_CLOUD=1 ollama serve
# In another terminal
ollama pull qwen3-vl:2b
```

If a server is already running, check its settings first. Select **Ollama**, enter `qwen3-vl:2b` and enable **Include window images** for visual questions like “What is the score?”. DiveSky connects to `127.0.0.1:11434`. Use downloaded weights and keep cloud features disabled on that server. After setup, `./script/Start\ Local.command` can start an installed Ollama CLI and open the built app.

**OpenAI** and **Anthropic** are optional remote planners. Enter a session key in Settings or supply `OPENAI_API_KEY` or `ANTHROPIC_API_KEY` in the app process environment. Never commit credentials. Before each remote planning request, review the goal, app, control labels, recent steps and optional image. **Send once** shares this context with the selected provider. API fees and provider data policies apply.

Model actions require review. Check the target and proposed text or coordinates before **Allow once**. For example, focus an empty TextEdit document and ask “Draft a two-sentence invitation to a hike and insert it here”. Explicit drafting requests omit the window image and control labels. Check the preview and destination before inserting. Before insertion, the preview flags numeric strings absent from the request. This literal check can flag formatting changes and miss invented details such as names or places. The plan ends after insertion. A vision model may propose a click, drag, control-drag or zoom. Their effects depend on the receiving app. Plans stop after eight actions. Keep the target in front and avoid private windows.

## Privacy and limitations

Screen Recording is required for OCR, optional images and the optional **Measure window changes after navigation and arrows** diagnostic. The diagnostic compares frames for up to 800 ms after dispatch. Any animation may trigger it. DiveSky keeps captures in memory. An enabled local vision planner receives the selected window, including browser chrome. Remote image sharing requires separate opt-in and review. Activity can include sensitive text. Clear it after use.

Support varies by app. A successful input dispatch does not prove that the intended action occurred. Browser controls can be sparse. Calendar navigation uses app-specific shortcuts. Rescheduling events, using Mail and manipulating maps depend on the target UI. The [verification notes](docs/verification.md) separate live tests from examples and limitations.

## Verify and contribute

```sh
swift test
swift run -c release divesky-bench
swift run -c release divesky-bench --language
./script/build_and_run.sh --verify
# Optional real model tests with a running local server
DIVESKY_TEXT_MODEL=qwen3-vl:2b DIVESKY_VISION_MODEL=qwen3-vl:2b swift test
```

See the [contribution guide](CONTRIBUTING.md) for the module layout and checks. Try a short command in another app or language and [open an issue](https://github.com/pvasylets/DiveSky/issues) with your macOS version, exact phrase, expected result and observed behavior. Use a disposable document and omit private text, keys and screenshots. Reproducible tests for interrupted commands and unexpected focus changes are especially useful.

[MIT license](LICENSE) · [Release notes](docs/release.md)
