"""Title: "Lanterns over Saltmere". D major, 4/4, 72 beats a minute, 32 bars.

Bars 1-4    Mist. High strings, harp ripples and the moth flutter on celesta.
Bars 5-12   The lantern theme on solo flute over a quiet string bed.
Bars 13-20  The theme in full: violins and horns, cello counter-line, timpani.
Bars 21-28  Fog. A B minor melody for cellos and horn, answered by violins.
Bars 29-32  The motif fades on clarinet over a D pedal and leads back to bar 1.
"""

from engine import Piece
from notation import pitch
from pieces.common import *

B = 4  # beats per bar


def build() -> Piece:
    intro = chords_at("D:4 | E/D:4 | D:4 | E/D:4", 1, B)
    a1 = chords_at(LANTERN_CHORDS, 5, B)
    # The last bar turns to F sharp major so the theme leads into B minor.
    a2 = chords_at(LANTERN_CHORDS.removesuffix("D:4") + "D:2 F#7:2", 13, B)
    fog = chords_at("Bm:4 | G:4 | D/F#:4 | Em7:2 F#7:2 | Bm:4 | Gmaj7:4 | Em7:2 A:2 | Gmaj7:2 Asus4:2", 21, B)
    coda = chords_at("D:2 G/D:2 | E/D:4 | Gmaj7/D:4 | Asus4/D:2 D:2", 29, B)
    allc = intro + a1 + a2 + fog + coda

    flt = flute(dyn=[(0, .35), (16, .45), (28, .55), (44, .5), (48, .4)])
    flt.add(at(LANTERN_THEME, 5, B, transpose=12))
    # Bars 13-20: the flute doubles the violins lightly.
    flt.add(at(LANTERN_THEME.replace("D4:4", "D4:2 C#4:1 A#3:1"), 13, B, transpose=12, vel=60))

    clar = clarinet(dyn=[(0, .3), (32, .35), (44, .45), (112, .4), (128, .2)])
    # Bars 9-12: a gentle counter-line under the second half of the flute theme.
    clar.add(at("B3:2 G3:2 | B3:2 A3:2 | G3:2 G3:1 E3:1 | F#3:4", 9, B))
    # Bars 29-31: the motif, slower and lower, as the fog returns.
    clar.add(at("D4:1.5 A4:.5 B4:2 | A4:.5 G#4:.5 A4:.5 F#4:.5 E4:2 | D4:4 | r:4", 29, B))

    oboe_ = oboe(dyn=[(0, .4)])
    oboe_.add(at("r:2 E5:1 C#5:1 | D5:4", 27, B, vel=70))

    vln = violins(dyn=[(0, .25), (12, .3), (16, .35), (44, .4), (48, .6), (60, .72),
                       (76, .68), (80, .5), (96, .55), (104, .7), (108, .62), (112, .4), (128, .22)])
    # Mist: a soft high fifth that brightens with the lydian chord.
    vln.add(at("A5+D6:4 | B5+E6:4 | A5+D6:4 | B5+E6:2 G#5+E6:2", 1, B, vel=60))
    vln.add(at(LANTERN_THEME.replace("D4:4", "D4:2 C#4:1 A#3:1"), 13, B, transpose=12))
    # Bars 25-28: the violins answer the cellos' fog melody.
    vln.add(at("B4:1.5 C#5:.5 D5:1 F#5:1 | G5:3 F#5:.5 E5:.5 | E5:1.5 D5:.5 C#5:1 A4:1 | B4:1 C#5:1 D5:1 E5:1", 25, B))
    vln.add(at("F#5+A5:4 | G#5+B5:4 | F#5+B5:4 | E5+A5:2 F#5+A5:2", 29, B, vel=55))

    vln2 = violins2(dyn=[(0, .25), (16, .32), (48, .5), (76, .5), (80, .4), (112, .3), (128, .22)])
    vln2.add(pad(a1 + a2, pitch("F#4"), pitch("D5"), 2))
    vln2.add(pad(fog, pitch("F#4"), pitch("D5"), 2))

    vla = violas(dyn=[(0, .25), (16, .32), (48, .5), (76, .5), (80, .42), (112, .3), (128, .22)])
    vla.add(pad(intro, pitch("D4"), pitch("A4"), 2))
    vla.add(pad(a1 + a2 + fog, pitch("A3"), pitch("F#4"), 2))
    vla.add(pad(coda, pitch("D4"), pitch("A4"), 2))

    vc = cellos(dyn=[(0, .3), (16, .38), (48, .55), (76, .55), (80, .6), (96, .5), (112, .35), (128, .25)])
    vc.add(roots(a1, pitch("D2") + 12, pitch("C#3") + 12))
    # Bars 13-20: a moving counter-line under the violins.
    vc.add(at("D3:2 G3:1 B3:1 | D3:2 E3:2 | B2:2 G2:2 | F#2:2 A2:2 | G2:2 E2:2 | B2:2 A2:2 | "
              "E2:2 A2:2 | D3:2 F#2:2", 13, B))
    # Bars 21-24: the fog melody.
    vc.add(at("F#3:2 B3:1 C#4:1 | D4:3 C#4:.5 B3:.5 | A3:1.5 F#3:.5 A3:1 D4:1 | G3:1 B3:1 A#3:2", 21, B))
    vc.add(roots(fog[5:], pitch("B1") + 12, pitch("A#2") + 12))
    vc.add(roots(coda, pitch("D2") + 12, pitch("D3")))

    cb = basses(dyn=[(0, .3), (48, .5), (76, .45), (112, .3), (128, .22)])
    cb.add(roots(intro + a1 + a2 + fog + coda, pitch("C#1") + 12, pitch("C2") + 12))

    hn = horns(dyn=[(0, .3), (48, .5), (60, .6), (76, .55), (80, .45), (96, .5), (112, .3)])
    hn.add(at(LANTERN_THEME.replace("D4:4", "D4:2 C#4:1 A#3:1"), 13, B))
    # Bars 21-24: horn sings above the cellos, in thirds and sixths.
    hn.add(at("D4:2 F#4:1 E4:1 | B3:3 E4:.5 D4:.5 | D4:4 | B3:2 C#4:2", 21, B, vel=70))
    hn.add(at("A3+D4:4 | B3+E4:4", 29, B, vel=55))

    hp = harp(dyn=[(0, .4), (48, .5), (80, .45), (112, .35)])
    hp.add(arpeggio(intro, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, pitch("D3"), pitch("A5")))
    hp.add(arpeggio(a1, [0, 2, 3, 4, 5, 4, 3, 2], 0.5, pitch("D3"), pitch("E5")))
    hp.add(gliss(47.0, 1.0, pitch("D3"), pitch("D6"), {2, 4, 6, 7, 9, 11, 1}))
    hp.add(arpeggio(a2, [0, 2, 4, None, 3, 5, None, 4], 0.5, pitch("D3"), pitch("A5")))
    hp.add(arpeggio(fog, [0, 1, 2, 3, 4, 3, 2, 1], 0.5, pitch("B2"), pitch("D5")))
    hp.add(arpeggio(coda, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, pitch("D3"), pitch("A5")))

    cel = celesta(dyn=[(0, .45), (80, .4)])
    for bar in (2, 4, 30, 32):
        cel.add(at("r:2 " + FLUTTER + " E5:1", bar, B))
    cel.add(at("r:3 " + FLUTTER, 8, B))
    for bar in (22, 26):
        cel.add(at("r:2 D6:.5 C#6:.5 B5:1", bar, B, vel=60))

    ch = choir(dyn=[(80, .2), (88, .4), (104, .5), (112, .25)])
    ch.add(pad(fog, pitch("F#4"), pitch("D5"), 3))

    tp = timpani(dyn=[(0, .4)])
    tp.add(roll(46, 2, pitch("A2"), v0=30, v1=80))
    tp.add([n for n in at("D2:1 r:3", 13, B)])
    tp.add(roll(60, 2, pitch("A2"), v0=40, v1=85))
    tp.add(at("r:2 F#2:1 F#2:1 | B2:1 r:3", 20, B, vel=70))

    kt = kit(dyn=[(0, .4)])
    kt.add(roll(46, 2, 57, rate=0.0625, v0=15, v1=70))  # suspended cymbal swell into bar 13

    parts = [flt, clar, oboe_, vln, vln2, vla, vc, cb, hn, hp, cel, ch, tp, kt]
    return Piece("title", bpm=72, beats=32 * B, parts=parts, rt60=2.6, wet=0.34, lufs=-18.0,
                 chords=allc, tempo=breathe(72, B, [4, 12, 20, 28, 32], 0.08, span=1.5))
