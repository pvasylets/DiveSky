# Contributing to DiveSky

Start with the [build instructions](README.md#build-and-run). Pick one task with an observable result, such as scrolling the main feed and returning to the same position. Keep a disposable document or test page open while you work.

## Where to make changes

| Change | Entry points |
| --- | --- |
| New phrasing | `Sources/DiveSkyCore/IntentRouter.swift`, `PhraseBook.swift`, `Tests/DiveSkyTests/IntentTests.swift` |
| App shortcut | `Sources/DiveSkyCore/Navigation.swift`, `Sources/DiveSky/NavigationShortcut.swift` |
| Target selection and dispatch | `AppLauncher.swift`, `Desktop.swift`, `DirectWorkflow.swift` |
| Provider or review policy | `PlanRunner.swift`, `ReviewGate.swift`, `LocalPlanner.swift` |
| Speech timing | `VoiceTurn.swift`, `SpeechInput.swift` |

Add one positive case and one near miss. A command like “type left then stop” must preserve every word after “type”. Keep app-specific shortcuts scoped to the intended bundle. Treat text displayed by other apps as data. A model suggestion always needs review before input.

## Check a change

```sh
swift test
swift run -c release divesky-bench
./script/build_and_run.sh --verify
```

These checks work without provider accounts. For the optional model checks, use downloaded weights on a local Ollama server and set the variables in the [README](README.md#verify-and-contribute). Run those tests serially with `swift test --no-parallel` when comparing timing.

For a UI change, check both console sizes with **⌥⌘1** and **⌥⌘2**. For a new action, verify the state of the receiving app. Try moving focus or pressing Stop before dispatch. Include the exact command, macOS version, target app, expected result and actual result in the pull request. Keep account data, keys, private screens and locally signed binaries out of the repository.

For performance reports, label the start and end of the measurement. Separate parse time, input dispatch, pixel changes and confirmed task completion. See [verification](docs/verification.md) for examples.
