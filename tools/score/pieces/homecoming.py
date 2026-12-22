"""Homecoming: the shared reprise of both endings. D major, 4/4, 66 beats a minute.

``beacon.py`` and ``flotilla.py`` each write a six-bar opening for their
ending, then call :func:`build`, which adds bars 7-22 and returns the piece.
Bars 7-22 loop, so the music can stay under the final painting for as long
as the player looks at it. The opening plays once.

The final painting shows Maisie Arden running up the quay into her gran's
arms, and the music gives them two voices that meet. The flute sings the
first half of the lantern theme, and the cellos and horns sing the second
half. Then flute and cellos trade the motif while the orchestra gathers,
and the whole orchestra brings the motif back in long notes as the dawn
breaks.

Bars 7-10   Quiet statement: the theme's first half on flute over harp and
            soft strings, with a clarinet inner line.
Bars 11-14  Build: the second half on cellos and horns, a flute descant
            above and the bass line on bassoon an octave up.
Bars 15-18  The motif passes between cellos and flute, then both move in
            tenths. The strings and horns swell, and a harp sweep, a soft
            timpani roll and a cymbal swell lead into bar 19.
Bars 19-20  Dawn, the tutti: violins, flute and oboe play the motif in long
            notes, second violins, horns and trumpets an octave below,
            trombones and tuba under the D and E/D chords, choir, timpani.
Bars 21-22  Release: the flutter falls home to D, the brass and choir drop
            out, and celesta leads back to bar 7.
"""

from __future__ import annotations

from typing import Callable

from engine import Note, Part, Piece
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
    dawn = FIRST + 12                                # bar 19

    flt = band.take(flute)
    flt.dyn += [(s(1), .32), (s(3), .4), (s(4) + 2, .36), (s(5), .36), (s(8), .4), (s(10), .44),
                (s(12), .52), (s(13), .6), (s(14), .62), (s(15), .45), (s(16), .32), (s(17), .32)]
    flt.add(at(THEME_A, FIRST, B, transpose=12))
    # Bars 11-14: a descant over the cellos and horns.
    flt.add(at("B5:2 G5:2 | F#5:2 A5:2 | B5:1.5 A5:.5 G5:1 E5:1 | F#5:2 F#5:1 E5:1", FIRST + 4, B, vel=68))
    flt.add(at("D5:4 | D5:.5 C#5:.5 D5:.5 B4:.5 A4:2 | r:4 | "
               "G5:1 F#5:1 E5:1 C#5:1 | D5:3 A5:1 | B5:4 | A5:.5 G#5:.5 A5:.5 F#5:.5 E5:2 | "
               "D5:3 r:1", FIRST + 8, B))

    ob = band.take(oboe)
    ob.dyn += [(s(13), .5), (s(14), .55), (s(15), .4)]
    ob.add(at("D5:3 A5:1 | B5:4 | A5:.5 G#5:.5 A5:.5 F#5:.5 E5:2", dawn, B, vel=62))

    cl = band.take(clarinet)
    cl.dyn += [(s(1), .3), (s(4), .32), (s(5), .28), (s(13), .42), (s(15), .32)]
    # Bars 7-10: a quiet inner line under the flute.
    cl.add(at("F#4:2 G4:2 | G#4:4 | F#4:2 F#4:2 | E4:2 E4:1 C#4:1", FIRST, B, vel=60))
    cl.add(at("D4:3 A4:1 | B4:4", dawn, B, vel=60))

    bsn = band.take(bassoon)
    bsn.dyn += [(s(5), .4), (s(8), .42), (s(9), .36), (s(13), .45), (s(15), .3)]
    # Bars 11-14: the bass line an octave up, while the cellos sing.
    bsn.add(roots(within(theme_chords, FIRST + 4, FIRST + 7, B), pitch("G2"), pitch("F#3")))
    bsn.add(roots(within(later, dawn, dawn + 1, B), pitch("D3"), pitch("C#4")))

    vc = band.take(cellos)
    vc.dyn += [(s(1), .28), (s(4) + 3, .3), (s(5), .46), (s(6) + 2, .5), (s(8), .44), (s(9), .46),
               (s(12), .52), (s(13), .58), (s(14), .55), (s(15), .45), (s(16), .32), (s(17), .3)]
    vc.add(roots(within(theme_chords, FIRST, FIRST + 3, B), pitch("D3"), pitch("C#4")))
    vc.add(at(THEME_B, FIRST + 4, B))
    vc.add(at("G3:1.5 D4:.5 E4:2 | A3:4 | B3:1.5 F#4:.5 G4:2 | E4:1 D4:1 C#4:1 A3:1 | "
              "F#3:2 A3:1 D4:1 | B3:2 G#3:2 | B3:2 A3:1 G3:1 | F#3:4", FIRST + 8, B))

    vln = band.take(violins)
    vln.dyn += [(s(11), .3), (s(12), .42), (s(13), .62), (s(14), .66), (s(15), .5), (s(16), .32),
                (s(17), .3)]
    # Bars 17-18: the violins enter softly under the swell, then sing the dawn.
    vln.add(at("F#5:2 G5:2 | G5:2 E5:2", FIRST + 10, B, vel=60))
    vln.add(at("D5:3 A5:1 | B5:4 | A5:.5 G#5:.5 A5:.5 F#5:.5 E5:2 | D5:3 r:1", dawn, B))

    vln2 = band.take(violins2)
    vln2.dyn += [(s(1), .22), (s(5), .26), (s(9), .3), (s(12), .42), (s(13), .58), (s(14), .6),
                 (s(15), .38), (s(16), .24), (s(17), .22)]
    vln2.add(pad(theme_chords, pitch("F#4"), pitch("D5"), 2))
    vln2.add(pad(within(later, FIRST + 8, dawn - 1, B), pitch("F#4"), pitch("D5"), 2))
    vln2.add(at("D4:3 A4:1 | B4:4", dawn, B))
    vln2.add(pad(within(later, dawn + 2, dawn + 3, B), pitch("F#4"), pitch("D5"), 2))

    vla = band.take(violas)
    vla.dyn += [(s(1), .24), (s(8), .26), (s(9), .3), (s(12), .4), (s(13), .5), (s(14), .5),
                (s(15), .34), (s(16), .22), (s(17), .22)]
    # Bars 11-14: the violas rest, to leave the tenor register to the melody.
    vla.add(pad(within(theme_chords, FIRST, FIRST + 3, B) + later, pitch("A3"), pitch("F#4"), 2))

    cb = band.take(basses)
    cb.dyn += [(s(1), .26), (s(9), .32), (s(12), .4), (s(13), .5), (s(14), .48), (s(15), .3),
               (s(16), .24), (s(17), .24)]
    cb.add(roots(chords, pitch("C#2"), pitch("C3")))

    hn = band.take(horns)
    hn.dyn += [(s(5), .4), (s(8), .42), (s(9), .3), (s(12), .42), (s(13), .55), (s(14), .55),
               (s(15), .32), (s(16), .2), (s(17), .2)]
    hn.add(at(THEME_B, FIRST + 4, B))
    hn.add(at("B3:4 | A3:4 | B3:4 | B3:2 A3:2", FIRST + 8, B))
    hn.add(at("D4:3 A4:1 | B4:4 | B4:2 A4:2 | A3:3 r:1", dawn, B))

    tpt = band.take(trumpets)
    tpt.dyn += [(s(13), .42), (s(14), .45), (s(15), .3)]
    tpt.add(at("D4:3 A4:1 | B4:4", dawn, B, vel=62))

    tbn = band.take(trombones, gain_db=-7)
    tbn.dyn += [(s(13), .4), (s(14), .42), (s(15), .3)]
    tbn.add(pad(within(later, dawn, dawn + 1, B), pitch("F#3"), pitch("D4"), 2))

    tb = band.take(tuba)
    tb.dyn += [(s(13), .4), (s(14), .42), (s(15), .3)]
    tb.add(at("D2:4 | D2:4", dawn, B, vel=70))

    ch = band.take(choir)
    ch.dyn += [(s(12), .15), (s(13), .32), (s(14), .38), (s(15), .22), (s(16), .1)]
    ch.add(pad(chords_at("Em7:2 A7:2 | D:4 | E/D:4 | E/D:2 A7sus4:2", FIRST + 11, B),
               pitch("F#4"), pitch("D5"), 3))

    hp = band.take(harp)
    hp.dyn += [(s(1), .36), (s(3), .42), (s(9), .38), (s(13), .48), (s(16), .36), (s(17), .36)]
    hp.add(arpeggio(theme_chords, [0, 2, 3, 4, 5, 4, 3, 2], 0.5, pitch("D3"), pitch("E5")))
    hp.add(arpeggio(later[:8], [0, 2, 4, None, 3, None, 4, 2], 0.5, pitch("D3"), pitch("D5")))
    # A C# E: the A7 under the sweep, and the fifth, seventh and ninth of the D it rings into.
    hp.add(gliss(beat(FIRST + 11) + 3, 1.0, pitch("D3"), pitch("D6"), {9, 1, 4}))
    hp.add(arpeggio(later[8:], [0, 2, 4, 5, 6, 5, 4, 2], 0.5, pitch("D3"), pitch("A5")))

    tp = band.take(timpani)
    tp.dyn += [(s(12), .38)]
    tp.add(roll(beat(dawn) - 2, 2, pitch("A2"), v0=25, v1=70))
    tp.add(at("D2:2 r:2 | r:4 | r:2 A2:2", dawn, B, vel=70))

    kt = band.take(kit)
    kt.dyn += [(s(12), .38)]
    kt.add(swell(beat(dawn) - 2, 2, v0=10, v1=58))
    kt.add([Note(beat(dawn), 3.0, 57, v=50)])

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
    return Piece(name, bpm=BPM, beats=end * B, parts=orchestra(list(band.parts.values())),
                 loop_start=OPENING_BARS * B, rt60=2.6, wet=0.36, lufs=-18.5, seed=11,
                 chords=chords,
                 tempo=breathe(BPM, B, [2, OPENING_BARS, FIRST + 3, FIRST + 7, FIRST + 11, end],
                               0.08, span=1.5))
