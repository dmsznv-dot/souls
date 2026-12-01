#!/usr/bin/env python3
"""Scores for the Thornwood's branches and the boss, and two more melodies for each older area.

Original and procedural like tools/audio/generate_audio.py, whose primitives it uses. Run from
the project root after that script (or on its own: it only reads the older melody stems):

    python3 tools/audio/generate_music.py

Each exploration score is a base stem and a melody stem three times as long: the base loops
three times under three different melodies (the "movements"), so a long stay does not hear the
same tune again and again. AudioStreamSynchronized keeps them aligned because the melody is an
exact multiple of the base. Combat themes keep the older layout: rhythm, lead, phase-two layer.
"""
from __future__ import annotations

import os
import sys

import numpy as np
import soundfile as sf

sys.path.insert(0, os.path.dirname(__file__))
import generate_audio as ga  # noqa: E402
from generate_audio import (SR, ROOT, n, midi, t_axis, noise, lp, hp, bp, saw, env_adsr, exp_decay,  # noqa: E402
                            karplus, place_wrapped, loop_reverb, rms_normalize, tape, write, pad_voice,
                            choir_voice, organ_lead, recorder, lute, timpani, frame_drum, hurdy_drone,
                            harpsichord, brass, war_snare, arp_pluck, clang, jingle)

rng = np.random.default_rng(2401)
ga.rng = np.random.default_rng(2402)


# ---------------------------------------------------------------- new voices

def bell(note: int, seconds: float = 6.0) -> np.ndarray:
    """A cast bell: inharmonic partials (hum, prime, minor third, fifth, nominal...) decaying apart."""
    f = midi(note)
    t = t_axis(seconds)
    partials = [(0.5, 0.9, 3.0), (1.0, 0.8, 2.6), (1.19, 0.5, 1.8), (1.5, 0.32, 1.4), (2.0, 0.55, 1.6),
                (2.51, 0.22, 0.9), (2.99, 0.16, 0.7), (4.07, 0.1, 0.45)]
    out = sum(a * np.sin(2 * np.pi * f * r * t + rng.uniform(0, 6)) * np.exp(-t / d) for r, a, d in partials)
    strike = bp(noise(len(t)), 1800, 7000) * exp_decay(len(t), 0.012) * 0.25
    return out + strike


def bowed(note: int, seconds: float) -> np.ndarray:
    """A dark bowed string: a soft saw with a woody body, rosin noise and late vibrato."""
    f = midi(note)
    t = t_axis(seconds)
    vib = 1 + 0.0055 * np.sin(2 * np.pi * 5.1 * t) * np.clip((t - 0.35) / 0.5, 0, 1)
    phase = np.cumsum(f * vib) / SR
    raw = 2.0 * (phase % 1.0) - 1.0
    tone = lp(raw, 1500) * 0.8 + bp(raw, 220, 650) * 0.5
    rosin = bp(noise(len(t)), f * 2, min(f * 10, 12000)) * 0.035
    return (tone + rosin) * env_adsr(len(t), 0.32, 0.3, 0.82, 0.45)


def spiccato(note: int, seconds: float) -> np.ndarray:
    """A bowed string struck short and hard: the same saw and body as bowed, a bite of rosin at
    the start, gone in a fraction of a second."""
    f = midi(note)
    t = t_axis(seconds + 0.12)
    raw = 2.0 * ((f * t) % 1.0) - 1.0
    tone = lp(raw, 1800) * 0.8 + bp(raw, 220, 700) * 0.55
    rosin = bp(noise(len(t)), f * 2, min(f * 12, 12000)) * 0.08 * np.exp(-t * 30)
    return (tone + rosin) * env_adsr(len(t), 0.008, 0.07, 0.45, 0.08)


def glass(note: int, seconds: float) -> np.ndarray:
    """A glass harmonica: pure partials with a slow tremolo, swelling in and out."""
    f = midi(note)
    t = t_axis(seconds)
    tone = np.sin(2 * np.pi * f * t) + 0.28 * np.sin(2 * np.pi * 2 * f * t) + 0.08 * np.sin(2 * np.pi * 3.01 * f * t)
    trem = 1 + 0.14 * np.sin(2 * np.pi * 4.3 * t + rng.uniform(0, 6))
    return tone * trem * env_adsr(len(t), 0.7, 0.5, 0.7, 1.4)


def drip() -> np.ndarray:
    """A drop falling into still water: a high, quick pluck that bends down."""
    seconds = 0.5
    t = t_axis(seconds)
    f = rng.uniform(900, 1900)
    sweep = f * (1 + 0.6 * np.exp(-t / 0.015))
    return np.sin(2 * np.pi * np.cumsum(sweep) / SR) * exp_decay(len(t), 0.07) * 0.6


def low_drum() -> np.ndarray:
    return frame_drum(True)


def tremolo(note: int, seconds: float) -> np.ndarray:
    """High strings bowed in a fast, nervous tremolo: the bowed voice cut to pieces thirteen
    times a second."""
    t = t_axis(seconds)
    cut = 0.55 + 0.45 * np.sin(2 * np.pi * 13.0 * t)
    return bowed(note, seconds) * cut


# ---------------------------------------------------------------- the boss kit

def kick() -> np.ndarray:
    """A metal kick: a sine that drops from about 160 to 48 Hz, a beater click, driven hard."""
    seconds = 0.45
    length = int(seconds * SR)
    t = t_axis(seconds)
    sweep = 48 + 112 * np.exp(-t / 0.035)
    body = np.sin(2 * np.pi * np.cumsum(sweep) / SR) * exp_decay(length, 0.16)
    click = hp(noise(length), 2500) * exp_decay(length, 0.004) * 0.5
    return np.tanh((body + click) * 1.6)


def snare() -> np.ndarray:
    """A cracking snare: a pitched shell, bright wires and a crack on top."""
    seconds = 0.45
    length = int(seconds * SR)
    t = t_axis(seconds)
    shell = np.sin(2 * np.pi * np.cumsum(185 + 60 * np.exp(-t / 0.02)) / SR) * exp_decay(length, 0.07)
    wires = bp(noise(length), 1800, 8000) * exp_decay(length, 0.11)
    crack = hp(noise(length), 4000) * exp_decay(length, 0.012)
    return np.tanh((shell * 0.8 + wires * 0.9 + crack * 0.5) * 1.4)


def tom(note: int) -> np.ndarray:
    seconds = 0.8
    length = int(seconds * SR)
    t = t_axis(seconds)
    sweep = midi(note) * (1 + 0.5 * np.exp(-t / 0.03))
    body = np.sin(2 * np.pi * np.cumsum(sweep) / SR) * exp_decay(length, 0.28)
    return body + lp(noise(length), 1200) * exp_decay(length, 0.02) * 0.4


def crash(seconds: float = 2.4) -> np.ndarray:
    """A crash: hissing noise rung through a few square partials, long and dirty."""
    length = int(seconds * SR)
    t = t_axis(seconds)
    metal = sum(np.sign(np.sin(2 * np.pi * f * t + rng.uniform(0, 6))) for f in (540, 811, 1123, 1517, 2210)) * 0.12
    out = hp(noise(length) + metal, 3200) * exp_decay(length, 0.75)
    out[: int(0.004 * SR)] *= np.linspace(0, 1, int(0.004 * SR))
    return out * 0.6


def hat(open_hat: bool = False) -> np.ndarray:
    seconds = 0.35 if open_hat else 0.08
    length = int(seconds * SR)
    return hp(noise(length), 7000) * exp_decay(length, 0.12 if open_hat else 0.025)


def riff(note: int, seconds: float, mute: bool = True) -> np.ndarray:
    """A down-tuned guitar of saws: root, fifth and the octave under, driven into fuzz; palm
    muted it chugs, let ring it snarls."""
    f = midi(note)
    t = t_axis(seconds + 0.06)
    raw = sum(saw(f * r * 2 ** (c / 1200), seconds + 0.06, rng.uniform()) for r, c in ((1.0, -6), (1.0, 7), (1.5, 0), (0.5, 3)))
    tone = np.tanh(lp(raw, 2200) * 4.5)
    tone = lp(tone, 3400) + bp(tone, 120, 400) * 0.6
    env = np.exp(-t / 0.09) if mute else env_adsr(len(t), 0.004, 0.1, 0.7, 0.06)
    return tone * env


def kit_bar(buffer: np.ndarray, at: float, beat: float, kicks=(), snares=(), hats=(), toms=(), crashes=(),
            gain: float = 1.0) -> None:
    """One bar of the kit; every list is in beats from the bar's start (toms: (beat, note))."""
    for b in kicks:
        place_wrapped(buffer, kick(), at + b * beat, 0.9 * gain)
    for b in snares:
        place_wrapped(buffer, snare(), at + b * beat, 0.62 * gain)
    for b in hats:
        place_wrapped(buffer, hat(), at + b * beat, 0.13 * gain)
    for b, note in toms:
        place_wrapped(buffer, tom(note), at + b * beat, 0.55 * gain)
    for b in crashes:
        place_wrapped(buffer, crash(), at + b * beat, 0.32 * gain)


def fill(beat: float, start: float = 2.0) -> list:
    """Toms falling from high to floor over the bar's last two beats."""
    notes = [n("A2"), n("A2"), n("F2"), n("F2"), n("D2"), n("D2"), n("A1"), n("A1")]
    return [(start + k * 0.25, notes[k]) for k in range(8)]


# ---------------------------------------------------------------- helpers

SHAPES = {
    "Em": ["E2", "G2", "B2"], "F": ["F2", "A2", "C3"], "Dm": ["D2", "F2", "A2"], "C": ["C2", "E2", "G2"],
    "G": ["G2", "B2", "D3"], "Am": ["A2", "C3", "E3"], "Cm": ["C2", "Eb2", "G2"], "Ab": ["Ab1", "C2", "Eb2"],
    "Fm": ["F2", "Ab2", "C3"], "Eb": ["Eb2", "G2", "Bb2"], "Bb": ["Bb1", "D2", "F2"], "Gm": ["G2", "Bb2", "D3"],
    "Db": ["Db2", "F2", "Ab2"], "A": ["A2", "C#3", "E3"], "D": ["D2", "F#2", "A2"], "Bbm": ["Bb1", "Db2", "F2"],
    "Bm": ["B1", "D2", "F#2"], "Bdim": ["B1", "D2", "F2"], "E": ["E2", "G#2", "B2"],
}


def line(buffer: np.ndarray, notes: list, beat: float, start: float, voice, gain: float, shift: int = 0,
         legato: float = 0.95, tail: float = 0.25) -> float:
    """Places a melody; returns where it ends (in seconds from the buffer's start)."""
    at = start
    for name, beats in notes:
        if name:
            place_wrapped(buffer, voice(n(name) + shift, beats * beat * legato + tail), at, gain)
        at += beats * beat
    return at


def check(notes: list, beats: float) -> None:
    total = sum(b for _, b in notes)
    assert abs(total - beats) < 1e-6, (total, beats)


def _level(part: np.ndarray, start: int, span: int) -> np.ndarray:
    """Scales one movement so every movement of a stem sits at the same loudness (a plucked
    harpsichord and a sustained choir differ by over ten decibels at the same gain)."""
    rms = np.sqrt(np.mean(part[start:start + span] ** 2)) + 1e-9
    return part * (0.05 / rms)


def melody_stem(name: str, movements: list, length_s: float, reverb: dict, rms_db: float,
                warp: float = 0.0) -> None:
    """movements: [(notes, beat, voice, gain, shift, extra)] each one base length long."""
    # Exactly three base loops (the base is int(length_s * SR) samples long).
    span = int(length_s * SR)
    buffer = np.zeros(3 * span)
    for k, movement in enumerate(movements):
        notes, beat, voices = movement
        part = np.zeros(3 * span)
        for voice, gain, shift in voices:
            end = line(part, notes, beat, k * length_s, voice, gain, shift)
            assert abs(end - (k + 1) * length_s) < 1e-6, (name, k, end)
        buffer += _level(part, k * span, span)
    wet = loop_reverb(buffer, **reverb)
    if warp:
        wet = tape(wet, warp)
    write("music/" + name, rms_normalize(wet, rms_db), True)


def pads(buffer: np.ndarray, chords: list, bar_s: float, voice, gain: float, octave: int = 0, span_bars: int = 2) -> None:
    for i, chord in enumerate(chords):
        if i % span_bars:
            continue
        for v in SHAPES[chord]:
            place_wrapped(buffer, voice(n(v) + octave, span_bars * bar_s + 1.5), i * bar_s, gain)


# ---------------------------------------------------------------- the Barrow Downs

def barrows() -> None:
    """E Phrygian, slow: a cold drone, choir chords, a bell tolling over the graves."""
    bpm, bars = 54, 16
    beat = 60 / bpm
    bar_s = 4 * beat
    length_s = bars * bar_s
    length = int(length_s * SR)
    chords = ["Em", "Em", "F", "F", "Dm", "Dm", "Em", "Em", "C", "C", "F", "F", "Dm", "G", "Em", "Em"]
    base = hurdy_drone([n("E1"), n("B1")], length_s) * 0.2
    pads(base, chords, bar_s, lambda note, s: pad_voice(note, s, 700, 12), 0.08)
    pads(base, chords, bar_s, choir_voice, 0.06, 12)
    for b in range(0, bars, 4):
        place_wrapped(base, bell(n("E3"), 7.0), b * bar_s, 0.22)
    for b in (6, 14):
        place_wrapped(base, bell(n("B4"), 4.0), b * bar_s + 2 * beat, 0.08)
    for b in range(bars):
        place_wrapped(base, low_drum(), b * bar_s, 0.13)
        place_wrapped(base, low_drum(), b * bar_s + 0.45 * beat, 0.07)
    write("music/barrows_base", rms_normalize(tape(loop_reverb(base, seconds=4.5, wet=0.5, tone=3000), 0.003), -22), True)
    a = [("E3", 4), ("F3", 2), ("G3", 2), ("A3", 3), ("G3", 1), ("F3", 4), ("E3", 2), ("D3", 2), ("E3", 4), (None, 4),
         ("B3", 3), ("C4", 1), ("B3", 2), ("A3", 2), ("G3", 4), ("F3", 2), ("E3", 2), ("F3", 4), ("E3", 4), ("D3", 2),
         ("F3", 2), ("E3", 8)]
    b = [(None, 8), ("B4", 4), ("A4", 2), ("G4", 2), ("F4", 6), ("E4", 2), (None, 8), ("G4", 3), ("A4", 1), ("B4", 2),
         ("C5", 2), ("B4", 4), ("A4", 4), ("F4", 8), ("E4", 8)]
    c = [("E4", 2), ("G4", 2), ("F4", 2), ("E4", 2), ("D4", 4), ("C4", 2), ("D4", 2), ("E4", 8), ("A4", 2), ("G4", 2),
         ("F4", 2), ("G4", 2), ("A4", 4), ("B4", 4), ("C5", 3), ("B4", 1), ("A4", 2), ("G4", 2), ("F4", 4), ("E4", 12)]
    for part in (a, b, c):
        check(part, bars * 4)
    melody_stem("barrows_melody", [
        (a, beat, [(bowed, 0.34, 0)]),
        (b, beat, [(recorder, 0.26, 0), (choir_voice, 0.08, -12)]),
        (c, beat, [(organ_lead, 0.22, -12), (choir_voice, 0.1, 0)]),
    ], length_s, dict(seconds=4.2, wet=0.5, tone=4000), -24, 0.0025)


def grave_combat() -> None:
    """The dead of the downs rise: E Phrygian at 116, drums and a buzzing drone, low brass."""
    bpm, bars = 116, 24
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["Em", "Em", "F", "Em", "Em", "Em", "G", "F", "Dm", "Dm", "C", "F", "Em", "Em", "F", "Em",
               "Am", "Am", "G", "F", "Em", "F", "Em", "Em"]
    rhythm = np.zeros(length)
    phase = np.zeros(length)
    buzz = []
    riff = ["E2", "E2", "F2", "E2", "G2", "F2", "E2", "D2"]
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        place_wrapped(rhythm, timpani(n(SHAPES[chord][0]) - 12, 1.0), at, 0.85)
        for hit, low in ((0, True), (1.5, True), (2, False), (2.75, False), (3, True), (3.5, False)):
            place_wrapped(rhythm, frame_drum(low), at + hit * beat, 0.7 if low else 0.4)
        if bar % 2 == 1:
            place_wrapped(rhythm, war_snare(), at + 1 * beat, 0.35)
            place_wrapped(rhythm, war_snare(), at + 3 * beat, 0.45)
        for k, tone in enumerate(riff):
            place_wrapped(rhythm, arp_pluck(n(tone) + (1 if chord == "F" and tone == "E2" else 0), beat * 0.4), at + k * beat / 2, 0.2)
        buzz += [at + q * beat for q in range(4)]
        if bar % 2 == 0:
            for v in SHAPES[chord]:
                place_wrapped(phase, choir_voice(n(v) + 12, 8 * beat + 0.6), at, 0.2)
            place_wrapped(phase, bell(n("E3") if chord == "Em" else n(SHAPES[chord][0]) + 12, 3.0), at, 0.25)
    rhythm += hurdy_drone([n("E2"), n("B2")], length_s, buzz) * 0.22
    tune = [("E4", 1), ("F4", 1), ("G4", 1), ("F4", 1), ("E4", 2), ("B3", 2),
            ("C4", 1), ("D4", 1), ("E4", 1), ("F4", 1), ("E4", 4),
            ("G4", 1.5), ("F4", .5), ("E4", 1), ("D4", 1), ("E4", 2), ("F4", 2),
            ("A4", 1), ("G4", 1), ("F4", 1), ("E4", 1), ("F4", 4),
            ("B4", 2), ("A4", 1), ("G4", 1), ("F4", 2), ("E4", 2),
            ("D4", 1), ("E4", 1), ("F4", 1), ("G4", 1), ("A4", 4),
            ("C5", 1.5), ("B4", .5), ("A4", 1), ("G4", 1), ("F4", 2), ("G4", 2),
            ("F4", 1), ("E4", 1), ("D4", 1), ("F4", 1), ("E4", 4),
            ("E5", 2), ("D5", 1), ("C5", 1), ("B4", 2), ("A4", 2),
            ("G4", 1), ("A4", 1), ("B4", 1), ("C5", 1), ("B4", 4),
            ("A4", 1), ("G4", 1), ("F4", 1), ("E4", 1), ("F4", 2), ("G4", 2),
            ("F4", 2), ("E4", 2), ("F4", 1), ("E4", 3)]
    check(tune, bars * 4)
    lead = np.zeros(length)
    line(lead, tune, beat, 0.0, lambda note, s: brass(note, s, 0.7), 0.24, -12, 0.9, 0.1)
    line(lead, tune, beat, 0.0, organ_lead, 0.2, 0, 0.9, 0.1)
    write("music/barrows_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=1.8, wet=0.25, tone=4500), -20), True)
    write("music/barrows_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=2.4, wet=0.38, tone=5000), 0.0015), -22), True)
    write("music/barrows_combat_phase", rms_normalize(loop_reverb(phase, seconds=3.4, wet=0.5, tone=3800), -23), True)


# ---------------------------------------------------------------- the Ashen Hamlet

def hamlet() -> None:
    """C minor in the rain: a low organ, a slow harpsichord, a lute and a recorder."""
    bpm, bars = 58, 16
    beat = 60 / bpm
    bar_s = 4 * beat
    length_s = bars * bar_s
    length = int(length_s * SR)
    chords = ["Cm", "Cm", "Ab", "Ab", "Fm", "Fm", "G", "G", "Cm", "Cm", "Eb", "Eb", "Ab", "Fm", "G", "G"]
    base = np.zeros(length)
    pads(base, chords, bar_s, lambda note, s: pad_voice(note, s, 900, 8), 0.09)
    pads(base, chords, bar_s, lambda note, s: pad_voice(note - 12, s, 350, 4), 0.1, 0, 2)
    for i, chord in enumerate(chords):
        tones = [n(v) + 12 for v in SHAPES[chord]] + [n(SHAPES[chord][0]) + 24]
        for q, k in enumerate([0, 1, 2, 3, 2, 1, 2, 1]):
            place_wrapped(base, harpsichord(tones[k], 1.6), i * bar_s + q * beat / 2, 0.11 if q % 2 else 0.15)
        if i % 2 == 0:
            place_wrapped(base, low_drum(), i * bar_s, 0.12)
    write("music/hamlet_base", rms_normalize(tape(loop_reverb(base, seconds=3.4, wet=0.42, tone=4200), 0.0025), -22), True)
    a = [("G4", 3), ("Ab4", 1), ("G4", 2), ("F4", 2), ("Eb4", 4), ("C4", 4), ("Ab4", 3), ("G4", 1), ("F4", 2), ("Eb4", 2),
         ("D4", 4), ("G3", 4), ("C4", 2), ("D4", 2), ("Eb4", 2), ("F4", 2), ("G4", 4), ("Bb4", 2), ("Ab4", 2),
         ("G4", 3), ("F4", 1), ("Eb4", 2), ("D4", 2), ("C4", 8)]
    b = [(None, 4), ("C5", 2), ("Bb4", 2), ("Ab4", 4), ("G4", 4), (None, 4), ("F4", 2), ("G4", 2), ("Ab4", 4), ("B4", 4),
         (None, 4), ("Eb5", 2), ("D5", 2), ("C5", 4), ("G4", 4), ("Ab4", 2), ("G4", 2), ("F4", 2), ("D4", 2), ("C4", 8)]
    c = [("C3", 4), ("D3", 2), ("Eb3", 2), ("F3", 4), ("Eb3", 2), ("D3", 2), ("C3", 4), ("Ab2", 4), ("G2", 8),
         ("Eb3", 3), ("F3", 1), ("G3", 4), ("Ab3", 2), ("G3", 2), ("F3", 4), ("Eb3", 2), ("D3", 2), ("B2", 4), ("C3", 8)]
    for part in (a, b, c):
        check(part, bars * 4)
    melody_stem("hamlet_melody", [
        (a, beat, [(recorder, 0.28, 0), (lute, 0.18, -12)]),
        (b, beat, [(harpsichord, 0.3, 0), (glass, 0.08, 0)]),
        (c, beat, [(bowed, 0.36, 12)]),
    ], length_s, dict(seconds=3.6, wet=0.45, tone=4500), -24, 0.002)


def hamlet_combat() -> None:
    """The town's dead: C minor at 128, a harpsichord ostinato in sixteenths, organ and brass."""
    bpm, bars = 128, 24
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["Cm", "Cm", "Ab", "Ab", "Fm", "Fm", "G", "G", "Cm", "Cm", "Eb", "Eb", "Ab", "Fm", "G", "G",
               "Cm", "Ab", "Fm", "G", "Cm", "Fm", "G", "Cm"]
    rhythm = np.zeros(length)
    phase = np.zeros(length)
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        tones = [n(v) + 12 for v in SHAPES[chord]] + [n(SHAPES[chord][0]) + 24]
        for k in range(16):
            place_wrapped(rhythm, harpsichord(tones[[0, 2, 1, 3, 2, 1, 3, 2][k % 8]], 0.4), at + k * beat / 4, 0.13)
        place_wrapped(rhythm, timpani(n(SHAPES[chord][0]) - 12, 0.9), at, 0.8)
        place_wrapped(rhythm, timpani(n(SHAPES[chord][0]) - 12, 0.6), at + 2.5 * beat, 0.45)
        for hit, low in ((0, True), (1, False), (2, True), (3, False), (3.5, False)):
            place_wrapped(rhythm, frame_drum(low), at + hit * beat, 0.6 if low else 0.38)
        place_wrapped(rhythm, war_snare(), at + 3 * beat, 0.3)
        if bar % 2 == 0:
            for v in SHAPES[chord]:
                place_wrapped(phase, choir_voice(n(v) + 12, 8 * beat + 0.6), at, 0.2)
    tune = [("C5", 1), ("Eb5", 1), ("G5", 2), ("F5", 1), ("Eb5", 1), ("D5", 2),
            ("Eb5", 1), ("C5", 1), ("Ab4", 2), ("G4", 4),
            ("F4", 1), ("Ab4", 1), ("C5", 2), ("Bb4", 1), ("Ab4", 1), ("G4", 2),
            ("Ab4", 1), ("B4", 1), ("D5", 2), ("C5", 4),
            ("G5", 2), ("F5", 1), ("Eb5", 1), ("D5", 2), ("C5", 2),
            ("Bb4", 1), ("C5", 1), ("D5", 1), ("Eb5", 1), ("F5", 4),
            ("Ab5", 2), ("G5", 1), ("F5", 1), ("Eb5", 2), ("D5", 2),
            ("C5", 1), ("D5", 1), ("Eb5", 1), ("D5", 1), ("B4", 4),
            ("C5", 1), ("Eb5", 1), ("G5", 2), ("Ab5", 1), ("G5", 1), ("F5", 2),
            ("Eb5", 1), ("F5", 1), ("G5", 2), ("C5", 4),
            ("Ab4", 1), ("C5", 1), ("F5", 2), ("Eb5", 1), ("D5", 1), ("C5", 2),
            ("B4", 1), ("C5", 1), ("D5", 1), ("B4", 1), ("C5", 4)]
    check(tune, bars * 4)
    lead = np.zeros(length)
    line(lead, tune, beat, 0.0, organ_lead, 0.28, 0, 0.9, 0.1)
    line(lead, tune, beat, 0.0, lambda note, s: brass(note, s, 0.6), 0.14, -12, 0.9, 0.1)
    write("music/hamlet_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=1.6, wet=0.24, tone=5000), -20), True)
    write("music/hamlet_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=2.2, wet=0.35, tone=5500), 0.0015), -22), True)
    write("music/hamlet_combat_phase", rms_normalize(loop_reverb(phase, seconds=3.0, wet=0.5, tone=4000), -23), True)


def grown_combat() -> None:
    """The Grown-Together: C Phrygian at 84, heavy and close. A doom kit (kick, cracking snare on
    three, crashes, tom falls) and a fuzzed riff chugging C, D-flat and the tritone under timpani,
    low brass grinding C against D-flat and a chanted choir; the second phase adds double kicks,
    bells a tritone apart and a choir cluster a semitone wide."""
    bpm, bars = 84, 16
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["Cm", "Db", "Cm", "Cm", "Bbm", "Db", "Cm", "Cm", "Ab", "Db", "Cm", "Bbm", "Db", "Db", "Cm", "Cm"]
    rhythm = np.zeros(length)
    phase = np.zeros(length)
    buzz = []
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        root = n(SHAPES[chord][0])
        place_wrapped(rhythm, timpani(root - 12, 1.4), at, 0.95)
        place_wrapped(rhythm, timpani(root - 12, 0.8), at + 1.5 * beat, 0.6)
        place_wrapped(rhythm, timpani(root - 12, 0.8), at + 2.75 * beat, 0.5)
        for hit, low in ((0, True), (0.75, False), (1.5, True), (2, False), (2.5, False), (3, True), (3.25, False), (3.5, False), (3.75, False)):
            place_wrapped(rhythm, frame_drum(low), at + hit * beat, 0.65 if low else 0.33)
        if bar % 4 == 3:
            for r in range(8):
                place_wrapped(rhythm, war_snare(0.2), at + 2 * beat + r * beat / 4, 0.18 + r * 0.03)
        for k in range(2):
            place_wrapped(rhythm, brass(root - 12, 2 * beat * 0.85, 0.4), at + k * 2 * beat, 0.2)
        kit_bar(rhythm, at, beat, kicks=(0, 0.75, 1.5, 2.5, 2.75), snares=(2,) if bar % 4 != 3 else (),
                hats=[k * 0.5 for k in range(8)], crashes=(0,) if bar % 2 == 0 else (),
                toms=fill(beat) if bar % 4 == 3 else ())
        for k, step in enumerate([0, 0, 1, 0, 0, 6, 0, 1]):
            place_wrapped(rhythm, riff(root + step, beat * 0.45, k != 0), at + k * beat / 2, 0.22)
        for k in range(16):
            place_wrapped(phase, kick(), at + k * beat / 4, 0.45 if k % 4 else 0.7)
        if bar % 2 == 0:
            for v in (root + 24, root + 25, root + 30):
                place_wrapped(phase, choir_voice(v, 8 * beat + 0.6), at, 0.12)
        buzz += [at + q * beat for q in range(4)]
        place_wrapped(phase, bell(n("C3"), 3.5), at, 0.22)
        place_wrapped(phase, bell(n("F#3"), 3.0), at + 2 * beat, 0.16)
        if bar % 2 == 0:
            for v in SHAPES[chord]:
                place_wrapped(phase, brass(n(v) + 24, 8 * beat * 0.9, 1.0), at, 0.05)
    rhythm += hurdy_drone([n("C1"), n("G1")], length_s, buzz) * 0.2
    chant = [("C4", 2), ("Db4", 2), ("C4", 2), ("Bb3", 2), ("C4", 4), ("Eb4", 2), ("Db4", 2),
             ("C4", 2), ("Bb3", 2), ("Ab3", 2), ("Bb3", 2), ("C4", 8),
             ("F4", 2), ("Eb4", 2), ("Db4", 2), ("Eb4", 2), ("F4", 4), ("G4", 2), ("Ab4", 2),
             ("G4", 2), ("F4", 2), ("Eb4", 2), ("Db4", 2), ("C4", 8)]
    check(chant, bars * 4)
    lead = np.zeros(length)
    line(lead, chant, beat, 0.0, choir_voice, 0.3, 0, 0.98, 0.4)
    line(lead, chant, beat, 0.0, choir_voice, 0.2, -12, 0.98, 0.4)
    line(lead, chant, beat, 0.0, organ_lead, 0.12, 12, 0.9, 0.2)
    write("music/grown_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=2.0, wet=0.3, tone=4000), -19), True)
    write("music/grown_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=3.2, wet=0.45, tone=4500), 0.002), -22), True)
    write("music/grown_combat_phase", rms_normalize(loop_reverb(phase, seconds=4.0, wet=0.5, tone=3500), -22), True)


# ---------------------------------------------------------------- the Flooded Crossing

def crossing() -> None:
    """D minor over still water: a glass harmonica, slow lute, drops falling, a low drone."""
    bpm, bars = 60, 16
    beat = 60 / bpm
    bar_s = 4 * beat
    length_s = bars * bar_s
    length = int(length_s * SR)
    chords = ["Dm", "Dm", "Bb", "Bb", "F", "F", "C", "C", "Gm", "Gm", "Dm", "Dm", "Bb", "Gm", "A", "A"]
    base = hurdy_drone([n("D2")], length_s) * 0.12
    pads(base, chords, bar_s, glass, 0.06, 12)
    for i, chord in enumerate(chords):
        tones = [n(v) + 12 for v in SHAPES[chord]]
        for q, k in enumerate([0, 1, 2, 1]):
            place_wrapped(base, lute(tones[k], 2.2), i * bar_s + q * beat, 0.13 if q else 0.18)
    for k in range(26):
        place_wrapped(base, drip(), rng.uniform(0, length_s), rng.uniform(0.05, 0.12))
    write("music/crossing_base", rms_normalize(tape(loop_reverb(base, seconds=4.0, wet=0.5, tone=4500), 0.003), -23), True)
    a = [("D4", 4), ("E4", 2), ("F4", 2), ("A4", 4), ("G4", 2), ("F4", 2), ("E4", 4), ("C4", 4), ("D4", 8),
         ("F4", 3), ("G4", 1), ("A4", 4), ("Bb4", 2), ("A4", 2), ("G4", 4), ("F4", 2), ("E4", 2), ("C#4", 4), ("D4", 8)]
    b = [(None, 4), ("A5", 4), ("G5", 2), ("F5", 2), ("E5", 8), (None, 4), ("D5", 2), ("E5", 2), ("F5", 4), ("C5", 4),
         (None, 4), ("Bb5", 4), ("A5", 4), ("G5", 4), ("E5", 4), ("D5", 8)]
    c = [("A2", 4), ("D3", 4), ("F3", 4), ("E3", 2), ("D3", 2), ("C3", 4), ("D3", 4), ("A2", 8),
         ("Bb2", 4), ("C3", 2), ("D3", 2), ("F3", 4), ("E3", 4), ("D3", 4), ("C#3", 4), ("D3", 8)]
    for part in (a, b, c):
        check(part, bars * 4)
    melody_stem("crossing_melody", [
        (a, beat, [(recorder, 0.26, -12)]),
        (b, beat, [(glass, 0.24, -12)]),
        (c, beat, [(bowed, 0.34, 12)]),
    ], length_s, dict(seconds=4.5, wet=0.55, tone=5000), -25, 0.0025)


# ---------------------------------------------------------------- the Belfry under the Roots

def belfry() -> None:
    """G minor under the earth: an organ drone, a choir, a great bell every two bars."""
    bpm, bars = 50, 16
    beat = 60 / bpm
    bar_s = 4 * beat
    length_s = bars * bar_s
    length = int(length_s * SR)
    chords = ["Gm", "Gm", "Eb", "Eb", "Cm", "Cm", "D", "D", "Gm", "Gm", "Bb", "Bb", "Eb", "Cm", "D", "D"]
    base = np.zeros(length)
    base += hurdy_drone([n("G1"), n("D2")], length_s) * 0.14
    pads(base, chords, bar_s, lambda note, s: organ_lead(note, s), 0.05)
    pads(base, chords, bar_s, choir_voice, 0.07, 12)
    for b in range(0, bars, 2):
        place_wrapped(base, bell(n("G2"), 8.0), b * bar_s, 0.24)
    for b in (3, 7, 11, 15):
        place_wrapped(base, bell(n("D4"), 4.0), b * bar_s + 2 * beat, 0.07)
    write("music/belfry_base", rms_normalize(tape(loop_reverb(base, seconds=5.0, wet=0.55, tone=3200), 0.002), -22), True)
    a = [("G4", 4), ("A4", 2), ("Bb4", 2), ("A4", 4), ("G4", 4), ("Eb4", 4), ("F4", 2), ("G4", 2), ("D4", 8),
         ("Bb4", 3), ("C5", 1), ("D5", 4), ("C5", 2), ("Bb4", 2), ("A4", 4), ("G4", 2), ("F#4", 2), ("A4", 4), ("G4", 8)]
    b = [("G5", 2), (None, 2), ("D5", 2), (None, 2), ("Bb4", 4), (None, 4), ("A4", 2), ("Bb4", 2), ("C5", 2), ("D5", 2),
         ("G4", 8), ("Eb5", 2), (None, 2), ("D5", 2), ("C5", 2), ("Bb4", 4), ("A4", 4), ("F#4", 4), ("G4", 12)]
    c = [("G2", 4), ("Bb2", 4), ("A2", 2), ("G2", 2), ("F#2", 4), ("G2", 8), ("D3", 4), ("Eb3", 2), ("D3", 2), ("C3", 4),
         ("Bb2", 4), ("A2", 4), ("D3", 4), ("C3", 2), ("Bb2", 2), ("A2", 4), ("G2", 8)]
    for part in (a, b, c):
        check(part, bars * 4)
    melody_stem("belfry_melody", [
        (a, beat, [(choir_voice, 0.3, 0), (organ_lead, 0.08, -12)]),
        (b, beat, [(lambda note, s: bell(note, 4.0), 0.2, 0)]),
        (c, beat, [(bowed, 0.36, 12)]),
    ], length_s, dict(seconds=5.0, wet=0.55, tone=4000), -24, 0.002)


# ---------------------------------------------------------------- two more melodies for the older areas

def extend(name: str, bpm: float, beats_per_bar: int, bars: int, movements: list, reverb: dict) -> None:
    """Keeps the stem's own melody as the first movement and adds two after it."""
    path = os.path.join(ROOT, "music", name + ".ogg")
    first, rate = sf.read(path, always_2d=True)
    assert rate == SR
    beat = 60 / bpm
    length_s = bars * beats_per_bar * beat
    span = int(length_s * SR)
    if len(first) > span:
        # Already extended: keep only the original first movement.
        first = first[:span]
    assert abs(len(first) - span) <= 1, (name, len(first), span)
    buffer = np.zeros(3 * len(first))
    seconds = len(first) / SR
    for k, (notes, voices) in enumerate(movements, start=1):
        check(notes, bars * beats_per_bar)
        part = np.zeros(3 * len(first))
        for voice, gain, shift in voices:
            line(part, notes, beat, k * seconds, voice, gain, shift)
        buffer += _level(part, k * len(first), len(first))
    wet = loop_reverb(buffer, **reverb)
    level = np.sqrt(np.mean(first ** 2))
    later = wet[len(first):]
    wet *= level / (np.sqrt(np.mean(later ** 2)) + 1e-9) * 0.95
    out = wet.copy()
    out[:len(first)] += first
    peak = np.max(np.abs(out))
    if peak > 0.89:
        out *= 0.89 / peak
    write("music/" + name, out, True)


def older_areas() -> None:
    # The Thornwood (D minor, 66, 16 bars of 4): a lute and the choir, then a low organ.
    extend("forest_melody", 66, 4, 16, [
        ([(None, 4), ("D4", 2), ("F4", 2), ("A4", 4), ("G4", 4), ("F4", 2), ("E4", 2), ("D4", 4), ("A3", 8),
          ("Bb3", 2), ("D4", 2), ("F4", 4), ("E4", 2), ("D4", 2), ("C#4", 4), ("E4", 4), ("D4", 12)],
         [(lute, 0.3, 0), (choir_voice, 0.08, 0)]),
        ([("A3", 4), ("G3", 2), ("F3", 2), ("E3", 4), ("D3", 4), ("F3", 4), ("G3", 2), ("A3", 2), ("Bb3", 8),
          ("A3", 4), ("F3", 4), ("G3", 2), ("E3", 2), ("C#3", 4), ("D3", 16)],
         [(organ_lead, 0.22, 0), (bowed, 0.12, -12)]),
    ], dict(seconds=3.2, wet=0.45, tone=5000))
    # The ruins (D Dorian, 92, 24 bars of 3): a harpsichord, then a bowed string.
    extend("ruins_melody", 92, 3, 24, [
        ([("D5", 2), ("C5", 1), ("A4", 2), ("G4", 1), ("A4", 3), ("D4", 3), ("F4", 2), ("G4", 1), ("A4", 2), ("C5", 1),
          ("B4", 3), ("G4", 3), ("A4", 2), ("B4", 1), ("C5", 2), ("E5", 1), ("D5", 6), (None, 6), ("F5", 2), ("E5", 1),
          ("D5", 2), ("C5", 1), ("A4", 3), ("G4", 3), ("E4", 2), ("F4", 1), ("G4", 2), ("A4", 1), ("D4", 12)],
         [(harpsichord, 0.3, 0)]),
        ([("D3", 3), ("E3", 3), ("F3", 3), ("A3", 3), ("G3", 6), ("E3", 6), ("F3", 3), ("G3", 3), ("A3", 6),
          ("C4", 3), ("B3", 3), ("A3", 6), ("G3", 3), ("F3", 3), ("E3", 3), ("C3", 3), ("D3", 12)],
         [(bowed, 0.34, 0)]),
    ], dict(seconds=2.6, wet=0.35, tone=6000))
    # The court (D minor, 66, 16 bars of 4): a recorder, then the choir with a bell.
    extend("court_melody", 66, 4, 16, [
        ([("D5", 3), ("C5", 1), ("A4", 4), ("Bb4", 2), ("A4", 2), ("G4", 4), ("F4", 3), ("G4", 1), ("A4", 4), ("E4", 8),
          ("F4", 2), ("G4", 2), ("A4", 4), ("C5", 2), ("Bb4", 2), ("A4", 4), ("G4", 2), ("E4", 2), ("D4", 12)],
         [(recorder, 0.3, 0)]),
        ([("A3", 8), ("Bb3", 4), ("A3", 4), ("G3", 8), ("F3", 8), ("Eb3", 4), ("D3", 4), ("C#3", 8), ("D3", 16)],
         [(choir_voice, 0.3, 12), (lambda note, s: bell(note, 4.0), 0.06, 12)]),
    ], dict(seconds=4.0, wet=0.5, tone=4500))


# ---------------------------------------------------------------- the combat pool
# Fights in the forest and its branches draw one of three themes at random: the hamlet's and
# these two, in the same layout (rhythm, lead, phase-two layer) and as dark: minor, driving.

def dread_combat() -> None:
    """F minor at 136 with a C major dominant: a sawing string ostinato in sixteenths, timpani on
    one and three, a galloping frame drum; a brass and organ line that leans on the leading tone."""
    bpm, bars = 136, 24
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["Fm", "Fm", "Db", "Db", "Bbm", "Bbm", "C", "C", "Fm", "Fm", "Bbm", "Db", "Fm", "Fm", "C", "C",
               "Db", "Db", "C", "C", "Fm", "Bbm", "C", "Fm"]
    rhythm = np.zeros(length)
    phase = np.zeros(length)
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        root = n(SHAPES[chord][0])
        tones = [n(v) + 12 for v in SHAPES[chord]]
        for k in range(16):
            # Root, root, third, root... the saw of a low string section.
            tone = tones[[0, 0, 1, 0, 2, 0, 1, 0][k % 8]]
            place_wrapped(rhythm, spiccato(tone - 12, beat * 0.2), at + k * beat / 4, 0.2 if k % 4 == 0 else 0.13)
        place_wrapped(rhythm, timpani(root - 12, 0.9), at, 0.85)
        place_wrapped(rhythm, timpani(root - 12, 0.7), at + 2 * beat, 0.6)
        for hit, low in ((0, True), (0.75, True), (1, False), (2, True), (2.75, True), (3, False), (3.5, False)):
            place_wrapped(rhythm, frame_drum(low), at + hit * beat, 0.62 if low else 0.36)
        if bar % 4 == 3:
            for q in range(4):
                place_wrapped(rhythm, war_snare(), at + (3 + q * 0.25) * beat, 0.22 + 0.06 * q)
        if bar % 2 == 0:
            for v in SHAPES[chord]:
                place_wrapped(phase, choir_voice(n(v) + 12, 8 * beat + 0.6), at, 0.2)
            place_wrapped(phase, bell(root + 24, 3.0), at, 0.22)
    tune = [("F4", 1), ("Ab4", 1), ("C5", 2), ("Db5", 1), ("C5", 1), ("Bb4", 2), ("Ab4", 1), ("G4", 1), ("F4", 2), ("E4", 4),
            ("F4", 1), ("G4", 1), ("Ab4", 2), ("Bb4", 1), ("Ab4", 1), ("G4", 2), ("Ab4", 1), ("Bb4", 1), ("C5", 2), ("Db5", 4),
            ("F5", 2), ("E5", 1), ("F5", 1), ("Db5", 2), ("C5", 2), ("Bb4", 1), ("C5", 1), ("Db5", 1), ("C5", 1), ("Ab4", 4),
            ("G4", 1), ("Ab4", 1), ("Bb4", 1), ("C5", 1), ("Db5", 2), ("C5", 2), ("Bb4", 1), ("Ab4", 1), ("G4", 1), ("E4", 1), ("F4", 4),
            ("C5", 1), ("Db5", 1), ("E5", 2), ("F5", 1), ("E5", 1), ("Db5", 2), ("C5", 1), ("Bb4", 1), ("Ab4", 2), ("G4", 4),
            ("Ab4", 1), ("C5", 1), ("F5", 2), ("E5", 1), ("Db5", 1), ("C5", 2), ("Db5", 1), ("C5", 1), ("Bb4", 1), ("G4", 1), ("F4", 4)]
    check(tune, bars * 4)
    lead = np.zeros(length)
    line(lead, tune, beat, 0.0, lambda note, s: brass(note, s, 0.75), 0.24, -12, 0.9, 0.1)
    line(lead, tune, beat, 0.0, organ_lead, 0.22, 0, 0.9, 0.1)
    write("music/dread_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=1.7, wet=0.24, tone=4600), -20), True)
    write("music/dread_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=2.4, wet=0.36, tone=5000), 0.0015), -22), True)
    write("music/dread_combat_phase", rms_normalize(loop_reverb(phase, seconds=3.4, wet=0.5, tone=3800), -23), True)


def siege_combat() -> None:
    """D minor at 140, harmonic minor's A major pulling home: a war drum march with snare on two
    and four, a buzzing drone, a harpsichord in eighths; strings and brass carry the line."""
    bpm, bars = 140, 24
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["Dm", "Dm", "Bb", "Bb", "Gm", "Gm", "A", "A", "Dm", "Dm", "F", "C", "Bb", "Gm", "A", "A",
               "Dm", "Bb", "Gm", "A", "Dm", "Gm", "A", "Dm"]
    rhythm = np.zeros(length)
    phase = np.zeros(length)
    buzz = []
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        root = n(SHAPES[chord][0])
        tones = [n(v) + 12 for v in SHAPES[chord]] + [root + 24]
        for k in range(8):
            place_wrapped(rhythm, harpsichord(tones[[0, 3, 1, 3, 2, 3, 1, 3][k]], 0.45), at + k * beat / 2, 0.12)
        place_wrapped(rhythm, timpani(root - 12, 0.8), at, 0.8)
        for hit in (0, 0.5, 1.5, 2, 2.5):
            place_wrapped(rhythm, frame_drum(True), at + hit * beat, 0.55)
        place_wrapped(rhythm, war_snare(), at + 1 * beat, 0.42)
        place_wrapped(rhythm, war_snare(), at + 3 * beat, 0.48)
        if bar % 2 == 1:
            place_wrapped(rhythm, war_snare(), at + 3.5 * beat, 0.3)
        buzz += [at + q * beat for q in range(4)]
        if bar % 2 == 0:
            for v in SHAPES[chord]:
                place_wrapped(phase, choir_voice(n(v) + 12, 8 * beat + 0.6), at, 0.2)
            place_wrapped(phase, bowed(root + 12, 8 * beat), at, 0.14)
    rhythm += hurdy_drone([n("D2"), n("A2")], length_s, buzz) * 0.18
    tune = [("D5", 2), ("A4", 1), ("Bb4", 1), ("C5", 2), ("A4", 2), ("Bb4", 1), ("A4", 1), ("G4", 1), ("F4", 1), ("E4", 4),
            ("F4", 1), ("G4", 1), ("A4", 2), ("Bb4", 2), ("C5", 2), ("D5", 1), ("C5", 1), ("Bb4", 1), ("A4", 1), ("C#5", 4),
            ("D5", 1), ("E5", 1), ("F5", 2), ("E5", 1), ("D5", 1), ("C#5", 2), ("D5", 1), ("A4", 1), ("Bb4", 2), ("A4", 4),
            ("G4", 1), ("A4", 1), ("Bb4", 2), ("A4", 1), ("G4", 1), ("F4", 2), ("E4", 1), ("F4", 1), ("G4", 1), ("E4", 1), ("D4", 4),
            ("A5", 2), ("G5", 1), ("F5", 1), ("E5", 2), ("D5", 2), ("C#5", 1), ("D5", 1), ("E5", 1), ("C#5", 1), ("A4", 4),
            ("Bb4", 1), ("D5", 1), ("G5", 2), ("F5", 1), ("E5", 1), ("D5", 2), ("C#5", 1), ("D5", 1), ("E5", 1), ("C#5", 1), ("D5", 4)]
    check(tune, bars * 4)
    lead = np.zeros(length)
    line(lead, tune, beat, 0.0, lambda note, s: brass(note, s, 0.7), 0.26, 0, 0.9, 0.1)
    line(lead, tune, beat, 0.0, bowed, 0.2, -12, 0.95, 0.2)
    write("music/siege_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=1.6, wet=0.24, tone=5000), -20), True)
    write("music/siege_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=2.2, wet=0.35, tone=5200), 0.0015), -22), True)
    write("music/siege_combat_phase", rms_normalize(loop_reverb(phase, seconds=3.2, wet=0.5, tone=3800), -23), True)


# ---------------------------------------------------------------- the last boss, a second Gatekeeper

def abyss_combat() -> None:
    """The one who went, at the summit: B Locrian at 152, the most hostile thing in the game. Low
    strings saw sixteenths between the root, the flat second and the tritone; timpani hit off the
    beat; a distorted tritone drone; a heartbeat on every bar. Brass and organ scream a line that
    leans on C against B and falls by tritones, with high strings in tremolo over it. The second
    phase adds a choir holding B, C and F together and bells a tritone apart. Under all of it a
    kit: four bars of blast (kick and snare trading eighths, a crash on every bar), four of
    double kicks in sixteenths with the snare on two and four, and a fuzzed riff in sixteenths;
    the second phase doubles the crashes and throws tom falls in."""
    bpm, bars = 152, 24
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["Bm", "Bm", "C", "C", "Bdim", "Bdim", "F", "F", "Bm", "C", "Bm", "C",
               "G", "G", "F", "F", "Bm", "Bm", "C", "C", "Bdim", "F", "Bdim", "Bm"]
    rhythm = np.zeros(length)
    phase = np.zeros(length)
    buzz = []
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        root = n(SHAPES[chord][0])
        # Root, root, flat second, root, root, tritone, root, flat second.
        steps = [0, 0, 1, 0, 0, 6, 0, 1]
        for k in range(16):
            place_wrapped(rhythm, spiccato(root + 12 + steps[k % 8], beat * 0.2), at + k * beat / 4,
                          0.24 if k % 4 == 0 else (0.19 if k % 8 == 6 else 0.12))
        for hit, strength in ((0, 0.95), (1.5, 0.7), (2.5, 0.75), (3.5, 0.65)):
            place_wrapped(rhythm, timpani(root - 12, 0.8), at + hit * beat, strength)
        for hit, low in ((0, True), (0.5, False), (1, True), (2, True), (2.5, False), (3, True), (3.25, False), (3.75, False)):
            place_wrapped(rhythm, frame_drum(low), at + hit * beat, 0.62 if low else 0.34)
        if bar % 8 < 4:
            kit_bar(rhythm, at, beat, kicks=[k * 0.5 for k in range(8)], snares=[k * 0.5 + 0.25 for k in range(8)],
                    crashes=(0,), gain=0.85)
        else:
            kit_bar(rhythm, at, beat, kicks=[k * 0.25 for k in range(16)], snares=(1, 3),
                    hats=[k * 0.5 for k in range(8)], crashes=(0,) if bar % 2 == 0 else (), gain=0.8)
        for k in range(16):
            place_wrapped(rhythm, riff(root + 12 + steps[k % 8] - 12, beat * 0.22, True), at + k * beat / 4,
                          0.2 if k % 4 == 0 else 0.14)
        place_wrapped(phase, crash(), at, 0.3)
        place_wrapped(phase, crash(), at + 2 * beat, 0.2)
        if bar % 2 == 1:
            for b, note in fill(beat, 2.0):
                place_wrapped(phase, tom(note), at + b * beat, 0.5)
        # A heartbeat under it all.
        place_wrapped(rhythm, low_drum(), at, 0.5)
        place_wrapped(rhythm, low_drum(), at + 0.3 * beat, 0.36)
        if bar % 4 == 3:
            for r in range(16):
                place_wrapped(rhythm, war_snare(0.18), at + r * beat / 4, 0.12 + r * 0.025)
        buzz += [at + q * beat for q in range(4)]
        if bar % 2 == 0:
            for v in ("B4", "C5", "F5"):
                place_wrapped(phase, choir_voice(n(v), 8 * beat + 0.6), at, 0.18)
            place_wrapped(phase, brass(root, 8 * beat * 0.9, 1.0), at, 0.12)
        place_wrapped(phase, bell(n("B3"), 2.5), at, 0.2)
        place_wrapped(phase, bell(n("F4"), 2.2), at + 2 * beat, 0.16)
    drone = hurdy_drone([n("B0"), n("F1")], length_s, buzz)
    rhythm += np.tanh(drone * 3.0) * 0.16
    tune = [("B4", 1), ("C5", 1), ("F5", 2), ("E5", 1), ("D5", 1), ("C5", 2),
            ("B4", 1), ("A#4", 1), ("B4", 2), ("F4", 4),
            ("D5", 1), ("C5", 1), ("B4", 1), ("A#4", 1), ("B4", 2), ("F5", 2),
            ("G5", 1), ("F5", 1), ("E5", 1), ("D5", 1), ("C5", 4),
            ("F5", 1), ("E5", 1), ("F5", 1), ("G5", 1), ("F5", 2), ("C5", 2),
            ("B4", 2), ("C5", 1), ("D5", 1), ("C5", 2), ("B4", 2),
            ("B5", 2), ("A#5", 1), ("G5", 1), ("F5", 2), ("C5", 2),
            ("D5", 1), ("C5", 1), ("B4", 1), ("C5", 1), ("F4", 4),
            ("B4", 1), ("D5", 1), ("F5", 1), ("B5", 1), ("C6", 2), ("B5", 2),
            ("F5", 1), ("E5", 1), ("D5", 1), ("C5", 1), ("B4", 4),
            ("C5", 1), ("B4", 1), ("A#4", 1), ("B4", 1), ("F5", 2), ("E5", 2),
            ("D5", 1), ("C5", 1), ("B4", 2), ("B4", 4)]
    check(tune, bars * 4)
    lead = np.zeros(length)
    line(lead, tune, beat, 0.0, lambda note, s: brass(note, s, 0.85), 0.26, -12, 0.9, 0.08)
    line(lead, tune, beat, 0.0, organ_lead, 0.2, 0, 0.9, 0.08)
    line(lead, tune, beat, 0.0, tremolo, 0.1, 12, 0.98, 0.1)
    write("music/abyss_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=1.5, wet=0.22, tone=4800), -19), True)
    write("music/abyss_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=2.0, wet=0.32, tone=5200), 0.002), -21), True)
    write("music/abyss_combat_phase", rms_normalize(loop_reverb(phase, seconds=3.6, wet=0.5, tone=3600), -22), True)


def gate_combat() -> None:
    """The Gatekeeper's theme: D minor with Phrygian E flat at 126, a 16th-note ostinato, timpani
    and war snare under a synth-brass melody, driven by a kit (kick on the off-beats, snare on two
    and four, crashes and tom falls) and a fuzzed riff on the root and its flat second. Phase two
    adds a chanting choir, bells, double kicks and a brass cluster a semitone wide. (Moved here
    from generate_audio.py so it shares the boss kit.)"""
    bpm, bars = 126, 16
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["Dm", "Dm", "Eb", "Eb", "Dm", "C", "Bb", "Eb", "Dm", "Dm", "Gm", "Gm", "Eb", "Eb", "A", "A"]
    chords = {"Dm": ["D3", "F3", "A3"], "Eb": ["Eb3", "G3", "Bb3"], "C": ["C3", "E3", "G3"],
              "Bb": ["Bb2", "D3", "F3"], "Gm": ["G2", "Bb2", "D3"], "A": ["A2", "C#3", "E3"]}
    rhythm = np.zeros(length)
    extra = np.zeros(length)
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        root = n(chords[chord][0]) - 12
        for k in range(16):
            step = [0, 0, 0, 1, 0, 0, -2, 0][k % 8]
            note = root + {1: 1, -2: -2}.get(step, 0)
            place_wrapped(rhythm, arp_pluck(note, beat * 0.3), at + k * beat / 4, 0.32 if k % 4 == 0 else 0.2)
        place_wrapped(rhythm, timpani(root + 12, 1.2), at, 0.9)
        place_wrapped(rhythm, timpani(root + 12, 0.8), at + 2 * beat, 0.6)
        for hit in (1, 3):
            place_wrapped(rhythm, war_snare(), at + hit * beat, 0.45)
        place_wrapped(rhythm, war_snare(0.15), at + 3.75 * beat, 0.2)
        kit_bar(rhythm, at, beat, kicks=(0, 0.75, 1.5, 2, 2.75), snares=(1, 3) if bar % 4 != 3 else (1,),
                hats=[k * 0.5 for k in range(8)], crashes=(0,) if bar % 4 == 0 else (),
                toms=fill(beat, 2.0) if bar % 4 == 3 else ())
        for k in range(8):
            step = [0, 0, 0, 1, 0, 0, -2, 0][k]
            place_wrapped(rhythm, riff(root + 12 + step, beat * 0.45, k % 4 != 0), at + k * beat / 2, 0.2)
        for k in range(16):
            place_wrapped(extra, kick(), at + k * beat / 4, 0.4 if k % 4 else 0.62)
        place_wrapped(extra, brass(root + 13, 4 * beat * 0.9, 0.7), at, 0.07)
        if bar % 2 == 0:
            for v in chords[chord]:
                place_wrapped(rhythm, pad_voice(n(v), 8 * beat + 0.6, 1500, 10), at, 0.12)
                place_wrapped(extra, choir_voice(n(v) + 12, 8 * beat + 0.8), at, 0.2)
            place_wrapped(extra, clang(midi(root + 24), 2.5, 0.6, 1.2), at, 0.25)
    tune = [("A4", 2), ("D5", 1), ("F5", 1), ("E5", 1.5), ("D5", .5), ("C5", 1), ("D5", 1),
            ("Eb5", 2), ("G5", 1), ("Bb5", 1), ("G5", 1), ("F5", 1), ("Eb5", 1), ("D5", 1),
            ("D5", 2), ("A4", 1), ("D5", 1), ("E5", 1.5), ("D5", .5), ("C5", 2),
            ("D5", 2), ("F5", 1), ("Bb5", 1), ("G5", 2), ("F5", 1), ("Eb5", 1),
            ("A5", 2), ("G5", .5), ("F5", .5), ("E5", 1), ("F5", 1), ("E5", 1), ("D5", 2),
            ("G5", 1.5), ("A5", .5), ("Bb5", 1), ("A5", 1), ("G5", 2), ("D5", 2),
            ("Eb5", 1), ("F5", 1), ("G5", 1), ("Bb5", 1), ("Bb5", 2), ("G5", 2),
            ("C#5", 1), ("E5", 1), ("A5", 1), ("G5", 1), ("F5", 1), ("E5", 1), ("D5", 1), ("C#5", 1)]
    lead = np.zeros(length)
    at = 0.0
    for name, beats in tune:
        place_wrapped(lead, brass(n(name) - 12, beats * beat * 0.92), at, 0.36)
        at += beats * beat
    assert abs(at - length_s) < 1e-6, (at, length_s)
    write("music/court_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=1.8, wet=0.25, tone=4000), -20), True)
    write("music/court_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=2.4, wet=0.35, tone=5000), 0.0015), -22), True)
    write("music/court_combat_phase", rms_normalize(loop_reverb(extra, seconds=3.5, wet=0.5, tone=4000), -23), True)


def warden_combat() -> None:
    """A second theme for the Gatekeeper: E Phrygian dominant at 112, a march that limps in
    3 + 3 + 2. A kit stamping the limp (doubled kicks on each group, snares between), a fuzzed
    riff on the root with the flat second and the tritone, frame drums and timpani, a
    harpsichord in eighths, low brass and a buzzing drone; organ and brass carry a line that bends
    between F and G-sharp. The second phase brings in a choir, double kicks and a semitone cluster."""
    bpm, bars = 112, 16
    beat = 60 / bpm
    length_s = bars * 4 * beat
    length = int(length_s * SR)
    harmony = ["E", "E", "F", "F", "E", "E", "Dm", "Dm", "Am", "Am", "F", "F", "G", "F", "E", "E"]
    rhythm = np.zeros(length)
    phase = np.zeros(length)
    buzz = []
    for bar, chord in enumerate(harmony):
        at = bar * 4 * beat
        root = n(SHAPES[chord][0])
        tones = [n(v) + 12 for v in SHAPES[chord]] + [root + 24]
        for k in range(8):
            place_wrapped(rhythm, harpsichord(tones[[0, 2, 1, 3, 2, 1, 3, 2][k]], 0.5), at + k * beat / 2, 0.11)
        for hit in (0, 1.5, 3):
            place_wrapped(rhythm, frame_drum(True), at + hit * beat, 0.62)
        for hit in (0.5, 1, 2, 2.5, 3.5):
            place_wrapped(rhythm, frame_drum(False), at + hit * beat, 0.32)
        place_wrapped(rhythm, timpani(root - 12, 0.9), at, 0.8)
        place_wrapped(rhythm, timpani(root - 12, 0.6), at + 3 * beat, 0.5)
        place_wrapped(rhythm, war_snare(), at + 3.5 * beat, 0.3)
        for k in range(2):
            place_wrapped(rhythm, brass(root - 12, 2 * beat * 0.85, 0.5), at + k * 2 * beat, 0.16)
        kit_bar(rhythm, at, beat, kicks=(0, 0.25, 1.5, 1.75, 3, 3.25), snares=(1, 2.5) if bar % 4 != 3 else (1,),
                hats=[k * 0.5 for k in range(8)], crashes=(0,) if bar % 4 == 0 else (),
                toms=fill(beat, 2.0) if bar % 4 == 3 else ())
        for k, step in zip((0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5), [0, 0, 0, 1, 0, 0, 6, 0]):
            place_wrapped(rhythm, riff(root + step, beat * 0.45, k not in (0, 1.5, 3)), at + k * beat, 0.2)
        for k in range(16):
            place_wrapped(phase, kick(), at + k * beat / 4, 0.4 if k % 4 else 0.65)
        place_wrapped(phase, choir_voice(root + 25, 4 * beat + 0.4), at, 0.08)
        buzz += [at + q * beat for q in range(4)]
        if bar % 2 == 0:
            for v in SHAPES[chord]:
                place_wrapped(phase, choir_voice(n(v) + 12, 8 * beat + 0.6), at, 0.2)
    rhythm += hurdy_drone([n("E1"), n("B1")], length_s, buzz) * 0.17
    tune = [("E5", 2), ("F5", 1), ("G#5", 1), ("A5", 2), ("G#5", 2),
            ("F5", 1), ("E5", 1), ("D5", 1), ("F5", 1), ("E5", 4),
            ("E5", 1), ("F5", 1), ("E5", 1), ("D5", 1), ("C5", 2), ("B4", 2),
            ("C5", 1), ("D5", 1), ("C5", 1), ("B4", 1), ("A4", 4),
            ("A4", 1), ("C5", 1), ("E5", 2), ("F5", 1), ("E5", 1), ("D5", 2),
            ("C5", 1), ("D5", 1), ("E5", 1), ("F5", 1), ("E5", 4),
            ("G5", 2), ("F5", 1), ("E5", 1), ("D5", 2), ("F5", 2),
            ("E5", 1), ("F5", 1), ("G#5", 1), ("F5", 1), ("E5", 4)]
    check(tune, bars * 4)
    lead = np.zeros(length)
    line(lead, tune, beat, 0.0, organ_lead, 0.26, 0, 0.9, 0.1)
    line(lead, tune, beat, 0.0, lambda note, s: brass(note, s, 0.65), 0.16, -12, 0.9, 0.1)
    write("music/warden_combat_rhythm", rms_normalize(loop_reverb(rhythm, seconds=1.8, wet=0.26, tone=4800), -20), True)
    write("music/warden_combat_lead", rms_normalize(tape(loop_reverb(lead, seconds=2.4, wet=0.36, tone=5200), 0.0015), -22), True)
    write("music/warden_combat_phase", rms_normalize(loop_reverb(phase, seconds=3.4, wet=0.5, tone=3800), -23), True)


# ---------------------------------------------------------------- two scores for anywhere

def embers() -> None:
    """A minor at 62, after a fight: a lute picking quarter notes over low pads, the glass
    harmonica now and then; a recorder, a harpsichord and low strings take the three movements."""
    bpm, bars = 62, 16
    beat = 60 / bpm
    bar_s = 4 * beat
    length_s = bars * bar_s
    length = int(length_s * SR)
    chords = ["Am", "Am", "F", "F", "C", "C", "G", "G", "Am", "Am", "Dm", "Dm", "F", "G", "Am", "Am"]
    base = np.zeros(length)
    pads(base, chords, bar_s, lambda note, s: pad_voice(note, s, 800, 7), 0.09)
    for i, chord in enumerate(chords):
        tones = [n(v) + 12 for v in SHAPES[chord]] + [n(SHAPES[chord][0]) + 24]
        for q, k in enumerate([0, 2, 1, 3]):
            place_wrapped(base, lute(tones[k], 1.8), i * bar_s + q * beat, 0.16 if q == 0 else 0.11)
        if i % 4 == 2:
            place_wrapped(base, glass(tones[3] + 12, 3.0), i * bar_s + 2 * beat, 0.05)
    write("music/embers_base", rms_normalize(tape(loop_reverb(base, seconds=3.2, wet=0.42, tone=4400), 0.0025), -22), True)
    a = [("E4", 3), ("D4", 1), ("C4", 2), ("B3", 2), ("A3", 4), ("E4", 4),
         ("F4", 3), ("E4", 1), ("D4", 2), ("C4", 2), ("D4", 4), ("A3", 4),
         ("C4", 2), ("D4", 2), ("E4", 2), ("G4", 2), ("F4", 3), ("E4", 1), ("D4", 4),
         ("E4", 2), ("D4", 2), ("C4", 2), ("B3", 2), ("A3", 8)]
    b = [(None, 4), ("A4", 2), ("G4", 2), ("F4", 4), ("E4", 4),
         (None, 4), ("D4", 2), ("E4", 2), ("F4", 4), ("A4", 4),
         ("G4", 4), ("E4", 2), ("C4", 2), ("D4", 4), ("B3", 4),
         ("C4", 2), ("B3", 2), ("A3", 4), (None, 8)]
    c = [("A2", 4), ("C3", 4), ("F2", 4), ("A2", 4), ("C3", 4), ("E3", 4), ("G2", 4), ("B2", 4),
         ("A2", 4), ("E3", 4), ("D3", 4), ("F3", 4), ("D3", 2), ("E3", 2), ("G2", 4), ("A2", 8)]
    for part in (a, b, c):
        check(part, bars * 4)
    melody_stem("embers_melody", [
        (a, beat, [(recorder, 0.28, 0), (lute, 0.14, -12)]),
        (b, beat, [(harpsichord, 0.3, 0), (glass, 0.07, 12)]),
        (c, beat, [(bowed, 0.34, 12)]),
    ], length_s, dict(seconds=3.4, wet=0.44, tone=4600), -24, 0.002)


def hollow() -> None:
    """D Dorian at 54, wide and empty: low bowed drones, a bell every other bar, drops falling
    into still water; strings, glass and a slow harpsichord take the three movements."""
    bpm, bars = 54, 16
    beat = 60 / bpm
    bar_s = 4 * beat
    length_s = bars * bar_s
    length = int(length_s * SR)
    chords = ["Dm", "Dm", "G", "G", "Dm", "Dm", "Am", "Am", "F", "F", "C", "C", "G", "G", "Dm", "Dm"]
    base = np.zeros(length)
    pads(base, chords, bar_s, lambda note, s: pad_voice(note, s, 600, 5), 0.1)
    pads(base, chords, bar_s, lambda note, s: bowed(note - 12, s), 0.06, 0, 2)
    for i, chord in enumerate(chords):
        if i % 2 == 0:
            place_wrapped(base, bell(n(SHAPES[chord][0]) + 24, 5.0), i * bar_s, 0.07)
        for k in range(2):
            place_wrapped(base, drip(), i * bar_s + rng.uniform(0.2, 3.6) * beat, 0.05)
    write("music/hollow_base", rms_normalize(tape(loop_reverb(base, seconds=4.6, wet=0.5, tone=3800), 0.003), -23), True)
    a = [("D4", 4), ("F4", 2), ("E4", 2), ("D4", 4), ("A3", 4),
         ("B3", 4), ("C4", 2), ("D4", 2), ("E4", 4), ("C4", 4),
         ("F4", 4), ("E4", 2), ("D4", 2), ("C4", 4), ("A3", 4),
         ("G3", 2), ("A3", 2), ("B3", 4), ("D4", 8)]
    b = [(None, 8), ("A4", 4), ("G4", 4),
         ("F4", 2), ("E4", 2), ("D4", 4), (None, 8),
         ("C5", 4), ("B4", 2), ("A4", 2), ("G4", 4), ("E4", 4),
         ("F4", 4), ("E4", 4), ("D4", 8)]
    c = [("D3", 8), ("F3", 8), ("G3", 8), ("E3", 8), ("F3", 8), ("C3", 8), ("G2", 8), ("D3", 8)]
    for part in (a, b, c):
        check(part, bars * 4)
    melody_stem("hollow_melody", [
        (a, beat, [(bowed, 0.32, 0)]),
        (b, beat, [(glass, 0.12, 0), (harpsichord, 0.16, -12)]),
        (c, beat, [(bowed, 0.3, 12), (pad_voice_slow, 0.1, 24)]),
    ], length_s, dict(seconds=4.8, wet=0.52, tone=3800), -24, 0.0025)


def pad_voice_slow(note: int, seconds: float) -> np.ndarray:
    return pad_voice(note, seconds, 700, 6)


if __name__ == "__main__":
    only = sys.argv[1:]
    for step in [barrows, grave_combat, hamlet, hamlet_combat, grown_combat, crossing, belfry, older_areas,
                 dread_combat, siege_combat, abyss_combat, gate_combat, warden_combat, embers, hollow]:
        if not only or step.__name__ in only:
            step()
