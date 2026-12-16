"""Report complete synthetic trials only. Missing partials rank last."""
from pathlib import Path
from math import ceil, inf, isfinite

folder = Path(__file__).resolve().parents[2] / ".build/speech"
keys = {row.split("\t")[0] for row in (folder / "reference.tsv").read_text().splitlines()}
for noise in (False, True):
    path = folder / ("timing-noise.tsv" if noise else "timing.tsv")
    rows = [line.split("\t", 5) for line in path.read_text().splitlines()]
    expected = {key for key in keys if key.endswith("-noise") == noise}
    if len(rows) != 108 or {row[0] for row in rows} != expected or len(expected) != 108:
        raise ValueError(f"Incomplete or duplicated trial in {path.name}")
    print(path.name, len(rows), "clips,", sum(row[4] == "true" for row in rows), "early cuts,",
          sum(not row[5].strip() for row in rows), "empty transcripts")
    for i, label in enumerate(("partial", "endpoint", "final"), 1):
        values = [float(row[i]) for row in rows]
        ordered = sorted(v if isfinite(v) and v >= 0 else inf for v in values)
        print(label, "missing", ordered.count(inf), "p95 ms", ordered[ceil(.95 * len(rows)) - 1])
