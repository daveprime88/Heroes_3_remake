"""Text notation for melodies and chords, and simple voice leading.

Times and durations are in quarter-note beats. Pitches are MIDI note numbers.

Melody text is a list of tokens separated by spaces:

    D4:1.5 A4:.5 B4:2 | r:1 F#4+A4:1>

* ``PITCH:DUR`` plays one note. ``r:DUR`` is a rest.
* ``P1+P2:DUR`` plays a chord.
* A trailing ``>`` accents the note, ``.`` makes it staccato (half length),
  ``~`` ties it into the next note (legato overlap, no new attack gap) and
  ``_`` softens it.
* ``|`` marks a bar line. When ``bar`` is given, :func:`seq` checks that each
  bar adds up to that many beats, which catches typing mistakes.
"""

from __future__ import annotations

import itertools
import re
from dataclasses import dataclass

PITCH_CLASSES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def pitch(name: str) -> int:
    """Return the MIDI number for a name such as ``C#4`` or ``Bb2`` (C4 = 60)."""
    m = re.fullmatch(r"([A-G])([#b]*)(-?\d)", name)
    if not m:
        raise ValueError(f"bad pitch name: {name!r}")
    pc = PITCH_CLASSES[m.group(1)] + m.group(2).count("#") - m.group(2).count("b")
    return 12 * (int(m.group(3)) + 1) + pc


NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "G#", "A", "Bb", "B"]


def name(p: int) -> str:
    """Return a pitch name such as ``Bb3`` for a MIDI number."""
    return f"{NAMES[p % 12]}{p // 12 - 1}"


@dataclass
class Note:
    t: float
    d: float
    p: int
    v: int = 80
    accent: bool = False
    soft: bool = False
    tie: bool = False


def seq(text: str, start: float = 0.0, bar: float | None = None, transpose: int = 0,
        vel: int = 80) -> list[Note]:
    """Parse melody text into notes that start at beat ``start``."""
    notes: list[Note] = []
    t = start
    bar_start = start
    for tok in text.split():
        if tok == "|":
            if bar is not None and abs((t - bar_start) - bar) > 1e-6:
                raise ValueError(f"bar ending at beat {t} has {t - bar_start} beats, expected {bar}: {text!r}")
            bar_start = t
            continue
        head, dur_txt = tok.split(":")
        flags = ""
        while dur_txt and dur_txt[-1] in ">._~":
            flags += dur_txt[-1]
            dur_txt = dur_txt[:-1]
        dur = float(eval(dur_txt, {"__builtins__": {}}))  # allows "1/3"
        if head != "r":
            length = dur * (0.5 if "." in flags else 1.0)
            for name in head.split("+"):
                notes.append(Note(t, length, pitch(name) + transpose, vel,
                                  accent=">" in flags, soft="_" in flags, tie="~" in flags))
        t += dur
    if bar is not None and t > bar_start and abs((t - bar_start) - bar) > 1e-6:
        raise ValueError(f"last bar has {t - bar_start} beats, expected {bar}: {text!r}")
    return notes


def length(notes: list[Note]) -> float:
    return max((n.t + n.d for n in notes), default=0.0)


# --- Chords ---------------------------------------------------------------

CHORD_QUALITIES = {
    "": (0, 4, 7), "m": (0, 3, 7), "dim": (0, 3, 6), "aug": (0, 4, 8),
    "7": (0, 4, 7, 10), "maj7": (0, 4, 7, 11), "m7": (0, 3, 7, 10),
    "m7b5": (0, 3, 6, 10), "sus4": (0, 5, 7), "sus2": (0, 2, 7),
    "add9": (0, 4, 7, 14), "madd9": (0, 3, 7, 14), "6": (0, 4, 7, 9),
    "m6": (0, 3, 7, 9), "9": (0, 4, 7, 10, 14), "maj9": (0, 4, 7, 11, 14),
    "7sus4": (0, 5, 7, 10), "5": (0, 7),
}


@dataclass
class Chord:
    root: int                 # pitch class 0-11
    intervals: tuple[int, ...]
    bass: int                 # pitch class of the bass note
    t: float = 0.0
    d: float = 4.0

    @property
    def pcs(self) -> set[int]:
        return {(self.root + i) % 12 for i in self.intervals}


def chord(symbol: str) -> Chord:
    """Parse a chord symbol such as ``Bm7``, ``E/D`` or ``Asus4``."""
    m = re.fullmatch(r"([A-G][#b]?)([a-z0-9#]*)(?:/([A-G][#b]?))?", symbol)
    if not m:
        raise ValueError(f"bad chord symbol: {symbol!r}")
    root = pitch(m.group(1) + "0") % 12
    quality = m.group(2)
    if quality not in CHORD_QUALITIES:
        raise ValueError(f"unknown chord quality {quality!r} in {symbol!r}")
    bass = pitch(m.group(3) + "0") % 12 if m.group(3) else root
    return Chord(root, CHORD_QUALITIES[quality], bass)


def progression(text: str, start: float = 0.0) -> list[Chord]:
    """Parse ``"D:4 E/D:4 Bm7:2 G:2"`` into timed chords. ``|`` is ignored."""
    out = []
    t = start
    for tok in text.split():
        if tok == "|":
            continue
        sym, dur = tok.split(":")
        c = chord(sym)
        c.t, c.d = t, float(dur)
        out.append(c)
        t += float(dur)
    return out


def chord_at(chords: list[Chord], t: float) -> Chord:
    for c in chords:
        if c.t <= t + 1e-9 < c.t + c.d:
            return c
    return chords[-1]


def voice(c: Chord, low: int, high: int, n: int, prev: list[int] | None = None) -> list[int]:
    """Choose ``n`` chord tones between ``low`` and ``high`` with smooth voice leading.

    The voicing keeps the third (when the chord has one) and the root, avoids
    seconds below C4 and prefers the smallest total movement from ``prev``.
    """
    # If the range is too narrow for a full voicing, widen it a step at a time.
    for widen in range(0, 7):
        found = _voice(c, low - widen, high + widen, n, prev, strict=widen < 3)
        if found:
            return found
    raise ValueError(f"no voicing for chord root {c.root} in {low}-{high} with {n} notes")


def _voice(c: Chord, low: int, high: int, n: int, prev: list[int] | None,
           strict: bool) -> list[int] | None:
    cands = [p for p in range(low, high + 1) if p % 12 in c.pcs]
    third = {(c.root + i) % 12 for i in c.intervals if i in (3, 4)}
    best, best_cost = None, float("inf")
    for combo in itertools.combinations(cands, n):
        pcs = {p % 12 for p in combo}
        if strict and third and not (third & pcs):
            continue
        if n >= 3 and c.root not in pcs:
            continue
        gaps = [b - a for a, b in zip(combo, combo[1:])]
        if any(g < 3 and a < 60 for g, a in zip(gaps, combo)):
            continue
        if any(g > 9 for g in gaps[1:]):
            continue
        cost = 0.0
        if prev:
            for p in combo:
                cost += min(abs(p - q) for q in prev)
        else:
            cost += abs(sum(combo) / n - (low + high) / 2)
        cost += 0.3 * sum(1 for g in gaps if g <= 2)
        if cost < best_cost:
            best, best_cost = list(combo), cost
    return best


def bass_pitch(c: Chord, low: int, high: int) -> int:
    for p in range(low, high + 1):
        if p % 12 == c.bass:
            return p
    raise ValueError("bass range too narrow")
