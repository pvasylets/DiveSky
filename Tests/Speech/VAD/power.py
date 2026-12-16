"""Feed 32 ms powers only. No audio leaves the checkout."""
from array import array
from pathlib import Path
import sys
import wave


def samples(path):
    with wave.open(str(path), "rb") as wav:
        assert wav.getparams()[:3] == (1, 2, 16000)
        data = array("h", wav.readframes(wav.getnframes()))
        if sys.byteorder == "big":
            data.byteswap()
        return data


def power(block):
    return sum(x*x for x in block) / (len(block) * 32768**2)


folder = Path(".build/read-speech")
paths = sorted(folder.glob("Read-??.wav"))
assert len(paths) == 73
for path in paths:
    clean = samples(path)
    noisy = samples(path.with_name(path.stem + "-noise.wav"))
    assert len(clean) == len(noisy) and len(clean) >= 512
    # Continue the known noise beyond EOF rather than appending silence.
    tail = [a-b for a, b in zip(noisy[:512], clean[:512])]
    for label, signal, end in [("quiet", clean, [0]*512), ("15dB", noisy, tail)]:
        blocks = [power(signal[i:i+512]) for i in range(0, len(signal), 512)]
        # Reference is the final clean block above the fixed -42 dBFS floor.
        last = max(i+1 for i in range(0, len(clean), 512) if power(clean[i:i+512]) >= 0.000064)
        print(label, (last-1)//512+1, *blocks, *([power(end)] * 80))
