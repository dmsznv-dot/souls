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
        # Anxiety is worn out: a drained, breathy voice with a creak at the ends of syllables, the
        # pitch sinking. Even its alarm comes out tired.
        # Nervous: a little higher and quicker, wavering.
        "nervous": dict(f0=(172, 200), glide=(0.98, 1.08), seconds=(0.1, 0.13), breath=0.5, creak=0.12,
                        jitter=0.02, tremor=0.022, tract=0.9, attack=0.16),
        # Calm: flat and weary, low, long breathy syllables that sag.
        "calm": dict(f0=(148, 166), glide=(0.86, 0.94), seconds=(0.13, 0.17), breath=0.58, creak=0.16,
                     jitter=0.014, tremor=0.01, tract=0.9, attack=0.3),
        # Panic: the one raised voice, cracking, but short of breath rather than shrill.
        "panic": dict(f0=(200, 236), glide=(1.02, 1.16), seconds=(0.07, 0.1), breath=0.42, creak=0.2,
                      jitter=0.03, tremor=0.04, tract=0.88, attack=0.08),
        # Resigned: giving up: lowest, slowest, every syllable falling away into breath.
        "resigned": dict(f0=(132, 150), glide=(0.78, 0.86), seconds=(0.15, 0.2), breath=0.65, creak=0.2,
                         jitter=0.012, tremor=0.008, tract=0.92, attack=0.34),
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
