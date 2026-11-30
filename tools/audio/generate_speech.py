#!/usr/bin/env python3
"""Speech blips: each speaker's "voice" as short synthesized syllables, one set per emotion
(docs/story.md, "Voices"). Like Celeste's dialogue, no words are spoken: as a line of text is
revealed, a syllable plays every few letters, drawn from the speaker's set for the emotion of
that line. The same speaker sounds different by emotion: pitch, its glide, the syllable's
length, breath and roughness.

Writes assets/audio/speech/<speaker>/<emotion>_<nn>.wav (mono, 16 bit).

    python3 tools/audio/generate_speech.py
"""
from __future__ import annotations

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import generate_audio as ga  # noqa: E402
import generate_voices as gv  # noqa: E402

rng = np.random.default_rng(9104)
TAKES = 12
VOWEL_SET = ["a", "o", "u", "e", "i", "@"]


def r(a: float, b: float) -> float:
    return float(rng.uniform(a, b))


def syllable(f0: float, glide: float, seconds: float, *, breath: float, creak: float, jitter: float,
             tremor: float, tract: float, attack: float) -> np.ndarray:
    """One blip: a voiced vowel (sometimes sliding into another) with a soft or sharp onset."""
    a, b = rng.choice(VOWEL_SET, 2)
    x = gv.voice(seconds, [(0, f0), (1, f0 * glide)], [(0, str(a)), (1, str(b))], tract=tract, breath=breath,
                 creak=creak, jitter=jitter, shimmer=0.05, tremor=tremor,
                 amp=[(0, 0), (attack, 1), (0.6, 0.85), (1, 0)])
    return gv.trim_and_finish(x, -5.0)


## speaker -> emotion -> settings
VOICES = {
    "hero": {
        # Calm, at peace: low and soft, long syllables that settle downward, much breath.
        "calm": dict(f0=(118, 138), glide=(0.86, 0.95), seconds=(0.12, 0.16), breath=0.45, creak=0.0,
                     jitter=0.006, tremor=0.0, tract=1.0, attack=0.3),
        # Tense: higher, shorter, rising at the end.
        "tense": dict(f0=(150, 175), glide=(1.02, 1.12), seconds=(0.08, 0.11), breath=0.25, creak=0.05,
                      jitter=0.012, tremor=0.01, tract=1.0, attack=0.12),
    },
    "anxiety": {
        # Anxious: thin and quick, shaking, every syllable climbing.
        "nervous": dict(f0=(205, 245), glide=(1.05, 1.2), seconds=(0.06, 0.09), breath=0.3, creak=0.1,
                        jitter=0.025, tremor=0.035, tract=0.88, attack=0.08),
        "calm": dict(f0=(180, 200), glide=(0.95, 1.02), seconds=(0.09, 0.12), breath=0.35, creak=0.05,
                     jitter=0.015, tremor=0.015, tract=0.88, attack=0.2),
        # Panic: higher still, clipped, the voice cracking (more creak and shake), sharp onsets.
        "panic": dict(f0=(240, 290), glide=(1.08, 1.28), seconds=(0.05, 0.075), breath=0.2, creak=0.18,
                      jitter=0.035, tremor=0.05, tract=0.86, attack=0.05),
        # Resigned: giving up: lower, slow, every syllable sinking, breathy.
        "resigned": dict(f0=(160, 178), glide=(0.82, 0.9), seconds=(0.12, 0.16), breath=0.5, creak=0.08,
                         jitter=0.012, tremor=0.01, tract=0.9, attack=0.3),
    },
}


def main() -> None:
    for speaker, emotions in VOICES.items():
        for emotion, s in emotions.items():
            for take in range(1, TAKES + 1):
                x = syllable(r(*s["f0"]), r(*s["glide"]), r(*s["seconds"]), breath=s["breath"], creak=s["creak"],
                             jitter=s["jitter"], tremor=s["tremor"], tract=s["tract"], attack=s["attack"])
                ga.write("speech/%s/%s_%02d" % (speaker, emotion, take), x)
    print("speech blips written")


if __name__ == "__main__":
    main()
