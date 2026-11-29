#!/usr/bin/env python3
"""Wordless voices for the foes (docs/npc-voices.md): breath, moans, growls, sobs and cries,
synthesized like the rest of the project's audio (no recordings, no third-party samples).

A voice is a glottal source (a pulse train with jitter, shimmer and optional creak: a
subharmonic that gives the husk's rasp and the brute's growl) plus aspiration noise, passed
through a bank of formant resonators whose frequencies glide between vowels over the sound.
Each family has its own vocal tract (formants scaled: a larger body sounds lower and darker),
pitch range, breathiness and roughness, so a family sounds like one creature in every state.

    python3 tools/audio/generate_voices.py            # everything
    python3 tools/audio/generate_voices.py husk brute # some families
    python3 tools/audio/generate_voices.py watchman hooker # just the role-specific takes

Files: assets/audio/voices/<family>/<cue>_<nn>.wav, mono 16-bit 44.1 kHz, dry (the game
places and reverberates them), the lead silence trimmed to a few milliseconds.
"""
from __future__ import annotations

import os
import sys

import numpy as np
from scipy.signal import lfilter

sys.path.insert(0, os.path.dirname(__file__))
import generate_audio as ga  # noqa: E402
from generate_audio import SR, ROOT, lp, hp, bp, noise, bone_clicks  # noqa: E402

rng = np.random.default_rng(7301)
ga.rng = np.random.default_rng(7302)

# Vowel formants (Hz) for an adult male tract: F1, F2, F3, F4.
VOWELS = {
    "a": (730, 1090, 2440, 3400), "o": (570, 840, 2410, 3300), "u": (300, 870, 2240, 3200),
    "e": (530, 1840, 2480, 3500), "@": (500, 1500, 2500, 3400), "m": (260, 1000, 2300, 3200),
    "i": (300, 2200, 3000, 3700), "h": (650, 1300, 2500, 3500),
}
GAINS = (1.0, 0.55, 0.32, 0.18)


def _resonate(x: np.ndarray, freqs: np.ndarray, bandwidth: float) -> np.ndarray:
    """A two-pole resonator whose centre follows freqs (per 256-sample block)."""
    out = np.zeros_like(x)
    zi = np.zeros(2)
    block = 256
    for start in range(0, len(x), block):
        f = float(freqs[min(start, len(freqs) - 1)])
        r = np.exp(-np.pi * bandwidth / SR)
        a = [1.0, -2.0 * r * np.cos(2.0 * np.pi * f / SR), r * r]
        b = [1.0 - r]
        out[start:start + block], zi = lfilter(b, a, x[start:start + block], zi=zi)
    return out


def _track(points: list, length: int) -> np.ndarray:
    """Piecewise-linear curve over the sound: [(0..1, value), ...]."""
    xs = np.array([p[0] for p in points]) * (length - 1)
    ys = np.array([p[1] for p in points], dtype=float)
    return np.interp(np.arange(length), xs, ys)


def voice(seconds: float, pitch: list, vowels: list, *, tract: float = 1.0, breath: float = 0.25,
          creak: float = 0.0, jitter: float = 0.01, shimmer: float = 0.08, tremor: float = 0.0,
          amp: list | None = None, voiced: list | None = None) -> np.ndarray:
    """pitch: [(t, Hz)], vowels: [(t, vowel)], amp / voiced: [(t, 0..1)] envelopes."""
    length = int(seconds * SR)
    f0 = _track(pitch, length)
    if tremor:
        f0 *= 1.0 + tremor * np.sin(2 * np.pi * rng.uniform(4.0, 6.5) * np.arange(length) / SR)
    f0 *= 1.0 + jitter * lp(noise(length), 40.0) * 6.0
    phase = np.cumsum(f0) / SR
    frac = phase % 1.0
    # A glottal pulse: a quick rise and a sharp close (rich in harmonics, tilting down).
    pulse = np.where(frac < 0.6, np.sin(np.pi * frac / 0.6 * 0.5) ** 2, np.cos(np.pi * (frac - 0.6) / 0.4 * 0.5) ** 6)
    source = np.diff(pulse, prepend=pulse[0]) * 40.0
    if creak:
        # A subharmonic: every other cycle weaker (the rasp of a husk, the growl of a brute).
        sub = 0.5 + 0.5 * np.cos(np.pi * phase)
        source *= 1.0 - creak + creak * sub * 2.0
        source += creak * 0.4 * lp(noise(length), 300.0) * np.abs(np.sin(np.pi * phase))
    source *= 1.0 + shimmer * lp(noise(length), 25.0) * 6.0
    breath_noise = hp(noise(length), 400.0) * (0.6 + 0.4 * (frac < 0.5))
    voiced_env = _track(voiced, length) if voiced else np.ones(length)
    excitation = source * voiced_env * (1.0 - 0.5 * breath) + breath_noise * breath * (0.35 + 0.65 * (1.0 - voiced_env))
    # Formant tracks gliding between the vowels.
    tracks = []
    for k in range(4):
        tracks.append(_track([(t, VOWELS[v][k] * tract) for t, v in vowels], length))
    out = np.zeros(length)
    for k in range(4):
        out += GAINS[k] * _resonate(excitation, tracks[k], 80.0 + 40.0 * k)
    envelope = _track(amp, length) if amp else _track([(0, 0), (0.08, 1), (0.8, 1), (1, 0)], length)
    return out * envelope


def breath_sound(seconds: float, inhale: bool, tract: float = 1.0, rasp: float = 0.0, gain: float = 1.0) -> np.ndarray:
    """An unvoiced breath: noise through an open vowel, rising (in) or falling (out)."""
    shape = [(0, 0), (0.3, 1), (1, 0)] if not inhale else [(0, 0), (0.7, 1), (0.9, 0.6), (1, 0)]
    vowel = [(0, "h"), (1, "@")] if not inhale else [(0, "@"), (1, "i")]
    x = voice(seconds, [(0, 90), (1, 90)], vowel, tract=tract, breath=1.0, voiced=[(0, 0), (1, 0)], amp=shape)
    if rasp:
        x += rasp * bp(noise(len(x)), 900, 3000) * ga.env_adsr(len(x), 0.05, 0.1, 0.5, seconds * 0.4) * 0.3
    return x * gain


def sob(seconds: float, f0: float, tract: float = 1.0) -> np.ndarray:
    """A sob: a caught breath, then a broken voiced fall with pitch breaks."""
    length = int(seconds * SR)
    out = np.zeros(length)
    catch = breath_sound(0.22, True, tract, gain=0.8)
    out[:len(catch)] += catch
    cry = voice(seconds - 0.18, [(0, f0 * 1.35), (0.15, f0 * 1.5), (0.4, f0 * 1.1), (0.55, f0 * 1.3), (1, f0 * 0.8)],
                [(0, "u"), (0.4, "o"), (1, "@")], tract=tract, breath=0.55, jitter=0.03, shimmer=0.25, tremor=0.03,
                amp=[(0, 0), (0.1, 1), (0.45, 0.5), (0.55, 0.9), (1, 0)])
    start = int(0.18 * SR)
    out[start:start + len(cry)] += cry[:length - start]
    return out


def mix(a: np.ndarray, b: np.ndarray, gain: float = 1.0, at: float = 0.0) -> np.ndarray:
    """a with b added (scaled) from at seconds; the result is long enough for both."""
    start = int(at * SR)
    out = np.zeros(max(len(a), start + len(b)))
    out[:len(a)] += a
    out[start:start + len(b)] += b * gain
    return out


def trim_and_finish(x: np.ndarray, peak_db: float = -4.0) -> np.ndarray:
    level = np.abs(x)
    threshold = level.max() * 0.02
    first = int(np.argmax(level > threshold))
    x = x[max(0, first - int(0.006 * SR)):]
    x = ga.fade(x, 0.004, 0.04)
    return ga.normalize(x, peak_db)


def save(family: str, cue: str, take: int, x: np.ndarray, peak_db: float = -4.0) -> None:
    ga.write("voices/%s/%s_%02d" % (family, cue, take), trim_and_finish(x, peak_db))


def r(a: float, b: float) -> float:
    return float(rng.uniform(a, b))


# ---------------------------------------------------------------- families

def husk() -> None:
    """Hollow, rasping, low: hard breath, torn moans 'mm-aa', a groan when it loses its feet."""
    T = 0.93
    kw = dict(tract=T, creak=0.55, breath=0.35, jitter=0.02, shimmer=0.2, tremor=0.02)
    for k in range(2):
        f = r(78, 96)
        save("husk", "idle", k + 1, voice(r(0.9, 1.2), [(0, f), (0.5, f * 1.08), (1, f * 0.86)], [(0, "m"), (0.35, "o"), (1, "@")],
                                          amp=[(0, 0), (0.15, 0.8), (0.6, 1), (1, 0)], **kw), -7)
        save("husk", "breath", k + 1, mix(breath_sound(r(0.5, 0.7), False, T, rasp=0.8), breath_sound(0.35, True, T), 0.4, 0.55), -10)
    f = r(80, 90)
    save("husk", "search", 1, voice(0.7, [(0, f), (1, f * 0.9)], [(0, "h"), (0.3, "m"), (1, "m")], amp=[(0, 0), (0.3, 0.7), (1, 0)], **kw), -10)
    for k in range(2):
        f = r(82, 98)
        save("husk", "notice", k + 1, voice(r(1.0, 1.25), [(0, f * 0.9), (0.35, f), (0.7, f * 1.15), (1, f * 0.9)],
                                            [(0, "m"), (0.3, "m"), (0.55, "a"), (1, "a")], amp=[(0, 0), (0.25, 0.7), (0.6, 1), (1, 0)], **kw), -5)
        save("husk", "effort", k + 1, voice(r(0.28, 0.36), [(0, f * 1.2), (1, f)], [(0, "@"), (1, "a")],
                                            amp=[(0, 0), (0.15, 1), (1, 0)], **kw), -5)
        save("husk", "hurt_light", k + 1, voice(r(0.25, 0.32), [(0, f * 1.5), (1, f * 1.15)], [(0, "a"), (1, "@")],
                                                amp=[(0, 0), (0.1, 1), (1, 0)], **kw), -6)
        save("husk", "hurt_heavy", k + 1, voice(r(0.6, 0.8), [(0, f * 1.3), (0.3, f * 1.1), (1, f * 0.7)], [(0, "o"), (0.5, "u"), (1, "m")],
                                                amp=[(0, 0), (0.1, 1), (0.6, 0.6), (1, 0)], **kw), -4)
        death = voice(r(1.0, 1.3), [(0, f * 1.2), (0.4, f * 0.95), (1, f * 0.55)], [(0, "a"), (0.5, "o"), (1, "h")],
                      amp=[(0, 0), (0.08, 1), (0.55, 0.7), (0.8, 0.25), (0.82, 0.0), (1, 0)], **kw)
        save("husk", "death", k + 1, death, -4)
    # The dead in the barrows: a muffled sob from the earth, then a rough breath as the body
    # comes out of the grave.
    for k in range(2):
        save("husk", "emerge", k + 1, sob(r(1.0, 1.3), r(110, 130), T), -7)


def crawler() -> None:
    """Higher and drier: quick breaths, a dry hiss, a guttural click; a short sharp snarl."""
    T = 1.22
    def hiss(seconds: float) -> np.ndarray:
        x = bp(noise(int(seconds * SR)), 2500, 7000) * ga.env_adsr(int(seconds * SR), 0.02, 0.05, 0.6, seconds * 0.5)
        return x * 0.5
    def click() -> np.ndarray:
        x = np.zeros(int(0.05 * SR))
        x[:40] = np.hanning(40)
        return lp(bp(x + 0.3 * noise(len(x)) * np.exp(-np.arange(len(x)) / 150.0), 600, 3000), 4000) * 3.0
    for k in range(2):
        pant = np.zeros(int(0.8 * SR))
        for i in range(3):
            b = breath_sound(0.14, i % 2 == 0, T, gain=0.8)
            at = int(i * 0.17 * SR)
            pant[at:at + len(b)] += b
        c = click()
        pant[int(0.62 * SR):int(0.62 * SR) + len(c)] += c
        save("crawler", "idle", k + 1, mix(pant, hiss(0.5), 0.4, 0.2), -9)
    save("crawler", "breath", 1, mix(breath_sound(0.3, True, T, gain=0.8), hiss(0.3), 0.5), -10)
    for k in range(2):
        f = r(170, 230)
        snarl = voice(r(0.35, 0.45), [(0, f), (0.3, f * 1.25), (1, f * 0.8)], [(0, "e"), (0.4, "a"), (1, "@")], tract=T, creak=0.7,
                      breath=0.55, jitter=0.04, amp=[(0, 0), (0.08, 1), (1, 0)])
        save("crawler", "notice", k + 1, snarl, -5)
        save("crawler", "effort", k + 1, voice(0.2, [(0, f * 1.2), (1, f)], [(0, "a"), (1, "@")], tract=T, creak=0.8, breath=0.6,
                                               amp=[(0, 0), (0.1, 1), (1, 0)]), -5)
        save("crawler", "hurt_heavy", k + 1, voice(r(0.3, 0.4), [(0, f * 1.6), (1, f * 1.2)], [(0, "i"), (1, "e")], tract=T,
                                                   breath=0.5, jitter=0.05, amp=[(0, 0), (0.05, 1), (1, 0)]), -5)
        tail = voice(r(0.7, 0.9), [(0, f * 1.1), (1, f * 0.6)], [(0, "a"), (1, "h")], tract=T, creak=0.6, breath=0.7,
                     amp=[(0, 0), (0.1, 1), (1, 0)])
        c = click()
        death = np.concatenate([c, tail])
        save("crawler", "death", k + 1, death, -5)
    save("crawler", "warning", 1, mix(breath_sound(0.3, True, T, gain=1.0), hiss(0.3), 0.3), -7)


def brute() -> None:
    """Heavy, low, with a readable middle: uneven exhales, a growl on the big swing, a roar."""
    T = 0.8
    kw = dict(tract=T, creak=0.75, breath=0.4, jitter=0.02, shimmer=0.15)
    for k in range(2):
        save("brute", "breath", k + 1, breath_sound(r(0.6, 0.8), False, T, rasp=0.5, gain=1.2), -8)
    f = 62.0
    save("brute", "notice", 1, voice(1.4, [(0, f), (0.3, f * 1.3), (0.8, f * 1.2), (1, f * 0.9)], [(0, "o"), (0.3, "a"), (1, "a")],
                                     amp=[(0, 0), (0.2, 1), (0.85, 0.8), (1, 0)], **kw), -3)
    for k in range(2):
        g = r(58, 68)
        save("brute", "warning", k + 1, voice(r(0.6, 0.75), [(0, g), (1, g * 1.2)], [(0, "u"), (0.6, "o"), (1, "a")],
                                              amp=[(0, 0), (0.6, 0.8), (1, 1)], **kw), -4)
        save("brute", "effort", k + 1, voice(r(0.3, 0.38), [(0, g * 1.3), (1, g)], [(0, "a"), (1, "h")],
                                             amp=[(0, 0), (0.08, 1), (1, 0)], **kw), -3)
        save("brute", "hurt_heavy", k + 1, voice(r(0.55, 0.7), [(0, g * 1.4), (1, g * 0.8)], [(0, "o"), (1, "u")],
                                                 amp=[(0, 0), (0.1, 1), (1, 0)], **kw), -4)
    save("brute", "hurt_light", 1, breath_sound(0.3, False, T, rasp=0.3, gain=1.0), -9)
    save("brute", "death", 1, voice(1.6, [(0, f * 1.4), (0.5, f), (1, f * 0.5)], [(0, "a"), (0.6, "o"), (1, "h")],
                                    amp=[(0, 0), (0.1, 1), (0.7, 0.5), (1, 0)], **kw), -3)


def human() -> None:
    """Spearman, watcher, watchman: breath with a little armour in it; a sharp intake through the
    teeth on noticing, an exhale along the thrust; a chest grunt when hit."""
    T = 1.0
    kw = dict(tract=T, creak=0.1, breath=0.25, jitter=0.012)
    for k in range(2):
        save("human", "breath", k + 1, mix(breath_sound(r(0.45, 0.6), False, T, gain=0.9), breath_sound(0.3, True, T), 0.6, 0.5), -11)
    save("human", "search", 1, breath_sound(0.5, False, T, gain=0.7), -12)
    for k in range(2):
        f = r(108, 128)
        intake = mix(breath_sound(0.28, True, T, gain=1.0), bp(noise(int(0.28 * SR)), 3000, 7500) * ga.env_adsr(int(0.28 * SR), 0.02, 0.05, 0.5, 0.1), 0.5)
        save("human", "notice", k + 1, intake, -7)
        save("human", "effort", k + 1, voice(r(0.22, 0.3), [(0, f * 1.15), (1, f)], [(0, "@"), (1, "a")], amp=[(0, 0), (0.1, 1), (1, 0)], **kw), -6)
        save("human", "hurt_light", k + 1, voice(r(0.18, 0.24), [(0, f * 1.3), (1, f * 1.1)], [(0, "u"), (1, "@")], amp=[(0, 0), (0.08, 1), (1, 0)], **kw), -7)
        save("human", "hurt_heavy", k + 1, voice(r(0.45, 0.55), [(0, f * 1.5), (0.4, f * 1.2), (1, f * 0.9)], [(0, "a"), (1, "u")],
                                                 amp=[(0, 0), (0.08, 1), (0.5, 0.6), (1, 0)], **kw), -5)
        save("human", "death", k + 1, voice(r(0.9, 1.1), [(0, f * 1.4), (0.4, f * 1.05), (1, f * 0.6)], [(0, "a"), (0.5, "o"), (1, "h")],
                                            amp=[(0, 0), (0.08, 1), (0.6, 0.5), (1, 0)], breath=0.4, tract=T, creak=0.3, jitter=0.02), -5)
    # A blow taken on the shield: a firm exhale, no pain; a broken guard: a torn breath and a gap.
    save("human", "block_effort", 1, breath_sound(0.3, False, T, gain=1.1), -8)
    f = 118.0
    torn = np.concatenate([voice(0.25, [(0, f * 1.6), (1, f * 1.3)], [(0, "a"), (1, "e")], amp=[(0, 0), (0.05, 1), (1, 0)], **kw),
                           np.zeros(int(0.18 * SR)), breath_sound(0.35, True, T, gain=0.8)])
    save("human", "guard_break", 1, torn, -5)


def watchman() -> None:
    """A quick, sharp intake through the teeth as the torch goes up."""
    for take, seconds in enumerate((0.19, 0.23), start=1):
        length = int(seconds * SR)
        pull = breath_sound(seconds, True, rasp=0.08)
        teeth = bp(noise(length), 2600, 6200) * _track([(0, 0), (0.10, 0.7), (0.43, 1), (1, 0)], length)
        save("human", "warning", take, mix(pull, teeth, 0.65), -6)


def hooker() -> None:
    """A sustained breath under load, breaking as the pole is drawn through."""
    for take, (seconds, pitch) in enumerate(((0.56, 76.0), (0.61, 71.0)), start=1):
        strain = voice(seconds, [(0, pitch), (0.27, pitch * 1.23), (0.63, pitch * 1.14), (1, pitch * 0.8)],
                       [(0, "u"), (0.32, "a"), (0.74, "o"), (1, "h")],
                       amp=[(0, 0), (0.12, 0.65), (0.36, 1), (0.72, 0.84), (1, 0)],
                       voiced=[(0, 0.8), (0.2, 1), (0.72, 0.95), (1, 0)],
                       tract=0.86, creak=0.54, breath=0.52, jitter=0.028, tremor=0.032)
        save("brute", "strain", take, strain, -4)


def sentry() -> None:
    """Bone Sentry: dry and light, no lungs: a rasp of air through the jaw and the click of bone."""
    def rasp(seconds: float, gain: float = 1.0) -> np.ndarray:
        x = voice(seconds, [(0, 90), (1, 90)], [(0, "h"), (1, "e")], tract=1.1, breath=1.0, voiced=[(0, 0), (1, 0)],
                  amp=[(0, 0), (0.2, 1), (1, 0)])
        return hp(x, 900) * gain
    save("sentry", "idle", 1, mix(rasp(0.5), bone_clicks(0.5, 3, 0.3), 0.6), -12)
    save("sentry", "notice", 1, mix(rasp(0.35, 1.2), bone_clicks(0.35, 4, 0.15, 1.2)), -7)
    save("sentry", "effort", 1, rasp(0.2, 1.3), -7)
    save("sentry", "hurt_heavy", 1, mix(bone_clicks(0.3, 6, 0.1, 0.9), rasp(0.3)), -6)
    save("sentry", "death", 1, mix(rasp(0.6), bone_clicks(0.8, 10, 0.6, 0.8)), -6)


def helmeted(x: np.ndarray) -> np.ndarray:
    """Under a helmet: dark, close, a short metallic ring."""
    x = lp(x, 1900)
    delay = int(0.0032 * SR)
    y = x.copy()
    for k in range(1, 6):
        y[delay * k:] += (0.45 ** k) * x[:-delay * k]
    return y


def gatekeeper() -> None:
    """The Ash Gatekeeper: rare low breath under the helm, a short commanding roar, the strain of
    a held swing, his own sound for the turn of the fight."""
    kw = dict(tract=0.86, creak=0.45, breath=0.3, jitter=0.015)
    f = 70.0
    save("gatekeeper", "boss_intro", 1, helmeted(voice(1.5, [(0, f), (0.25, f * 1.4), (0.7, f * 1.3), (1, f)], [(0, "o"), (0.2, "a"), (1, "a")],
                                                       amp=[(0, 0), (0.15, 1), (0.8, 0.9), (1, 0)], **kw)), -3)
    save("gatekeeper", "boss_phase", 1, helmeted(voice(1.7, [(0, f * 0.9), (0.4, f * 1.5), (1, f * 1.2)], [(0, "u"), (0.4, "a"), (1, "o")],
                                                       amp=[(0, 0), (0.3, 0.9), (0.6, 1), (1, 0)], **kw)), -3)
    save("gatekeeper", "warning", 1, helmeted(voice(0.65, [(0, f), (1, f * 1.15)], [(0, "u"), (1, "o")], amp=[(0, 0), (0.7, 0.9), (1, 1)], **kw)), -5)
    save("gatekeeper", "effort", 1, helmeted(voice(0.3, [(0, f * 1.3), (1, f)], [(0, "a"), (1, "h")], amp=[(0, 0), (0.1, 1), (1, 0)], **kw)), -4)
    save("gatekeeper", "death", 1, helmeted(voice(1.4, [(0, f * 1.2), (1, f * 0.6)], [(0, "a"), (0.5, "o"), (1, "h")],
                                                  amp=[(0, 0), (0.1, 1), (0.7, 0.4), (1, 0)], **kw)), -5)


def grown() -> None:
    """The Grown-Together: one leading voice and a weaker one behind it, answering late: several
    bodies sharing one stance. Mixed in advance, so it never takes five mouths at once."""
    T = 0.88
    lead_kw = dict(tract=T, creak=0.6, breath=0.35, jitter=0.02, shimmer=0.2)
    def pair(lead: np.ndarray, behind: np.ndarray, delay: float, gain: float = 0.45) -> np.ndarray:
        d = int(delay * SR)
        out = np.zeros(max(len(lead), d + len(behind)))
        out[:len(lead)] += lead
        out[d:d + len(behind)] += behind * gain
        return out
    f = 74.0
    rise = pair(sob(1.0, 120, 1.05) * 0.6, voice(1.6, [(0, f), (0.5, f * 1.3), (1, f * 1.1)], [(0, "m"), (0.4, "o"), (1, "a")],
                                                  amp=[(0, 0), (0.3, 1), (1, 0)], **lead_kw), 0.7, 1.0)
    save("grown", "boss_intro", 1, rise, -3)
    phase = pair(voice(1.4, [(0, f * 1.2), (0.5, f * 1.5), (1, f)], [(0, "a"), (1, "o")], amp=[(0, 0), (0.15, 1), (1, 0)], **lead_kw),
                 voice(1.2, [(0, 130), (1, 100)], [(0, "a"), (1, "@")], tract=1.05, creak=0.4, breath=0.5, amp=[(0, 0), (0.15, 1), (1, 0)]), 0.12, 0.6)
    save("grown", "boss_phase", 1, phase, -3)
    for k in range(2):
        g = r(70, 80)
        save("grown", "effort", k + 1, pair(voice(0.35, [(0, g * 1.3), (1, g)], [(0, "a"), (1, "h")], amp=[(0, 0), (0.1, 1), (1, 0)], **lead_kw),
                                            voice(0.3, [(0, 120), (1, 105)], [(0, "e"), (1, "@")], tract=1.05, breath=0.5, amp=[(0, 0), (0.1, 1), (1, 0)]),
                                            r(0.08, 0.14)), -4)
    save("grown", "hurt_heavy", 1, voice(0.7, [(0, f * 1.4), (1, f * 0.9)], [(0, "o"), (1, "u")], amp=[(0, 0), (0.08, 1), (1, 0)], **lead_kw), -4)
    breaths = np.zeros(int(2.4 * SR))
    death = voice(1.2, [(0, f * 1.3), (1, f * 0.7)], [(0, "a"), (1, "o")], amp=[(0, 0), (0.1, 1), (1, 0)], **lead_kw)
    breaths[:len(death)] += death
    for i in range(4):
        b = breath_sound(r(0.2, 0.35), False, r(0.9, 1.1), rasp=0.6, gain=0.7 - 0.12 * i)
        at = int((1.1 + 0.3 * i) * SR)
        breaths[at:at + len(b)] += b
    save("grown", "death", 1, breaths, -4)
    save("grown", "idle", 1, sob(1.2, 125, 1.05), -10)


FAMILIES = {"husk": husk, "crawler": crawler, "brute": brute, "human": human, "sentry": sentry,
            "gatekeeper": gatekeeper, "grown": grown}
ROLE_TAKES = {"watchman": ("human", watchman), "hooker": ("brute", hooker)}

if __name__ == "__main__":
    only = sys.argv[1:]
    for name, step in FAMILIES.items():
        if not only or name in only:
            step()
    for index, (name, (family, step)) in enumerate(ROLE_TAKES.items()):
        if not only or name in only or family in only:
            rng = np.random.default_rng(7340 + index)
            ga.rng = np.random.default_rng(7350 + index)
            step()
