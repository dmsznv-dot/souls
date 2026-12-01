#!/usr/bin/env python3
"""The flask's draught (assets/audio/sfx/drink.wav): two gulps and a warm chime as the heal lands.
Original and procedural, from tools/audio/generate_audio.py's primitives:

    python3 tools/audio/generate_flask.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import generate_audio as ga  # noqa: E402
from generate_audio import SR, t_axis, noise, lp, bp, exp_decay, place, write  # noqa: E402

ga.rng = np.random.default_rng(7101)


def gulp(f0: float) -> np.ndarray:
    seconds = 0.16
    t = t_axis(seconds)
    sweep = f0 * (1.0 + 0.9 * np.exp(-t / 0.03))
    tone = np.sin(2 * np.pi * np.cumsum(sweep) / SR) * exp_decay(len(t), 0.05)
    wet = bp(noise(len(t)), 300, 1400) * exp_decay(len(t), 0.03) * 0.5
    return lp(tone + wet, 1800)


def drink() -> np.ndarray:
    seconds = 1.6
    out = np.zeros(int(seconds * SR))
    place(out, gulp(140.0), 0.0, 0.8)
    place(out, gulp(120.0), 0.22, 0.7)
    t = t_axis(1.1)
    chime = sum(a * np.sin(2 * np.pi * f * t) for f, a in ((660.0, 0.5), (990.0, 0.3), (1320.0, 0.15))) * exp_decay(len(t), 0.35)
    chime[: int(0.01 * SR)] *= np.linspace(0, 1, int(0.01 * SR))
    place(out, chime, 0.45, 0.45)
    return out / (np.max(np.abs(out)) + 1e-9) * 0.8


if __name__ == "__main__":
    write("sfx/drink", drink())
