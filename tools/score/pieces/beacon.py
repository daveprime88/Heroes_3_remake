"""Ending, beacon: "The Beam Home". D major, 4/4, 66 beats a minute, 22 bars.

The fog opens in a beam of gold, one ship's bell answers another, and the
boats come home along the beam. The ending starts when the player chooses
the beacon. Bars 1-6 play once, then the shared reprise in
``homecoming.py`` loops from bar 7.

Bars 1-2    Fog: low strings on B minor over a D pedal, and a searching clarinet.
Bar 3       The beam: the choir, tremolo strings, horns and soft trombones
            swell onto E/D, the lydian chord of the lanterns, after a harp
            glissando, a soft timpani roll and a cymbal swell.
Bar 4       A far bell rings D on the right. A nearer bell answers with A on
            the left, the rising fifth of the motif.
Bars 5-6    A dozen bells answer from across the water. The horns and the
            bassoon play the motif, D A B, an octave apart, as the boats come
            in, over the full string section.
"""

from dataclasses import replace

from notation import Chord, Note, pitch
from pieces.common import *
from pieces.homecoming import B, Band, beat, build as build_ending


def ring(notes: list[Note]) -> list[Note]:
    """Let each bell ring for three beats, past the rests written after it."""
    return [replace(n, d=3.0) for n in notes]


CHORDS = "Bm/D:4 | Gmaj7/D:4 | E/D:4 | D:4 | G/D:4 | Asus4/D:2 D:2"


def opening(band: Band) -> list[Chord]:
    chords = chords_at(CHORDS, 1, B)
    low = [(0, .21), (beat(2), .24), (beat(3), .4), (beat(4), .3), (beat(6) + 2, .24)]

    cb = band.take(basses)
    cb.dyn += low
    cb.add(roots(chords, pitch("C#2"), pitch("C3")))

    vc = band.take(cellos)
    vc.dyn += low
    vc.add(pad(chords, pitch("A2"), pitch("A3"), 2))

    vla = band.take(violas)
    vla.dyn += low
    vla.add(pad(chords, pitch("A3"), pitch("F#4"), 2))

    cl = band.take(clarinet)
    cl.dyn += [(0, .4), (beat(2) + 2, .32)]
    cl.add(at("F#4:2 E4:1 D4:1 | B3:2 D4:2", 1, B, vel=72))

    vln = band.take(violins)
    vln.dyn += [(beat(2), .14), (beat(3), .58), (beat(3) + 2, .5), (beat(4), .32),
                (beat(6) + 2, .22)]
    vln.add(at("D5+F#5:4 | E5+G#5+B5:4 | D5+F#5+A5:4 | D5+G5+B5:4 | E5+A5:2 F#5+A5:2", 2, B))

    ch = band.take(choir)
    ch.dyn += [(beat(2), .08), (beat(3), .42), (beat(4), .16)]
    ch.add(pad(chords[1:3], pitch("F#4"), pitch("D5"), 3))

    hp = band.take(harp)
    hp.dyn += [(0, .4), (beat(4), .3), (beat(6) + 2, .36)]
    # B D E F# fit both the Gmaj7/D under the sweep and the E/D it rings into.
    hp.add(gliss(beat(2) + 3, 1.0, pitch("D3"), pitch("D6"), {11, 2, 4, 6}))
    hp.add(arpeggio(chords[3:], [0, None, 2, None, 4, None, 2, None], 0.5,
                    pitch("D3"), pitch("D5")))

    tp = band.take(timpani)
    tp.dyn += [(0, .35)]
    tp.add(roll(beat(2) + 2, 2, pitch("D2"), v0=18, v1=58))

    kt = band.take(kit)
    kt.dyn += [(0, .35)]
    kt.add(swell(beat(2) + 1.5, 2.5, v0=8, v1=52))

    cel = band.take(celesta)
    cel.dyn += [(0, .42)]
    cel.add(at("r:1 A6:.25 G#6:.25 A6:.25 F#6:.25 E6:2", 3, B, vel=75))
    cel.add(at("r:2.75 B6:.25 r:.75 G6:.25", 5, B, vel=55))

    near = band.take(bells)
    near.dyn += [(0, .5)]
    near.add(ring(at("r:2 A4:2 | D5:1.5 r:1 A4:1.5 | r:2.5 D5:1.5", 4, B)))

    far = band.take(bells, name="bells_far", pan=0.6, gain_db=8, reverb=0.85, lp=3500)
    far.dyn += [(0, .42)]
    far.add(ring(at("D5:2 r:2 | r:.5 B4:1 G4:1 r:.5 D5:1 | r:1 E5:1 r:2", 4, B)))

    vln2 = band.take(violins2)
    vln2.dyn += [(beat(3), .3), (beat(4), .24), (beat(6) + 2, .22)]
    vln2.add(pad(chords[2:], pitch("F#4"), pitch("D5"), 2))

    trem = band.take(tremolo)
    trem.dyn += [(beat(2), .1), (beat(3), .45), (beat(3) + 2, .38), (beat(4), .1)]
    trem.add(pad(chords[1:3], pitch("G4"), pitch("E5"), 3))

    hn = band.take(horns)
    hn.dyn += [(beat(2) + 2, .2), (beat(3), .4), (beat(4), .24), (beat(5), .38), (beat(6), .36),
               (beat(6) + 2, .28)]
    hn.add(at("G#3+B3+E4:4", 3, B, vel=60))
    hn.add(at("D4:1.5 A4:.5 B4:2 | A4:2 F#4:2", 5, B, vel=72))

    bsn = band.take(bassoon)
    bsn.dyn += [(beat(5), .38), (beat(6), .36), (beat(6) + 2, .28)]
    bsn.add(at("D3:1.5 A3:.5 B3:2 | A3:2 F#3:2", 5, B, vel=65))

    # The beam's brass: soft trombones on an open fifth of E over the tuba's D.
    tbn = band.take(trombones, gain_db=-7)
    tbn.dyn += [(beat(2) + 2, .15), (beat(3), .36), (beat(4), .12)]
    tbn.add(at("E3+B3:4", 3, B, vel=55))
    tb = band.take(tuba)
    tb.dyn += [(beat(2) + 2, .15), (beat(3), .34), (beat(4), .12)]
    tb.add(at("D2:4", 3, B, vel=55))
    return chords


def build():
    return build_ending("beacon", opening)
