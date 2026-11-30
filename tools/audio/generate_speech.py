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
        # Irritated: a sentence that ends in "!": clipped, rasping, the pitch kicking up at the end.
        "irritated": dict(f0=(178, 215), glide=(1.06, 1.22), seconds=(0.07, 0.1), breath=0.3, creak=0.3,
                          jitter=0.03, tremor=0.03, tract=0.86, attack=0.03),
        # Accent: the stressed word, ground out low and hard, each syllable dropping.
        "accent": dict(f0=(118, 148), glide=(0.74, 0.88), seconds=(0.12, 0.16), breath=0.2, creak=0.42,
                       jitter=0.022, tremor=0.02, tract=0.84, attack=0.02),
        # Resigned: giving up: lowest, slowest, every syllable falling away into breath.
        "resigned": dict(f0=(132, 150), glide=(0.78, 0.86), seconds=(0.15, 0.2), breath=0.65, creak=0.2,
                         jitter=0.012, tremor=0.008, tract=0.92, attack=0.34),
    },
    "apathy": {
        # Apathy: the slowest of them, low and thick, long syllables sagging into breath and fry,
        # as if every word costs too much.
        "weary": dict(f0=(92, 108), glide=(0.8, 0.9), seconds=(0.18, 0.24), breath=0.62, creak=0.26,
                      jitter=0.01, tremor=0.005, tract=1.06, attack=0.42),
        # Drawl: the drawn-out word, lower still and longer, falling all the way.
        "drawl": dict(f0=(80, 94), glide=(0.7, 0.8), seconds=(0.28, 0.36), breath=0.7, creak=0.3,
                      jitter=0.008, tremor=0.004, tract=1.1, attack=0.5),
    },
}


def sting() -> np.ndarray:
    """The jolt under a stressed word: a low thump that drops in pitch, a dry crack of noise on
    its front, and a short rumble after."""
    sr = ga.SR
    n = int(sr * 0.55)
    t = np.arange(n) / sr
    pitch = 62.0 * np.exp(-t * 2.2) + 34.0
    phase = 2 * np.pi * np.cumsum(pitch) / sr
    thump = np.sin(phase) * np.exp(-t * 7.5)
    crack = rng.standard_normal(n) * np.exp(-t * 60.0)
    crack = np.convolve(crack, np.ones(6) / 6, mode="same")
    rumble = np.convolve(rng.standard_normal(n), np.ones(160) / 160, mode="same") * np.exp(-t * 5.0) * 6.0
    x = thump * 0.9 + crack * 0.35 + rumble * 0.4
    x = np.tanh(x * 1.6)
    return x / np.max(np.abs(x)) * 0.9


def sink() -> np.ndarray:
    """The sigh under a drawn-out word: a low hum sliding down an octave, breath over it, slowly
    swelling and dying away, like something settling into the ground."""
    sr = ga.SR
    n = int(sr * 1.6)
    t = np.arange(n) / sr
    pitch = 110.0 * np.exp(-t * 0.45)
    phase = 2 * np.pi * np.cumsum(pitch) / sr
    hum = np.sin(phase) + 0.35 * np.sin(phase * 2.0) + 0.15 * np.sin(phase * 3.0)
    breath = np.convolve(rng.standard_normal(n), np.ones(40) / 40, mode="same") * 2.2
    swell = np.minimum(t / 0.35, 1.0) * np.exp(-np.maximum(t - 0.35, 0.0) * 1.9)
    x = (hum * 0.7 + breath * 0.3) * swell
    return x / np.max(np.abs(x)) * 0.75


def main() -> None:
    for speaker, emotions in VOICES.items():
        for emotion, s in emotions.items():
            for take in range(1, TAKES + 1):
                x = syllable(r(*s["f0"]), r(*s["glide"]), r(*s["seconds"]), breath=s["breath"], creak=s["creak"],
                             jitter=s["jitter"], tremor=s["tremor"], tract=s["tract"], attack=s["attack"])
                ga.write("speech/%s/%s_%02d" % (speaker, emotion, take), x)
    ga.write("speech/anxiety/sting", sting())
    ga.write("speech/apathy/sink", sink())
    print("speech blips written")


if __name__ == "__main__":
    main()
