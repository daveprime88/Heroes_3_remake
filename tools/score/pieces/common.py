"""Shared themes, orchestra seating and accompaniment patterns.

All four music tracks and the musical effects grow from one idea, the
lantern motif. See ``README.md`` for how each track transforms it.
"""

from __future__ import annotations

from engine import Part
from notation import Chord, Note, bass_pitch, progression, seq, voice

# The lantern motif, in D major and 4/4. Bars 1-2 are the core: a rising
# fifth and sixth (D A B, "a light is lit"), then a fluttering turn through
# G sharp, the raised fourth, which stands for the moths (A G# A F# E).
# Bars 3-8 complete an eight-bar theme that ends on the home note.
LANTERN_THEME = (
    "D4:1.5 A4:.5 B4:2 | A4:.5 G#4:.5 A4:.5 F#4:.5 E4:2 | D4:1.5 A4:.5 B4:1 D5:1 | "
    "C#5:1.5 B4:.5 A4:2 | F#4:1.5 E4:.5 D4:1 B3:1 | D4:1 E4:1 F#4:1 A4:1 | "
    "G4:1.5 F#4:.5 E4:1 C#4:.5 E4:.5 | D4:4"
)
LANTERN_CHORDS = ("D:2 G/D:2 | E/D:4 | Bm7:2 Gmaj7:2 | F#m7:2 Asus4:1 A:1 | Gmaj7:2 Em7:2 | "
                  "Bm:2 D/A:2 | Em7:2 A7:2 | D:4")

# The moth flutter on its own, used as a sparkle figure on celesta or flute.
FLUTTER = "A5:.25 G#5:.25 A5:.25 F#5:.25"


def _make(kw: dict, name: str, program: int, **defaults) -> Part:
    """Build a part from seating defaults; keyword arguments override them."""
    kw = dict(kw)
    return Part(kw.pop("name", name), kw.pop("program", program), **{**defaults, **kw})


# Gains bring each preset to a common level. MuseScore_General renders
# plucked and struck presets 10-15 dB quieter than sustained ones, measured
# with ``render.py --stems``.
#
# Seating: violins on the left, cellos and basses on the right, winds in the
# middle and brass and percussion further back (more reverb, less treble).
#
# The effects in ``effects.py`` use these factories too, so a change to a
# default here changes the effects. The music adds its section layers with
# :func:`orchestra` instead.
def violins(**kw) -> Part:
    return _make(kw, "violins", 48, expressive=True, pan=-0.45, reverb=0.32, legato=0.08,
                swell=0.10, hp=180)


def violins2(**kw) -> Part:
    return _make(kw, "violins2", 49, expressive=True, pan=-0.2, reverb=0.32, legato=0.08,
                swell=0.06, hp=160)


def violas(**kw) -> Part:
    return _make(kw, "violas", 49, expressive=True, pan=0.15, reverb=0.32, legato=0.06,
                hp=120)


def cellos(**kw) -> Part:
    return _make(kw, "cellos", 42, expressive=True, pan=0.4, reverb=0.3, legato=0.08,
                swell=0.10, hp=55)


def basses(**kw) -> Part:
    return _make(kw, "basses", 43, expressive=True, pan=0.55, gain_db=4, reverb=0.28, legato=0.05,
                hp=32, lp=2500)


def tremolo(**kw) -> Part:
    """Bowed tremolo for the upper strings, a shimmer under fog and swells."""
    return _make(kw, "tremolo", 44, expressive=True, pan=-0.35, gain_db=6, reverb=0.4, legato=0.1,
                 hp=200)


def flute(**kw) -> Part:
    return _make(kw, "flute", 73, expressive=True, pan=-0.1, reverb=0.38, legato=0.05,
                swell=0.14, hp=250)


def piccolo(**kw) -> Part:
    return _make(kw, "piccolo", 72, expressive=True, pan=-0.05, gain_db=-4, reverb=0.4, legato=0.04,
                 swell=0.08, hp=600, lp=12000)


def oboe(**kw) -> Part:
    return _make(kw, "oboe", 68, expressive=True, pan=0.1, gain_db=-2, reverb=0.38, legato=0.05,
                swell=0.12, hp=200, lp=9000)


def clarinet(**kw) -> Part:
    return _make(kw, "clarinet", 71, expressive=True, pan=-0.18, gain_db=3, reverb=0.38, legato=0.05,
                swell=0.12, hp=120)


def bassoon(**kw) -> Part:
    return _make(kw, "bassoon", 70, expressive=True, pan=0.2, reverb=0.36, legato=0.04,
                swell=0.08, hp=50)


def horns(**kw) -> Part:
    return _make(kw, "horns", 60, expressive=True, pan=-0.3, reverb=0.48, legato=0.06,
                swell=0.10, hp=60, lp=6000)


def trumpets(**kw) -> Part:
    return _make(kw, "trumpets", 56, expressive=True, pan=0.2, reverb=0.45, legato=0.03,
                swell=0.06, hp=150, lp=7000)


def trombones(**kw) -> Part:
    return _make(kw, "trombones", 57, expressive=True, pan=0.35, reverb=0.45, legato=0.04,
                hp=45, lp=5000)


def tuba(**kw) -> Part:
    return _make(kw, "tuba", 58, expressive=True, pan=0.45, gain_db=-3, reverb=0.42, legato=0.04,
                 hp=30, lp=2500)


def harp(**kw) -> Part:
    return _make(kw, "harp", 46, pan=-0.55, gain_db=10, reverb=0.4, humanize=0.008, vel=(45, 100), hp=60)


def celesta(**kw) -> Part:
    return _make(kw, "celesta", 8, pan=0.45, gain_db=13, reverb=0.5, vel=(35, 95), hp=300)


def glock(**kw) -> Part:
    return _make(kw, "glock", 9, pan=0.3, gain_db=18, reverb=0.5, vel=(25, 80), hp=500, lp=10000)


def pizz(**kw) -> Part:
    return _make(kw, "pizz", 45, pan=0.35, gain_db=17, reverb=0.35, vel=(40, 105), hp=45)


def timpani(**kw) -> Part:
    return _make(kw, "timpani", 47, pan=0.05, gain_db=11, reverb=0.5, vel=(35, 110), hp=35, lp=5000)


def bells(**kw) -> Part:
    """Tubular bells, far back. Give a second bell its own ``name`` and ``pan``."""
    return _make(kw, "bells", 14, pan=-0.35, gain_db=12, reverb=0.65, vel=(30, 90), hp=180,
                 lp=6000)


def choir(**kw) -> Part:
    return _make(kw, "choir", 53, expressive=True, pan=0.0, reverb=0.55, legato=0.1,
                hp=150, lp=7000, width=1.3)


def bass_drum(**kw) -> Part:
    return _make(kw, "bass_drum", 116, bank=8, pan=0.0, gain_db=9, reverb=0.45, vel=(40, 110), hp=30,
                lp=3000)


def kit(**kw) -> Part:
    """General MIDI percussion, orchestra kit: 38 snare, 49/57 cymbals, 81 triangle."""
    return _make(kw, "kit", 48, drum=True, pan=0.1, gain_db=9, reverb=0.45, vel=(30, 100), lp=10000)


# Extra presets under each string section in the music, as (program, gain in
# dB, detune in cents). The ensemble presets make each line sound like a
# section and not a soloist. A quiet solo preset under an ensemble gives each
# section its own colour: the solo violin adds bow detail on top, and the
# ensemble under the cellos and basses turns their solo presets into sections.
SECTION_LAYERS = {
    "violins": [(40, -9.0, 0.0)],
    "violas": [(41, -6.0, 0.0)],
    "cellos": [(49, 0.0, -5.0)],
    "basses": [(49, -5.0, 5.0)],
}

# Detune in cents for the parts that play the ensemble string samples.
# MuseScore_General's fast, slow and tremolo string presets (48, 49 and 44)
# all play the same 34 samples. Two parts on those samples in unison would
# add two copies of one recording, and a small time offset between the copies
# notches the spectrum (comb filtering). Parts that can meet in unison sit 5
# to 15 cents apart, so their phase drifts and no notch stays in place. The
# cellos' and basses' layers take their detune from SECTION_LAYERS.
SECTION_DETUNE = {
    "violins": -5.0,
    "violins2": 0.0,
    "violas": 5.0,
    "tremolo": 10.0,
    "waltz": 5.0,
    "low_strings": -10.0,
}


def orchestra(parts: list[Part]) -> list[Part]:
    """Give the string parts of a music track their section layers and detune.

    A short-note part such as the battle's viola ostinato keeps its single
    preset, because its gain is set for the quieter "fast strings" preset.
    The effects do not call this, so their renders do not change.
    """
    for part in parts:
        if part.expressive and not part.layers:
            part.layers = list(SECTION_LAYERS.get(part.name, []))
        if not part.detune:
            part.detune = SECTION_DETUNE.get(part.name, 0.0)
    return parts


# --- Accompaniment patterns --------------------------------------------------

def pad(chords: list[Chord], low: int, high: int, n: int, hold: bool = True) -> list[Note]:
    """Sustained voiced chords. With ``hold``, a common tone continues unbroken."""
    out: list[Note] = []
    prev: list[int] | None = None
    sounding: dict[int, Note] = {}
    for c in chords:
        v = voice(c, low, high, n, prev)
        new_sounding = {}
        for p in v:
            if hold and p in sounding and abs(sounding[p].t + sounding[p].d - c.t) < 1e-6:
                sounding[p].d += c.d
                new_sounding[p] = sounding[p]
            else:
                note = Note(c.t, c.d, p)
                out.append(note)
                new_sounding[p] = note
        sounding, prev = new_sounding, v
    return out


def arpeggio(chords: list[Chord], pattern: list[int], step: float, low: int, high: int,
             ring: float = 3.0, start_from_bass: bool = True) -> list[Note]:
    """Broken chords. ``pattern`` indexes the chord tones counted upward from ``low``."""
    out = []
    for c in chords:
        if start_from_bass:
            base = bass_pitch(c, low, low + 11)
        else:
            base = low
        tones = [p for p in range(base, high + 1) if p % 12 in c.pcs]
        t = c.t
        i = 0
        while t < c.t + c.d - 1e-6:
            idx = pattern[i % len(pattern)]
            if idx is not None:
                out.append(Note(t, min(ring, c.t + c.d - t + ring * 0.5), tones[min(idx, len(tones) - 1)]))
            t += step
            i += 1
    return out


def roots(chords: list[Chord], low: int, high: int, rhythm: list[float] | None = None,
          octave_up: bool = False) -> list[Note]:
    """Bass notes on the chord bass. ``rhythm`` lists note lengths that repeat in each chord."""
    out = []
    for c in chords:
        p = bass_pitch(c, low, high)
        if rhythm is None:
            out.append(Note(c.t, c.d, p))
            continue
        t, i = c.t, 0
        while t < c.t + c.d - 1e-6:
            d = rhythm[i % len(rhythm)]
            q = p + 12 if octave_up and i % 2 == 1 and p + 12 <= high + 12 else p
            out.append(Note(t, min(d, c.t + c.d - t), q))
            t += d
            i += 1
    return out


def at(text: str, bar: int, beats_per_bar: float, **kw) -> list[Note]:
    """Melody text starting at a 1-based bar number."""
    return seq(text, start=(bar - 1) * beats_per_bar, bar=beats_per_bar, **kw)


def bars(text: str, first: int, last: int) -> str:
    """Bars ``first`` to ``last`` (1-based, inclusive) of melody or chord text."""
    return "|".join(text.split("|")[first - 1:last])


def chords_at(text: str, bar: int, beats_per_bar: float) -> list[Chord]:
    return progression(text, start=(bar - 1) * beats_per_bar)


def within(chords: list[Chord], first: int, last: int, beats_per_bar: float) -> list[Chord]:
    """The chords that start in bars ``first`` to ``last`` (1-based, inclusive)."""
    lo, hi = (first - 1) * beats_per_bar, last * beats_per_bar
    return [c for c in chords if lo - 1e-9 <= c.t < hi - 1e-9]


def breathe(bpm: float, beats_per_bar: float, bars: list[int], depth: float,
            span: float = 1.0) -> list[tuple[float, float]]:
    """A tempo map that relaxes over the last ``span`` beats of each listed bar.

    The tempo eases down by ``depth`` (0.06 is 6%) in three steps and returns
    to ``bpm`` at the next bar line, like a player taking a breath at the end
    of a phrase.
    """
    pts = [(0.0, bpm)]
    for bar in sorted(bars):
        end = bar * beats_per_bar
        for k, frac in enumerate((0.35, 0.7, 1.0)):
            pts.append((end - span + k * span / 3, bpm * (1 - depth * frac)))
        pts.append((end, bpm))
    return pts


def roll(t: float, d: float, p: int, rate: float = 0.125, v0: int = 40, v1: int = 90) -> list[Note]:
    """A drum or timpani roll from velocity ``v0`` to ``v1``."""
    n = max(1, int(round(d / rate)))
    return [Note(t + i * rate, rate * 0.9, p, int(v0 + (v1 - v0) * i / max(1, n - 1)))
            for i in range(n)]


def swell(t: float, d: float, v0: int = 10, v1: int = 60) -> list[Note]:
    """A suspended-cymbal swell on the orchestra kit, rolled with soft mallets."""
    return roll(t, d, 57, rate=0.0625, v0=v0, v1=v1)


def gliss(t: float, d: float, low: int, high: int, pcs: set[int]) -> list[Note]:
    """A harp glissando over the given pitch classes."""
    tones = [p for p in range(low, high + 1) if p % 12 in pcs]
    step = d / len(tones)
    return [Note(t + i * step, 2.0, p) for i, p in enumerate(tones)]
