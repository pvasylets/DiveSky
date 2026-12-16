# English speech diagnostics

Run from the repository root on Apple silicon with macOS 26+ and Xcode 26+.
All audio stays in the ignored `.build` directory. These tests never open a
microphone or dispatch events. The first run may install Apple's English
speech assets. The audio fixtures require the Samantha, Daniel and Aman
system voices. If a voice is missing, install it in System Settings before
running the generator. Do not redistribute system voice recordings.

## Synthetic commands

```sh
python3 Tests/Speech/fixtures.py
DIVESKY_REPLAY=1 swift test --filter replayEnglishAudio
DIVESKY_REPLAY=1 DIVESKY_STREAM=1 swift test --filter replayEnglishAudio
DIVESKY_TIME_SPEECH=1 swift test --filter timeEnglishStreaming
DIVESKY_TIME_SPEECH=1 DIVESKY_TIME_NOISE=1 swift test --filter timeEnglishStreaming
python3 Tests/Speech/score.py apple.tsv stream.tsv
swiftc Sources/DiveSkyCore/*.swift Tests/Speech/main.swift -o .build/speech/commands
.build/speech/commands .build/speech/reference.tsv .build/speech/stream.tsv .build/speech/timing.tsv
```

Each voice reads 36 requests. Each has a second version with deterministic
white noise at 15 dB SNR. The audio replay includes recognition and the
stream adapter. The wall-clock run sends quiet audio in 32 ms blocks and
reports the first transcript, end decision, final transcript, early cut and
text. The first time is relative to the beginning of the file. The next two
times are relative to the last above-threshold buffer. Keep missing
transcripts in the denominator. The WER report normalizes casing, four
split product names, apostrophes and punctuation. It retains number formatting
differences. The command check scores 32 operations per voice, including
two draft edits. The four remaining lines are prose. It measures the
requested operation and its parameters before execution, with the prior
scroll direction supplied for follow-ups. A correct transcript can still
lead to a routing error.

## Human read speech

This optional diagnostic downloads a checksum-pinned [LibriSpeech sample](https://huggingface.co/datasets/hf-internal-testing/librispeech_asr_dummy)
and generates the same noise condition. See [OpenSLR](https://www.openslr.org/12/)
for attribution and licensing. A separate file concatenates whole clips with
short gaps to test more than five minutes of continuous decoder input.
These recordings are read prose, so they cannot measure the success of
spontaneous desktop commands.

```sh
uv run --python 3.12 --with pyarrow --with soundfile --with 'numpy<3' python Tests/Speech/read_speech.py
DIVESKY_READ_SPEECH=1 DIVESKY_REPLAY=1 swift test --filter replayEnglishAudio
python3 Tests/Speech/score.py --read apple.tsv
DIVESKY_LONG_SPEECH=1 DIVESKY_REPLAY=1 swift test --filter replayEnglishAudio
python3 Tests/Speech/score.py --long apple.tsv
```

## Timing and reliability

```sh
DIVESKY_TIME_UI=1 swift test --filter timeThinkingAndInterruption
DIVESKY_TEXT_MODEL=qwen3-vl:2b DIVESKY_TIME_MODEL=1 swift test --filter timeLocalPlanning
DIVESKY_SOAK=1 swift test --filter isolatedConsoleSoak
```

The first test draws the indicator offscreen at two widths with motion
enabled and suppressed. It measures handler cancellation, a suspended
request, a pending review and an in-flight batch. It cannot measure physical
keyboard delay or the time a frame reaches the display. The model check
requires an installed local Ollama model and times 20 complete proposals
after the initial request. The two-hour check runs an isolated console
with no target. Report live app trials separately.

## Portable activity diagnostic

After generating the read speech fixtures, run from the repository root.

```sh
swiftc Sources/DiveSkyCore/*.swift Tests/Speech/VAD/main.swift -o .build/vad
python3 Tests/Speech/VAD/power.py | .build/vad
```

This replays 32 ms powers on a virtual clock with no partial transcript.
A cut means the detector closed before the last clean block above 0.000064
mean square. This proxy includes pauses inside long readings and can include
non-speech sounds. Report command and dictation modes separately. The p95
covers completed endpoints only. This cannot measure WER or real-time latency.

On the feature branch the diagnostics workflow runs on changes to speech
fixtures, VoiceTurn or the workflow. To opt in to a two-hour isolated run on
such a push, start the head commit subject with `Run isolated console soak`.
