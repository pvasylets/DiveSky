"""Separate, broader AndroidControl stress set. No source text is logged.

The source records tap coordinates, not accessible labels. Evaluate taps at
the operation-family level only. For input, compare the entire recorded value.
Do not pool this diagnostic with the original exact test.
"""
import collections
import json
import re
import subprocess
import tempfile
from pathlib import Path
import evaluate


def transfer():
    path = evaluate.file_for("android.jsonl", False)
    seen = set(evaluate.existing_examples())
    seen.update(evaluate.normalize(e["text"]) for e in evaluate.android(path))
    for line in path.open():
        row = json.loads(line)
        pairs = list(zip(row["step_instructions"], row["actions"], strict=True))
        uses = collections.Counter(text for text, action in pairs if action["action_type"] != "wait")
        for text, action in pairs:
            key = evaluate.normalize(text)
            if key in seen or uses[text] != 1 or len(text) > 95 or not text.isascii():
                continue
            if re.search(r"@|https?:|\\|\d{4}|password|e-?mail|passcode|address|phone|account|credential", text, re.I):
                continue
            kind = action["action_type"]
            target = ""
            if kind == "click":
                if not re.fullmatch(r"(?:now )?(?:click|tap|press|choose|select)(?: on)? (?:the )?[a-z][a-z0-9 &+'-]{1,42}", key):
                    continue
                if re.search(r"\b(?:and|or|then|above|under|below|next to|left|right|first|last|second|bottom|top|corner|side|screen|keyboard|digit|icon)\b", key):
                    continue
                intent = "tapFamily"
                shape = re.sub(r"^((?:now )?\w+(?: on)?(?: the)?) .+", r"\1 #", key)
            elif kind in ("input_text", "open_app"):
                target = action.get("text" if kind == "input_text" else "app_name", "")
                if not re.fullmatch(r"[a-zA-Z][a-zA-Z 0-9&+'-]{1,46}", target) or target not in text:
                    continue
                shape = text.replace(target, "#").lower().strip()
                if kind == "open_app":
                    if not re.fullmatch(r"(?:open|launch|start|go to|switch to) (?:the )?#(?: app| application)?[.!]?", shape):
                        continue
                    intent = "app"
                elif re.fullmatch(r"(?:search for|look up) #", shape):
                    intent = "siteSearch"
                elif re.fullmatch(r"""(?:type|enter|input)(?: in)? ["']?#["']?(?: (?:in|into) (?:the )?(?:text|search) (?:bar|box|field))?\.?""", shape):
                    intent = "type"
                else:
                    continue
            else:
                continue
            seen.add(key)
            yield evaluate.example("transfer", text, intent, target, shape=shape)


def main():
    groups = collections.defaultdict(list)
    for example in transfer():
        groups[example["intent"]].append(example)
    print("New requests by family", {k: len(v) for k, v in groups.items()}, flush=True)
    with tempfile.TemporaryDirectory() as tmp:
        exe = Path(tmp) / "transfer"
        subprocess.run(["swiftc", "-O", *sorted((evaluate.ROOT / "Sources/DiveSkyCore").glob("*.swift")),
                        evaluate.ROOT / "Tests/External/main.swift", "-o", exe], check=True)
        subprocess.run([exe], check=True, text=True,
                       input="".join(json.dumps(e) + "\n" for batch in groups.values() for e in batch))


if __name__ == "__main__":
    main()
