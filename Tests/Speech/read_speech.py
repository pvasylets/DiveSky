"""Opt-in LibriSpeech read-aloud diagnostic. Keep audio in .build."""
import hashlib
from pathlib import Path
import urllib.request
import numpy as np
import pyarrow.parquet as pq
import soundfile as sf
from io import BytesIO

folder = Path(__file__).resolve().parents[2] / ".build" / "read-speech"
folder.mkdir(parents=True, exist_ok=True)
path = folder / "sample.parquet"
url = ("https://huggingface.co/datasets/hf-internal-testing/librispeech_asr_dummy/"
       "resolve/5be91486e11a2d616f4ec5db8d3fd248585ac07a/clean/validation-00000-of-00001.parquet")
if not path.exists():
    with urllib.request.urlopen(url, timeout=120) as response:
        path.write_bytes(response.read(12_000_000))
if hashlib.sha256(path.read_bytes()).hexdigest() != "4e69a06fa5edc90921e5e7e39a7084881f8b3ed9c805c574f4f39c6fde27c603":
    raise SystemExit("Unexpected sample checksum")
rows = pq.read_table(path).to_pylist()
seconds = 0
paragraphs = []
spoken = []
with (folder / "reference.tsv").open("w") as manifest:
    for i, row in enumerate(rows):
        audio, rate = sf.read(BytesIO(row["audio"]["bytes"]))
        assert rate == 16000
        if seconds < 300:
            spoken.extend([audio, np.zeros(3200)])
            paragraphs.append(row["text"])
        seconds += len(audio) / rate
        sigma = np.sqrt(np.mean(audio**2)) / (10**(15 / 20))
        noise = np.random.default_rng(i).normal(0, sigma, size=audio.shape)
        for suffix, data in [("", audio), ("-noise", audio + noise)]:
            key = f"Read-{i:02}" + suffix
            sf.write(folder / (key + ".wav"), data, rate)
            print(key, row["text"], sep="\t", file=manifest)
print(len(rows), "recordings", round(seconds), "s before noise augmentation")

long_form = folder.parent / "long-speech"
long_form.mkdir(exist_ok=True)
joined = np.concatenate(spoken)
sf.write(long_form / "Read-00.wav", joined, 16000)
(long_form / "reference.tsv").write_text("Read-00\t" + " ".join(paragraphs) + "\n")
print("Long recording", len(joined) / 16000, "seconds")
