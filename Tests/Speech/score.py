"""Score normalized word errors, retaining stutters and missing clips."""
from pathlib import Path
import re
import sys

long_form = "--long" in sys.argv
human = "--read" in sys.argv or long_form
if human:
    sys.argv.remove("--long" if long_form else "--read")
folder = Path(__file__).resolve().parents[2] / ".build" / ("long-speech" if long_form else "read-speech" if human else "speech")


def words(text):
    text = text.lower().replace("’", "'")
    for name in ("git hub", "linked in", "text edit", "you tube"):
        text = text.replace(name, name.replace(" ", ""))
    return re.findall(r"[a-z0-9]+(?:'[a-z]+)?", text)


def distance(a, b):
    row = list(range(len(b) + 1))
    for i, word in enumerate(a, 1):
        next_row = [i]
        for j, other in enumerate(b, 1):
            next_row.append(min(row[j] + 1, next_row[-1] + 1, row[j-1] + (word != other)))
        row = next_row
    return row[-1]


def read(path):
    result = {}
    for line in path.read_text().splitlines():
        key, value, *_ = line.split("\t")
        assert key not in result
        result[key] = words(value)
    return result


reference = read(folder / "reference.tsv")
assert reference
for path in sys.argv[1:] or ["apple.tsv"]:
    observed = read(folder / path)
    for noise in ([False] if long_form else [False, True]):
        for label, lower, upper in [("all", 0, 100), ("names", 0, 14), ("commands", 0, 30), ("dictation", 30, 100)]:
            if human and label != "all":
                continue
            keys = [k for k in reference if k.endswith("-noise") == noise and lower <= int(k.split("-")[1]) < upper]
            errors = [distance(reference[k], observed.get(k, [])) for k in keys]
            total = sum(len(reference[k]) for k in keys)
            print(path, "15dB" if noise else "quiet", label, f"WER {sum(errors)/total:.2%}",
                  f"exact {errors.count(0)}/{len(keys)}", "missing", sum(k not in observed for k in keys))
