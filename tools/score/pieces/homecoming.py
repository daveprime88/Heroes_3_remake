"""Homecoming: the shared reprise of both endings. D major, 4/4, 66 beats a minute.

``beacon.py`` and ``flotilla.py`` each write a six-bar opening for their
ending, then call :func:`build`, which adds bars 7-22 and returns the piece.
Bars 7-22 loop, so the music can stay under the final painting for as long
as the player looks at it. The opening plays once.

The final painting shows Maisie Arden running up the quay into her gran's
arms, and the music gives them two voices that meet. The flute sings the
first half of the lantern theme, and the cellos sing the second half. Then
they trade the motif, move together in tenths, and the violins bring the
motif back in long notes as the dawn breaks.

Bars 7-10   The lantern theme, first half, on flute over harp and soft strings.
Bars 11-14  The second half on cellos. The flute steps down to meet them.
Bars 15-18  The motif passes between cellos and flute, then both move in tenths.
Bars 19-22  Dawn: violins and flute play the motif in long notes over the E/D
            chord, the flutter falls home to D, and celesta leads back to bar 7.
"""

from __future__ import annotations

from typing import Callable

from engine import Part, Piece
from notation import Chord, pitch
from pieces.common import *

B = 4
BPM = 66
OPENING_BARS = 6
SHARED_BARS = 16
FIRST = OPENING_BARS + 1          # first bar of the shared section

THEME_A = bars(LANTERN_THEME, 1, 4)
THEME_B = bars(LANTERN_THEME, 5, 7) + "| D4:4"
SHARED_CHORDS = (LANTERN_CHORDS + " | G:2 Em7:2 | A7sus4:2 A7:2 | Bm:2 G:2 | Em7:2 A7:2 | "
                 "D:4 | E/D:4 | E/D:2 A7sus4:1 A7:1 | D:4")


class Band:
    """One part per instrument, shared by the opening and the reprise.

    ``take(violins)`` returns the violins part, made on first use. Each
    section adds its own notes and its own dynamic points.
    """

    def __init__(self) -> None:
        self.parts: dict[str, Part] = {}

    def take(self, factory: Callable[..., Part], **kw) -> Part:
        probe = factory(**kw)
        if probe.name not in self.parts:
            probe.dyn = []
            self.parts[probe.name] = probe
        return self.parts[probe.name]


def beat(bar: int) -> float:
    """The beat where a 1-based bar starts."""
    return (bar - 1) * B


def reprise(band: Band) -> list[Chord]:
    """Write bars 7-22 into ``band`` and return their chords."""
    chords = chords_at(SHARED_CHORDS, FIRST, B)
    theme_chords = [c for c in chords if c.t < beat(FIRST + 8)]
    later = [c for c in chords if c.t >= beat(FIRST + 8)]
    s = lambda k: beat(FIRST + k - 1)  # noqa: E731  start of shared bar k

    flt = band.take(flute)
    flt.dyn += [(s(1), .3), (s(3), .42), (s(4) + 2, .38), (s(5), .3), (s(8), .32), (s(10), .4),
                (s(12), .46), (s(13), .5), (s(14), .58), (s(15), .45), (s(16), .3), (s(17), .3)]
    flt.add(at(THEME_A, FIRST, B, transpose=12))
    flt.add(at("r:2 F#5:1 E5:1 | D5:4 | D5:.5 C#5:.5 D5:.5 B4:.5 A4:2 | r:4 | "
               "G5:1 F#5:1 E5:1 C#5:1 | D5:3 A5:1 | B5:4 | A5:.5 G#5:.5 A5:.5 F#5:.5 E5:2 | "
               "D5:3 r:1", FIRST + 7, B))

    vc = band.take(cellos)
    vc.dyn += [(s(1), .3), (s(5), .46), (s(6) + 2, .5), (s(8), .42), (s(9), .44), (s(12), .48),
               (s(14), .55), (s(15), .45), (s(16), .3), (s(17), .3)]
    vc.add(roots(chords[:8], pitch("D3"), pitch("C#4")))
    vc.add(at(THEME_B, FIRST + 4, B))
    vc.add(at("G3:1.5 D4:.5 E4:2 | A3:4 | B3:1.5 F#4:.5 G4:2 | E4:1 D4:1 C#4:1 A3:1 | "
              "F#3:2 A3:1 D4:1 | B3:2 G#3:2 | B3:2 A3:1 G3:1 | F#3:4", FIRST + 8, B))

    vln = band.take(violins)
    vln.dyn += [(s(13), .45), (s(14), .58), (s(15), .48), (s(16), .3), (s(17), .3)]
    vln.add(at("D5:3 A5:1 | B5:4 | A5:.5 G#5:.5 A5:.5 F#5:.5 E5:2 | D5:3 r:1", FIRST + 12, B))

    vln2 = band.take(violins2)
    vln2.dyn += [(s(1), .22), (s(9), .26), (s(13), .36), (s(14), .42), (s(16), .22), (s(17), .22)]
    vln2.add(pad(later, pitch("F#4"), pitch("D5"), 2))

    vla = band.take(violas)
    vla.dyn += [(s(1), .24), (s(8), .26), (s(13), .34), (s(14), .38), (s(16), .22), (s(17), .22)]
    vla.add(pad(chords, pitch("A3"), pitch("F#4"), 2))

    cb = band.take(basses)
    cb.dyn += [(s(1), .26), (s(13), .36), (s(14), .38), (s(16), .24), (s(17), .24)]
    cb.add(roots(chords, pitch("C#2"), pitch("C3")))

    hn = band.take(horns)
    hn.dyn += [(s(9), .26), (s(12), .3), (s(13), .38), (s(14), .42), (s(15), .32), (s(16), .2),
               (s(17), .2)]
    hn.add(at("B3:4 | A3:4 | B3:4 | B3:2 A3:2 | A3:4 | B3:4 | B3:2 A3:2 | A3:3 r:1", FIRST + 8, B))

    ch = band.take(choir)
    ch.dyn += [(s(13), .2), (s(14), .34), (s(15), .22), (s(16), .1)]
    ch.add(pad(chords_at("D:4 | E/D:4 | E/D:2 A7sus4:2", FIRST + 12, B),
               pitch("F#4"), pitch("D5"), 3))

    hp = band.take(harp)
    hp.dyn += [(s(1), .36), (s(3), .42), (s(9), .38), (s(13), .48), (s(16), .36), (s(17), .36)]
    hp.add(arpeggio(theme_chords, [0, 2, 3, 4, 5, 4, 3, 2], 0.5, pitch("D3"), pitch("E5")))
    hp.add(arpeggio(later[:8], [0, 2, 4, None, 3, None, 4, 2], 0.5, pitch("D3"), pitch("D5")))
    # A C# E: the A7 under the sweep, and the fifth, seventh and ninth of the D it rings into.
    hp.add(gliss(beat(FIRST + 11) + 3, 1.0, pitch("D3"), pitch("D6"), {9, 1, 4}))
    hp.add(arpeggio(later[8:], [0, 2, 4, 5, 6, 5, 4, 2], 0.5, pitch("D3"), pitch("A5")))

    cel = band.take(celesta)
    cel.dyn += [(s(1), .4)]
    cel.add(at("r:3 A6:.25 G#6:.25 A6:.25 F#6:.25", FIRST + 3, B, vel=70))
    cel.add(at("r:2 " + FLUTTER + " E5:1", FIRST + 15, B, vel=75))
    return chords


def build(name: str, opening: Callable[[Band], list[Chord]]) -> Piece:
    """Join an opening of ``OPENING_BARS`` bars to the shared reprise."""
    band = Band()
    chords = opening(band) + reprise(band)
    for part in band.parts.values():
        if not part.dyn:
            part.dyn = [(0.0, 0.5)]
    end = OPENING_BARS + SHARED_BARS
    return Piece(name, bpm=BPM, beats=end * B, parts=list(band.parts.values()),
                 loop_start=OPENING_BARS * B, rt60=2.6, wet=0.36, lufs=-18.5, seed=11,
                 chords=chords,
                 tempo=breathe(BPM, B, [2, OPENING_BARS, FIRST + 3, FIRST + 7, FIRST + 11, end],
                               0.08, span=1.5))
