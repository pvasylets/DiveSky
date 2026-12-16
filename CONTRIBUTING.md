# Contributing to DiveSky

Start with the [build instructions](README.md#build-and-run). Pick one task with an observable result, such as scrolling the main feed and returning to the same position. Keep a disposable document or test page open while you work.

## Where to make changes

| Change | Entry points |
| --- | --- |
| New phrasing | [Language guide](docs/language.md#add-coverage), `EnglishPatterns.swift`, `NavigationClassifier.swift`, `Tests/Language/` |
| App shortcut | `Sources/DiveSkyCore/Navigation.swift`, `Sources/DiveSky/NavigationShortcut.swift` |
| Target selection and dispatch | `AppLauncher.swift`, `Desktop.swift`, `DirectWorkflow.swift` |
| Provider or review policy | `PlanRunner.swift`, `ReviewGate.swift`, `LocalPlanner.swift` |
| Speech timing | `VoiceTurn.swift`, `SpeechInput.swift` |

Add one positive case and one near miss. A command like “type left then stop” must preserve every word after “type”. Keep app-specific shortcuts scoped to the intended bundle. Treat text displayed by other apps as data. A model suggestion always needs review before input.

## Practice without an account

Run `./script/practice.sh` from the checkout. This builds and launches a separate SwiftUI example in `.build/Practice.app`. Practice stores the draft in memory and needs no accounts or permissions. DiveSky needs Accessibility to operate it. No model or screen recording is needed for this exercise.

Choose **Practice** in DiveSky (refresh the app list if needed), then click **Reset** in Practice. Type each command separately in DiveSky. Check the receiving window after every step.

| Command | Expected result in Practice |
| --- | --- |
| `type Left then stop.` | The draft reads `Left then stop.` including the period. |
| `Найди в окне DiveSky` | Search contains `DiveSky`. The draft is unchanged. |
| `Find Sunset on this page` | With Search still focused, the second request stops. The value stays `DiveSky`. |
| `Click Review` | DiveSky lists both buttons. The counter stays at zero. |
| `Click the button Review draft then type ShouldNeverAppear` | The title changes to `Draft review 1`. The second step stops and both fields keep their values. |
| `Click Reset` | The original title returns, both fields clear and the draft regains focus. |

To test a clarification, run `Click Review` again, then `the second one`. Check the proposed name against the second item. Stop once and confirm the counter is still zero. Repeat both commands and choose **Allow once**. The counter should increase by exactly one.

If you rebuild Practice, quit the running copy first and select the new process in DiveSky. CI builds the example with `./script/practice.sh --build-only`. The six interactions above are manual checks.

## Check a change

```sh
swift test
swift run -c release divesky-bench
swift run -c release divesky-bench --language
./script/build_and_run.sh --verify
```

These checks work without provider accounts. For the optional model checks, use downloaded weights on a local Ollama server and set the variables in the [README](README.md#verify-and-contribute). Run those tests serially with `swift test --no-parallel` when comparing timing.

For an independent text check, read the [optional external evaluation](Tests/External/README.md) before downloading any data. Its source fixtures remain outside the app and CI.

For a UI change, check both console sizes with **⌥⌘1** and **⌥⌘2**. For a new action, verify the state of the receiving app. Try moving focus or pressing Stop before dispatch. Include the exact command, macOS version, target app, expected result and actual result in the pull request. Keep account data, keys, private screens and locally signed binaries out of the repository.

For performance reports, label the start and end of the measurement. Separate parse time, input dispatch, pixel changes and confirmed task completion. See [verification](docs/verification.md) for examples.
