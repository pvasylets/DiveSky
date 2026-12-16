"""Reject duplicate JSON keys and misspelled fields before Swift decoding."""
import json
from pathlib import Path

folder = Path(__file__).resolve().parents[1] / "Sources/DiveSkyCore/Language"


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate key {key!r}")
        result[key] = value
    return result


def fields(obj, names):
    unknown = set(obj).difference(names.split())
    if unknown:
        raise ValueError(f"unknown fields {sorted(unknown)}")


for path in sorted(folder.glob("*.json")):
    try:
        data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
        if path.stem == "patterns":
            fields(data, "groups rules")
            for rule in data["rules"]:
                fields(rule, "action slots")
        elif path.stem == "surfaces":
            for surface in data.values():
                fields(surface, "labels phrases destinations")
        elif path.stem == "phrases":
            fields(data, "common scoped shortcuts surfacePhrases")
        elif path.stem == "speech":
            fields(data, "shared hints repairs")
        elif path.stem == "navigation":
            fields(data, "features replies")
        elif path.stem != "dictation":
            raise ValueError("unregistered language file")
    except (ValueError, KeyError, TypeError) as error:
        raise SystemExit(f"{path.name}: {error}") from error
    print(f"Checked {path.name}")
