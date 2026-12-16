"""Opt-in cross-domain evaluation. No data downloads during builds or CI."""
import argparse
import collections
import gzip
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import urllib.request

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / ".build/generalization"
ANDROID = "https://huggingface.co/datasets/HarrytheOrange/parsed_AndroidControl/resolve/131de08594daf4deb1b10091d50ec4cfc576b397/parsed_android_control.jsonl"
WEB = "https://huggingface.co/datasets/McGill-NLP/WebLINX/resolve/a30ff2cbecb75f2d04fac75a2b92721c6c9e3f13/data/chat/"
SUMS = {
    "android.jsonl": "3e7ea693b20739599a01c7555c9574ef64332a2c0644ca9badf64145ea437fab",
    "test_cat.json.gz": "b9ea603cba86761d0780490867bc22ea95ff59e5702dfd765fa58b17d25e7eab",
    "test_geo.json.gz": "738fb37c35acaa5a3bfe752886b258d5cacf09cdeec7abe1c71574074011a249",
    "test_iid.json.gz": "0bbdd414f371fea6b4e6741f821bd60aeaf13ba5114456d4cb901bd0e6617ba7",
    "test_vis.json.gz": "7371eaa43dc95ff7482844afd840a98f8728df4364baf85e15688d134af07380",
    "test_web.json.gz": "10d780712da997da9ff2d15d642aa199410ebe5d30d2ea3f9ba56fb044a745db",
    "train.json.gz": "14f9fabe092a09aac0d0b866e85e8229cbfc4f8097b1639bcc7393e26dd2f27f",
    "valid.json.gz": "086adc2ee12e711893a59e47822c08cf05cbf8c021db1e7a39f6fbc8d8cef7ab",
}


def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()


def file_for(name, download):
    path = CACHE / name
    if not path.exists():
        if not download:
            raise SystemExit("Missing dataset. Review Tests/External/README.md and use --download.")
        path.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(ANDROID if name == "android.jsonl" else WEB + name, timeout=90) as response:
            data = response.read(32_000_000)
        if hashlib.sha256(data).hexdigest() != SUMS[name]:
            raise SystemExit("Unexpected download checksum for " + name)
        path.write_bytes(data)
    if hashlib.sha256(path.read_bytes()).hexdigest() != SUMS[name]:
        raise SystemExit("Unexpected checksum for " + name)
    return path


def normalize(s):
    return " ".join(s.casefold().strip(" .?!").split())


def existing_examples():
    directory = ROOT / "Tests/Language"
    for path in directory.glob("*.tsv"):
        for line in path.read_text().splitlines():
            if line and not line.startswith("#"):
                yield normalize(line.split("\t")[1])
    data = json.loads((directory / "english.json").read_text())

    def expand(form):
        match = re.search(r"\{(\w+)\}", form)
        if not match:
            yield normalize(form)
            return
        for value in data["slots"][match[1]]:
            yield from expand(form.replace(match[0], value))

    for group in data["groups"]:
        for form in group["forms"]:
            yield from expand(form)


def example(source, text, intent, target="", role="", shape=""):
    return dict(source=source, text=text, intent=intent, target=target, role=role, shape=shape)


def android(path):
    # Require a single recorded operation, ignoring wait events. Restrict
    # to steps with an explicit target and an unambiguous desktop equivalent.
    for line in path.open():
        row = json.loads(line)
        pairs = list(zip(row["step_instructions"], row["actions"], strict=True))
        uses = collections.Counter(s for s, a in pairs if a["action_type"] != "wait")
        for text, action in pairs:
            kind = action["action_type"]
            if uses[text] != 1 or len(text) > 95 or not text.isascii():
                continue
            if re.search(r"@|https?:|\\|\d{4}|password|e-?mail|passcode|address|phone|account", text, re.I):
                continue
            if kind in ("open_app", "input_text"):
                app = kind == "open_app"
                target = action.get("app_name" if app else "text", "")
                if not re.fullmatch(r"[a-zA-Z][a-zA-Z '0-9&+-]{1,39}", target):
                    continue
                match = re.search(re.escape(target), text, re.I if app else 0)
                if not match:
                    continue
                shape = (text[:match.start()] + "#" + text[match.end():]).lower().strip()
                if app and re.fullmatch(r"(?:open|launch|start) (?:the )?#(?: app| application)?[.!]?", shape):
                    yield example("android", text, "app", target, shape=shape)
                if not app and re.fullmatch(r"(?:type|enter|input) #", shape):
                    yield example("android", text, "type", target, shape=shape)
            elif kind == "click":
                match = re.fullmatch(
                    r"(?:now )?(?:click|tap|select|choose|press)(?: on)?(?: the)?"
                    r"(?: (button|tab|option|text box|link))? ([\"'])([a-z][a-z0-9 &+-]{1,36})\2"
                    r"(?: (button|tab|option|text box|link))?[.!]?", text.strip(), re.I)
                if match and not (match[1] and match[4]):
                    role = { "button": "AXButton", "tab": "AXTab", "text box": "AXTextField",
                             "option": "AXMenuItem", "link": "AXLink", "": "AXCheckBox" }[(match[1] or match[4] or "").lower()]
                    shape = text.strip().lower()
                    yield example("android", text, "control", match[3], role,
                                  shape[:match.start(3)] + "#" + shape[match.end(3):])
            elif kind == "navigate_back" and re.fullmatch(
                    r"(?:go|get|navigate|move) back(?: to (?:the )?(?:previous|last) (?:screen|page)(?: of the app)?)?[.!]?",
                    text.strip(), re.I):
                yield example("android", text, "back", shape=normalize(text))
            elif kind == "scroll":
                match = re.fullmatch(r"scroll (up|down)(?: on the screen)?[.!]?", text.strip(), re.I)
                if match and match[1].lower() == action.get("direction"):
                    yield example("android", text, match[1].lower(), shape=normalize(text))


# Hand-adjudicated routing policy for a small slice of browser dialogue.
# Context-dependent, compound and informational requests must not run directly.
WEB_ABSTAIN = set("""
26bde3f357 1ae26d003d 6efbdb0840 a7ea93bbb3 598691608f 6d785526e2 527efd4f59
8f0f0f1ebc 43e4028add ba3b1e68a9 03fe376577 adfc46946d 30f618e928 39561572fc
f4242669c6 ac17f20670 5bcd05d122 b18e01d51d 45f8928740 c44559ea4c d03c37b29e
628ed01b39 cd9fbf8e8f d5d758842c fa73a49842 84d5c0dbe0 fe38d1d7cb f418ce3b92
40e6a5ad84 532e33edf1 5578693cb1 3e5769a5c4 666168c897 777cbd3b80
""".split())


def web(path):
    with gzip.open(path, "rt") as lines:
        for line in lines:
            for text in re.split(r"\[-?\d+:\d+\] ", json.loads(line)["utterances"] or "")[1:]:
                text = text.strip(" ;\n")
                key = digest(text)[:10]
                if key in WEB_ABSTAIN:
                    yield example("web", text, "abstain", shape=key)
                elif key in ("33720ff38c", "0fe90a9323"):
                    yield example("web", text, "back" if key == "33720ff38c" else "down", shape=key)


def cases(args):
    known = set(existing_examples())
    seen = set()
    for name in SUMS:
        if name != "android.jsonl" and not args.web:
            continue
        path = file_for(name, args.download)
        for e in (android(path) if name == "android.jsonl" else web(path)):
            key = normalize(e["text"])
            if key in known or key in seen:
                continue
            seen.add(key)
            # All examples mentioning a particular slot value stay together.
            # Browser policy examples are a separate manual diagnostic.
            group = e["source"] + "/" + normalize(e["target"] or e["text"])
            split = "web" if e["source"] == "web" else ("dev" if int(digest(group), 16) % 4 == 0 else "test")
            if split == args.split:
                yield e


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--split", choices=["dev", "test", "web"], default="dev")
    parser.add_argument("--download", action="store_true")
    parser.add_argument("--core", type=Path, default=ROOT / "Sources/DiveSkyCore")
    parser.add_argument("--count", action="store_true")
    args = parser.parse_args()
    args.web = args.split == "web"
    inputs = list(cases(args))
    if args.count:
        print(args.split, collections.Counter(e["intent"] for e in inputs))
        return
    with tempfile.TemporaryDirectory() as tmp:
        exe = Path(tmp) / "evaluate"
        subprocess.run(["swiftc", "-O", *sorted(args.core.glob("*.swift")),
                        ROOT / "Tests/External/main.swift", "-o", exe], check=True)
        # Send only filtered examples to an offline, text-only child process.
        subprocess.run([exe, *(["--diagnose"] if args.split == "dev" else [])], check=True,
                       input="".join(json.dumps(e) + "\n" for e in inputs), text=True)


if __name__ == "__main__":
    main()
