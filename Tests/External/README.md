# English transfer check

The purpose of this evaluation is to catch mistakes that synthetic examples miss. It runs only the Swift text router against instructions collected by other research teams. It does not start DiveSky, click controls, use a microphone or contact a planner.

## Data and scope

- [Google Research AndroidControl](https://github.com/google-research/google-research/tree/master/android_control) pairs human instructions with device actions. This check uses the [parsed JSONL mirror](https://huggingface.co/datasets/HarrytheOrange/parsed_AndroidControl/tree/131de08594daf4deb1b10091d50ec4cfc576b397). See the [original research](https://research.google/pubs/on-the-effects-of-data-scale-on-ui-control-agents/).
- The separate [WebLINX](https://mcgill-nlp.github.io/weblinx/) diagnostic reads browser dialogue from the [McGill-NLP dataset](https://huggingface.co/datasets/McGill-NLP/WebLINX/tree/a30ff2cbecb75f2d04fac75a2b92721c6c9e3f13). The data carries a [CC BY-NC-SA 4.0 licence](https://creativecommons.org/licenses/by-nc-sa/4.0/). Use this optional diagnostic only for permitted research. It contains 34 manually reviewed requests where an automatic action would lack sufficient context, plus one explicit navigation request.

No source data ships with the app or the repository. Review the respective dataset terms before downloading. The files include unrelated tasks and may contain sensitive text. Keep the local cache private. The evaluator selects a subset in memory, passes it through standard input and prints aggregate counts. Development diagnostics replace targets with a placeholder.

## Reproduce

Use Python 3.10+ and the Swift toolchain in the repository root. Downloading is explicit. The first command retrieves about 15 MB, verifies its SHA-256 digest and caches it in the ignored `.build/generalization` directory. The optional web check downloads about 25 MB more. Subsequent runs can omit `--download`.

```sh
python3 Tests/External/evaluate.py --split dev --download
python3 Tests/External/evaluate.py --split test
python3 Tests/External/evaluate.py --split web --download
```

To compare with the released router using the same evaluator and examples, use a separate source export.

```sh
base=$(mktemp -d)
git archive v0.2.0 Sources/DiveSkyCore | tar -xf - -C "$base"
python3 Tests/External/evaluate.py --split test --core "$base/Sources/DiveSkyCore"
```

## Method

The selection and scoring code was committed in `b1026f0` before adapting the router. It keeps short single-operation instructions with a clear desktop analogue. Application names and typed arguments must occur in the recorded action. Control names are taken from quoted labels. The evaluator maps role words to synthetic Accessibility controls and introduces a competing link for buttons, tabs and fields. Some mobile actions, including swipe gestures, have no reliable desktop equivalent. They are excluded. Remaining scroll requests must agree with the recorded direction.

We remove repeated normalized inputs and overlaps with the existing TSV and JSON language fixtures. SHA-256 of the normalized target, or of the text when there is no target, determines the development and test split. Cases with the same target stay together. The split holds out slot values, not speakers, application categories or all phrase structures. Multiple requests can share a template. Test data has now been scored, so future tuning on it should be reported as regression work.

## First comparison

| Held-out intent | Cases | v0.2.0 correct | Candidate 8ad86b4 correct | Wrong direct | No direct action |
| --- | ---: | ---: | ---: | ---: | ---: |
| Launch application | 684 | 27 | 678 | 6 | 0 |
| Resolve control | 190 | 37 | 188 | 2 | 0 |
| Type literal text | 163 | 138 | 138 | 1 | 24 |
| Navigate back | 7 | 1 | 7 | 0 | 0 |
| Scroll up or down | 4 | 2 | 2 | 0 | 2 |
| **Total** | **1,048** | **205** | **1,013** | **9** | **26** |

The test set contains 43 distinct forms after replacing target values. Its 96.7% result mostly reflects handling explicit application names and quoted control labels. The separate development set went from 65/390 to 380/390. The small browser diagnostic went from 34/35 to 35/35 after fixing destination handling. The browser cases were inspected during development.

A wrong direct action here means a mismatched router output. No actual action was dispatched. An abstention can be appropriate, for example when a bare “enter” request might refer to a mode or to text. The check cannot measure live speech, keyboard focus, installed app availability, real page layouts or end-to-end success. See [the practice exercise](../../CONTRIBUTING.md#practice-without-an-account) for a separate interaction check.

## Broader diagnostic

After the AndroidControl download, run `python3 -B Tests/External/transfer.py`.
This second filter excludes the original selection and local language fixtures.
It includes unquoted controls whose original action has coordinates only.
For those cases, `tapFamily` checks the operation family only. It cannot
establish which element would be clicked. Keep its score separate from the
exact target check. Its examples are development diagnostics once examined.
