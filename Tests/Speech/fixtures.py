"""Generate reproducible local audio without recording the microphone."""
from pathlib import Path
import array
import math
import random
import subprocess
import wave

base = Path(__file__).resolve().parents[2] / ".build" / "speech"
base.mkdir(parents=True, exist_ok=True)
phrases = Path(__file__).with_name("commands.txt").read_text().splitlines()
with (base / "reference.tsv").open("w") as manifest:
    for voice, rate in [("Samantha", 185), ("Daniel", 155), ("Aman", 210)]:
        for index, phrase in enumerate(phrases):
            key = f"{voice}-{index:02}"
            clean = base / f"{key}.wav"
            subprocess.run(["say", "-v", voice, "-r", str(rate), "-o", str(clean),
                            "--data-format=LEI16@16000", phrase], check=True)
            with wave.open(str(clean), "rb") as src:
                assert src.getnchannels() == 1 and src.getsampwidth() == 2
                signal = array.array("h", src.readframes(src.getnframes()))
                params = src.getparams()
            rng = random.Random(key)
            sigma = math.sqrt(sum(x ** 2 for x in signal) / len(signal)) / (10 ** (15 / 20))
            noisy = array.array("h", (max(-32768, min(32767, round(x + rng.gauss(0, sigma)))) for x in signal))
            with wave.open(str(base / f"{key}-noise.wav"), "wb") as dst:
                dst.setparams(params)
                dst.writeframes(noisy.tobytes())
            print(key, phrase, sep="\t", file=manifest)
            print(key + "-noise", phrase, sep="\t", file=manifest)
