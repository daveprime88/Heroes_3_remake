"""Ending, flotilla: "A Hundred Little Lights". D major, 4/4, 66 beats a minute, 22 bars.

Luminous moths lift into the dark, and each one guides a boat home. The
ending starts when the player chooses the flotilla. Bars 1-6 play once,
then the shared reprise in ``homecoming.py`` loops from bar 7.

The moths are the motif's flutter, A G# A F# and D C# D B, on celesta,
flute, glockenspiel and harp. They enter one at a time, low and close, then
scatter high and wide across the stereo field.

Bar 1       Dark: an open fifth on D in the low strings, a faint high fifth
            in the second violins, and one flutter on celesta.
Bars 2-3    More moths lift on the E/D chord: flute, oboe, celesta,
            glockenspiel, rising harp and tremolo violins, faster and higher
            until the sky is full of them. A soft cymbal swell and a harp
            sweep lead into bar 4.
Bars 4-6    A boat's song on clarinet, B D G, G# F# E A, F#, over soft horns
            and the string section. Last flutters above it settle onto D.
"""

from notation import Chord, pitch
from pieces.common import *
from pieces.homecoming import B, Band, beat, build as build_ending

CHORDS = "D5:4 | E/D:4 | D:2 E/D:2 | G/D:4 | E/D:2 Asus4/D:2 | D:4"


def opening(band: Band) -> list[Chord]:
    chords = chords_at(CHORDS, 1, B)
    low = [(0, .21), (beat(3), .3), (beat(4), .28), (beat(6) + 2, .24)]

    cb = band.take(basses)
    cb.dyn += low
    cb.add(roots(chords, pitch("C#2"), pitch("C3")))

    vc = band.take(cellos)
    vc.dyn += [(0, .21), (beat(3), .3), (beat(4), .25), (beat(6) + 2, .22)]
    vc.add(pad(chords, pitch("A2"), pitch("A3"), 2))

    vla = band.take(violas)
    vla.dyn += [(beat(2), .16), (beat(3), .3), (beat(4), .28), (beat(6) + 2, .24)]
    vla.add(pad(chords[1:], pitch("A3"), pitch("F#4"), 2))

    # Phone speakers drop the low strings, so a soft high fifth carries bar 1 there.
    vln2 = band.take(violins2)
    vln2.dyn += [(0, .25), (beat(2), .26), (beat(3) + 2, .2), (beat(4), .16)]
    vln2.add(pad(chords[:4], pitch("D5"), pitch("A5"), 2))

    vln = band.take(violins)
    vln.dyn += [(beat(3), .2), (beat(3) + 2, .34), (beat(4), .24), (beat(5), .14)]
    vln.add(at("F#5+A5:2 G#5+B5:2 | G5+B5:4", 3, B))

    cel = band.take(celesta)
    cel.dyn += [(0, .46), (beat(3), .5), (beat(5), .4)]
    cel.add(at("r:2 A5:.25 G#5:.25 A5:.25 F#5:.25 E5:1 | "
               "r:2.5 A6:.25 G#6:.25 A6:.25 F#6:.25 E6:.5 | "
               "A5:.25 G#5:.25 A5:.25 F#5:.25 r:.25 D6:.25 C#6:.25 D6:.25 B5:.25 r:.25 "
               "A6:.25 G#6:.25 A6:.25 F#6:.25 E6:.5 | "
               "r:3 D6:.25 C#6:.25 D6:.25 B5:.25", 1, B))

    flt = band.take(flute)
    flt.dyn += [(beat(2), .3), (beat(3), .42), (beat(5), .3), (beat(6), .28)]
    flt.add(at("r:.5 D6:.25 C#6:.25 D6:.25 B5:.25 G#5:1.5 r:1 | "
               "r:.5 D6:.25 C#6:.25 D6:.25 B5:.25 r:.5 A5:.25 G#5:.25 A5:.25 F#5:.25 E5:1", 2, B))
    flt.add(at("r:3 A5:.25 G#5:.25 A5:.25 F#5:.25", 5, B, vel=70))

    gl = band.take(glock)
    gl.dyn += [(0, .3)]
    gl.add(at("r:1.25 A6:.25 r:1 B6:.25 r:.75 E7:.5 | r:2.5 D7:.5 r:1", 3, B))

    hp = band.take(harp)
    hp.dyn += [(beat(2), .34), (beat(3), .46), (beat(4), .36), (beat(6) + 2, .36)]
    hp.add(arpeggio(chords[1:4], [0, 1, 2, 3, 4, 5, 6, 7], 0.5, pitch("D3"), pitch("E6")))
    hp.add(arpeggio(chords[4:], [0, 2, 4, None, 3, None, 2, None], 0.5, pitch("D3"), pitch("D5")))

    trem = band.take(tremolo)
    trem.dyn += [(beat(2), .12), (beat(3), .34), (beat(3) + 3, .3), (beat(4), .1)]
    trem.add(pad(chords[1:4], pitch("G#4"), pitch("E5"), 3))

    ob = band.take(oboe)
    ob.dyn += [(beat(3), .38), (beat(4), .3)]
    ob.add(at("r:1 A5:.25 G#5:.25 A5:.25 F#5:.25 E5:2", 3, B, vel=55))

    # D E B fit the E/D under the sweep and the G/D it lands on.
    hp.add(gliss(beat(3) + 3, 1.0, pitch("D3"), pitch("D6"), {2, 4, 11}))

    kt = band.take(kit)
    kt.dyn += [(0, .3)]
    kt.add(swell(beat(3), 4, v0=6, v1=40))

    hn = band.take(horns)
    hn.dyn += [(beat(4), .22), (beat(5) + 2, .28), (beat(6) + 2, .22)]
    hn.add(at("B3+D4:4 | B3+E4:2 A3+D4:2 | A3+D4:4", 4, B, vel=55))

    cl = band.take(clarinet)
    cl.dyn += [(beat(4), .44), (beat(5) + 2, .45), (beat(6) + 2, .32)]
    cl.add(at("B3:1.5 D4:.5 G4:2 | G#4:1 F#4:.5 E4:.5 A4:2 | F#4:4", 4, B))
    return chords


def build():
    return build_ending("flotilla", opening)
