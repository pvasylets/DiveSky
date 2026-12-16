# How DiveSky understands a command

Try **Settings → Direct commands only**. Type a request, check the selected app and verify what changed. This setting disables fallback to all planners, including for drafts and unsuccessful multiword app lookups. Local speech recognition, Accessibility, optional OCR and explicit website launches still work. Opening a site can send a request to that site.

| Request | Interpretation |
| --- | --- |
| Keep going a little further down | Scroll down by a small amount |
| Move the page up three hundred pixels twice | Two upward wheel events of 300 pixels each |
| Another 90 pixels | Use the previous scroll direction in the same window |
| Go the other way | Reverse the previous navigation, keeping its amount |
| Go down | Down arrow |
| Take me to the tab on the left | Previous tab |
| Show me my schedule for next week | Open Calendar if necessary, select week view, reset to today, advance one period |
| Select everything in this field | Select all in the focused app |
| Click the button next to Search | Propose a neighboring button and wait for approval |
| Find on this page: Cats and dogs | Open Find, verify focus, insert the term and stop |
| Type Don't click Save, then stop. | Insert every word after Type, including the punctuation |
| Click Save or Cancel | Ask for one target |
| Summarize the document | Request a planner, or stop when direct commands only is enabled |

A trailing role also works, as in `Click the "Review draft" button`. To choose a native app explicitly, include “app” after its name. For instance “Open the GitHub app” looks for an installed application, while “Open GitHub” opens the website.

## Inside the router

1. **Keep the original input.** Stop, direction sequences, drafting requests and questions have distinct paths. Dictation and search preserve the remaining payload. Spoken repairs apply to known destinations and narrow movement contexts. There is no global spell check on the user's text.
2. **Parse ordered phrases.** `EnglishPatterns` indexes rules by first word. Each slot contains alternative spans, including optional and multiword forms. A match must consume the entire phrase. `KeyboardLanguage` accepts named operations and a fixed set of modifier chords. `CalendarLanguage` binds a view and a bounded offset from today.
3. **Classify navigation.** `ScrollParameters` extracts distance, units and repetitions. `NavigationClassifier` maps words to concepts, rejects unknown content words and compares the concept set with prototypes for eleven intents. For a feature present in n of N prototypes its weight is `1 + log(N/n)`. The score is the weight of the intersection divided by the geometric mean of the two sets' total weights. The best class needs 0.78 and a lead of 0.075 over the next class. These are engineering thresholds. They do not express a probability. Direction, target and unit constraints still apply. The model uses hand-authored prototypes and requires no downloaded weights.
4. **Bind or abstain.** Named applications, HTTP(S) addresses, repositories and controls have their own resolvers. The router checks the whole sequence before dispatch. Direct operations still pass through app, window and review checks. An incomplete chain or conflicting command can require clarification. Other unsupported requests can reach the planner when enabled.
5. **Resolve references against live state.** Navigation replies expire after 30 seconds. Only the previous reversible navigation is eligible. A relative button needs one exact anchor and a compatible role, at least half the shorter extent overlapping on the other axis, a gap of at most 160 points and at least 12 points of separation from a competing candidate. DiveSky checks the pair again after approval and uses Accessibility to activate the control.

The split between intent and arguments draws on [work on hierarchical semantic parsing](https://aclanthology.org/D19-1163/). Separate evaluation of unsupported requests follows [research on out-of-scope prediction](https://aclanthology.org/D19-1131/). DiveSky uses its own examples and implementation.

## Add coverage

For an existing operation, start in [Language](../Sources/DiveSkyCore/Language).
SwiftPM embeds these six UTF-8 JSON files in the executable. Rebuild after
editing. No runtime configuration directory or network request is required.
Standalone `swiftc` evaluators use the same files next to the source.

| What to change | File | Example |
| --- | --- | --- |
| Exact commands and app-scoped search | [phrases.json](../Sources/DiveSkyCore/Language/phrases.json) | Add an alias to `shortcuts → shortcut.newTab` or `scoped → musicSearch`. |
| Ordered templates and shared alternatives | [patterns.json](../Sources/DiveSkyCore/Language/patterns.json) | Add a rule or extend a group shared by several rules. |
| Navigation synonyms and follow-ups | [navigation.json](../Sources/DiveSkyCore/Language/navigation.json) | `features` accepts single words. `replies` accepts whole phrases. |
| User requests and on-screen names | [surfaces.json](../Sources/DiveSkyCore/Language/surfaces.json) | `phrases` are complete commands, `destinations` follow a navigation verb, and `labels` match controls. |
| Active dictation edits | [dictation.json](../Sources/DiveSkyCore/Language/dictation.json) | Add a phrase to `deleteSentence`. Test the same phrase with a literal prefix. |
| Speech hints and destination repairs | [speech.json](../Sources/DiveSkyCore/Language/speech.json) | Add a recognition hint to one language or a complete spoken variant to `repairs`. |

For example, to recognize “display the available widgets” and “bring up
available widgets”, append this object to the `rules` array in `patterns.json`.

```json
{
  "action": "inspect",
  "slots": ["display|bring up", "|the", "available widgets"]
}
```

Each slot matches one exact alternative separated by `|`. A leading or trailing
empty alternative makes the slot optional. The first slot must consume words.
Use `$move` to reference the shared `move` group. A rule has at most 12 slots
and the matcher accepts at most 20 words. The entire input must match.
Use lowercase and single spaces for command aliases. Preserve case in speech
hints and canonical destination names. Test Russian and Polish accent folding
when adding synonyms.

[LanguageActions.swift](../Sources/DiveSkyCore/LanguageActions.swift) lists the
available action IDs. A new capability needs a typed Swift implementation
and review policy. Keep arbitrary addresses, click targets, keyboard codes,
text payloads and provider calls out of the catalog. Swift owns argument
parsing, literal handling, Stop, context, target identity, consent and
dispatch. A surface label cannot grant permission to press a button.

Run `python3 script/check_language.py` for JSON structure and duplicate keys,
then `swift test --filter LanguageCatalog` on macOS and
`swift run -c release divesky-bench --language` for routing. The loader
rejects unknown actions, invalid references, duplicate normalized aliases
within a command scope and malformed templates. A failed catalog load
blocks normal command routing and dictation edits. Stop remains available.

Put one conversational example and a near miss in [conversation.tsv](../Tests/Language/conversation.tsv). Use a tab between the expected result and the input. Separate multiple steps with ` | `. In [english.json](../Tests/Language/english.json), define reusable slots and add a group. A repeated placeholder binds the same value in the input and expectation. For example, a control test can reuse the labels slot.

```json
{
  "family": "controls",
  "forms": ["activate the field named {labels}"],
  "expect": ["press the field named {labels}"]
}
```

The benchmark expands these cases only during evaluation. It checks full URLs, literal text and ordered actions. The original multilingual TSV uses display labels, so it checks text length and host only. Run both checks from the repository root.

```sh
swift test
swift run -c release divesky-bench --language
```

## Boundaries

English has the widest coverage. Russian and Polish cover a subset. Word order matters in ordered rules. The navigation classifier can miss unfamiliar words or confuse phrases with the same concepts. Ask for one task at a time if the intent is unclear. There is no general local reasoning about arbitrary content.

A direct sequence is limited to 12 actions. Explicit pixels are limited to 1–3,000 per event and 6,000 per command. A small scroll uses 18% of the window height, clamped to 40–240 pixels. A half scroll uses 50%, clamped to 40–1,500. Applications decide how far wheel events actually move. Browser shortcuts can vary by keyboard layout. An app may hide the relevant controls or a field's location. Review the resolved target, particularly on dynamic pages.

## English workflow checks

The examples below describe local routing. An application can decline a
request or expose too little information for DiveSky to continue.

| Request | Expected boundary |
| --- | --- |
| Open Safari then go to X and scroll down | Launch the browser, request the site and verify its web document before scrolling |
| Keep scrolling just a little farther | Reuse the recent scroll direction or ask for one |
| No, make that a hundred pixels | Change the distance without reversing direction |
| Search Reddit for quiet keyboards | Verify the destination and focus a site field before typing, without Return |
| Find Lake Tahoe in Maps | Open Maps and require an identified search field |
| Search Spotify for Quiet Jazz | Open Spotify and check the focus transition after its search shortcut |
| Type exactly: X and Y in the search bar | Keep the entire suffix literal in the current field |
| Literal: command mode, switch tabs | In dictation, append the words after the marker |
| Restore the opening sentence | Replace only the opening of a revised draft with its original text |
| Leave the post as a draft and switch to the next tab | Pause, retain the in-memory draft, request a tab change |

Use a separate “Command mode” turn before a new action. During dictation
only a single reversible navigation or stop can follow this marker inline.
A normal sentence starting with these words stays in the draft when the
remainder does not resolve to one of these operations. For an exact quote
start the turn with “Literal” or “Type”. A stand-alone stop can always
interrupt the session.

For Linux text diagnostics use Swift 6.2 and `swift run -c release
divesky-bench --language`. Corelibs Foundation lacks Apple's sentence
enumeration. The Linux diagnostic uses a limited punctuation rule and
cannot certify Apple sentence boundaries.
