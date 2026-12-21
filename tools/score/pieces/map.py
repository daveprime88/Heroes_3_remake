"""Adventure map: "Roads in the Starry Fog". G major, 6/8, 48 bars.

A 6/8 bar is three quarter-note beats here, so an eighth note is 0.5 and the
two main pulses fall on beats 0 and 1.5. The tempo is 66 dotted quarters a
minute (99 quarter notes).

The road tune reshapes the lantern motif: the same rise to the sixth
(G D E) and the same flutter through the raised fourth (D C# D B).

Bars 1-4    Walking pulse: pizzicato bass, harp, bassoon.
Bars 5-20   The road tune on clarinet, answered by the flute.
Bars 21-28  Fog: E minor, oboe over tremolo strings, horn counter-line.
Bars 29-44  The road tune on violins with flute, cello counter-line and horns.
Bars 45-48  The pulse thins out and leads back to bar 1.
"""

from engine import Piece
from notation import Chord, Note, bass_pitch, pitch
from pieces.common import *

B = 3  # quarter-note beats per 6/8 bar

ROAD_1 = ("G4:1 D5:.5 E5:1.5 | D5:.5 C#5:.5 D5:.5 B4:1.5 | C5:1 B4:.5 A4:1 G4:.5 | A4:3 | "
          "G4:1 D5:.5 E5:1.5 | D5:.5 C#5:.5 D5:.5 G5:1.5 | F#5:1 E5:.5 D5:1 B4:.5 | A4:1 F#4:.5 G4:1.5")
ROAD_1_CHORDS = ("G:1.5 C/G:1.5 | A/G:1.5 G:1.5 | C:1.5 Am7:1.5 | D:3 | G:1.5 C/G:1.5 | "
                 "A/G:1.5 G:1.5 | Bm7:1.5 Em7:1.5 | D7:1.5 G:1.5")
ROAD_2 = ("B4:1 E5:.5 F#5:1.5 | G5:.5 F#5:.5 E5:.5 D5:1.5 | C5:1 D5:.5 E5:1 C5:.5 | B4:3 | "
          "A4:1 B4:.5 C5:1 E5:.5 | D5:1.5 B4:1.5 | C5:1 B4:.5 A4:1 F#4:.5 | G4:3")
ROAD_2_CHORDS = ("Emadd9:3 | Cadd9:3 | Am7:3 | G/B:3 | Am7:3 | Bm7:1.5 Em7:1.5 | "
                 "Cmaj7:1.5 D7:1.5 | G:3")
FOG = ("E5:2 D5:.5 B4:.5 | C5:1.5 B4:1.5 | A4:1 B4:.5 C5:1 D5:.5 | B4:3 | "
       "E5:2 F#5:.5 G5:.5 | A5:1.5 G5:1 F#5:.5 | E5:1 D5:.5 C5:1 B4:.5 | A4:1.5 D5:1.5")
FOG_CHORDS = ("Em:3 | Cmaj7:3 | Am7:3 | B7sus4:1.5 B7:1.5 | Em:3 | Am:1.5 C:1.5 | "
              "Am7:1.5 D7:1.5 | Dsus4:1.5 D:1.5")


def walking_bass(chords: list[Chord], low: int, high: int) -> list[Note]:
    """Bass note on the first pulse and a chord tone above it on the second.

    The second note is the fifth above the bass when the chord has it, else
    the nearest other chord tone, so a slash chord such as A/G stays clean.
    """
    out = []
    for c in chords:
        root = bass_pitch(c, low, high)
        out.append(Note(c.t, 1.0, root))
        if c.d >= 3:
            upper = next(root + k for k in (7, 9, 5, 8, 4, 3) if (root + k) % 12 in c.pcs)
            out.append(Note(c.t + 1.5, 1.0, upper if upper <= high else upper - 12, v=70))
    return out


def build() -> Piece:
    intro = chords_at("G:3 | A/G:3 | G:3 | A/G:3", 1, B)
    a1 = chords_at(ROAD_1_CHORDS, 5, B) + chords_at(ROAD_2_CHORDS, 13, B)
    fog = chords_at(FOG_CHORDS, 21, B)
    a2 = chords_at(ROAD_1_CHORDS, 29, B) + chords_at(ROAD_2_CHORDS, 37, B)
    outro = chords_at("G:1.5 C/G:1.5 | A/G:1.5 G:1.5 | Cmaj7:3 | D7sus4:1.5 D7:1.5", 45, B)
    allc = intro + a1 + fog + a2 + outro

    beat = lambda bar: (bar - 1) * B  # noqa: E731

    clar = clarinet(dyn=[(0, .4), (beat(13), .45), (beat(19), .4), (beat(45), .35), (beat(49), .3)])
    clar.add(at(ROAD_1, 5, B)).add(at(ROAD_2, 13, B))
    clar.add(at("G4:1 D5:.5 E5:1.5 | D5:.5 C#5:.5 D5:.5 B4:1.5 | r:3 | r:3", 45, B, vel=65))

    flt = flute(dyn=[(0, .35), (beat(29), .45), (beat(37), .5), (beat(44), .4)])
    # Echoes of the flutter at the ends of the clarinet's phrases.
    flt.add(at("r:1.5 D6:.25 C#6:.25 D6:.25 B5:.75", 8, B, vel=70))
    flt.add(at("r:1.5 A5:.25 G#5:.25 A5:.25 F#5:.75", 12, B, vel=70))
    flt.add(at("r:1.5 G5:.25 F#5:.25 G5:.25 E5:.75", 16, B, vel=70))
    # Bars 29-36: a descant over the violins. Bars 37-44: the tune an octave up.
    flt.add(at("B5:1.5 C6:1.5 | C#6:1.5 B5:1.5 | C6:1.5 A5:1.5 | A5:1.5 F#5:1.5 | B5:1.5 C6:1.5 | "
               "C#6:1.5 D6:1.5 | "
               "D6:1.5 B5:1.5 | C6:1.5 B5:1.5", 29, B))
    flt.add(at(ROAD_2, 37, B, transpose=12, vel=65))

    ob = oboe(dyn=[(beat(21), .4), (beat(25), .5), (beat(27), .45), (beat(29), .35)])
    ob.add(at(FOG, 21, B))

    bsn = bassoon(dyn=[(0, .35), (beat(29), .4)])
    bsn.add(at("G2:3 | A2:3 | G2:3 | A2:3", 1, B, vel=70))
    bsn.add(walking_bass(a2, pitch("G2"), pitch("D3") + 5))
    bsn.add(at("G2:3 | A2:3 | C3:3 | D3:3", 45, B, vel=70))

    pz = pizz(dyn=[(0, .45), (beat(21), .3), (beat(29), .5), (beat(45), .4)])
    pz.add(walking_bass(intro + a1, pitch("E2"), pitch("D3") + 5))
    pz.add(walking_bass(a2 + outro, pitch("E2"), pitch("D3") + 5))

    hp = harp(dyn=[(0, .45), (beat(21), .4), (beat(29), .5), (beat(45), .4)])
    hp.add(arpeggio(intro + a1, [0, 2, 4, 5, 4, 2], 0.5, pitch("G2"), pitch("D5")))
    hp.add(arpeggio(fog, [0, 2, 4, 5], 0.75, pitch("E2"), pitch("E5")))
    hp.add(arpeggio(a2 + outro, [0, 2, 4, 5, 4, 2], 0.5, pitch("G2"), pitch("D5")))

    vla = violas(dyn=[(0, .25), (beat(5), .3), (beat(21), .32), (beat(29), .42), (beat(45), .28)])
    vla.add(pad(a1, pitch("B3"), pitch("G4"), 2))
    vla.add(pad(a2 + outro, pitch("B3"), pitch("A4"), 2))

    vc = cellos(dyn=[(0, .3), (beat(21), .35), (beat(29), .45), (beat(45), .3)])
    vc.add(pad(fog, pitch("E3"), pitch("B3"), 1))
    vc.add(at("G3:1.5 C4:1.5 | A3:1.5 B3:1.5 | C4:1.5 A3:1.5 | D4:1.5 F#3:1.5 | G3:1.5 E3:1.5 | "
              "A3:1.5 D3:1.5 | B3:1.5 E3:1.5 | D3:1.5 G3:1.5 | E3:1.5 G3:1.5 | C3:1.5 E3:1.5 | "
              "A2:1.5 C3:1.5 | B2:3 | A2:1.5 C3:1.5 | B2:1.5 E3:1.5 | C3:1.5 D3:1.5 | G2:3", 29, B))

    cb = basses(dyn=[(beat(21), .35), (beat(29), .3)])
    cb.add(roots(fog, pitch("E1") + 12, pitch("D#2") + 12))

    trem = Part("tremolo", 44, expressive=True, pan=-0.35, reverb=0.4, hp=200, legato=0.1,
                dyn=[(beat(21), .2), (beat(25), .35), (beat(27), .3), (beat(29), .15)])
    trem.add(pad(fog, pitch("G4"), pitch("E5"), 3))

    vln = violins(dyn=[(beat(29), .45), (beat(33), .5), (beat(37), .55), (beat(41), .6),
                       (beat(44), .5), (beat(45), .3)])
    vln.add(at(ROAD_1, 29, B)).add(at(ROAD_2, 37, B))

    hn = horns(dyn=[(beat(13), .25), (beat(21), .35), (beat(25), .45), (beat(29), .35),
                    (beat(37), .45), (beat(45), .3)])
    hn.add(pad(chords_at(ROAD_2_CHORDS, 13, B), pitch("D3"), pitch("B3"), 2))
    # Bars 21-28: a slow horn line beneath the oboe.
    hn.add(at("B3:3 | E4:3 | E4:1.5 C4:1.5 | F#3:1.5 D#4:1.5 | B3:3 | C4:3 | C4:1.5 D4:1.5 | A3:3", 21, B))
    hn.add(pad(a2, pitch("D3"), pitch("B3"), 2))

    gl = glock(dyn=[(0, .4)])
    for bar in (30, 34, 42):
        gl.add(at("r:1.5 D6:.25 C#6:.25 D6:.25 B5:.75", bar, B))
    gl.add(at("r:1.5 B5:1.5", 24, B, vel=60))
    gl.add(at("r:1.5 F#6:1.5", 28, B, vel=60))

    tp = timpani(dyn=[(0, .35)])
    tp.add(roll(beat(28) + 1.5, 1.5, pitch("D3"), v0=30, v1=75))
    for bar in (29, 37):
        tp.add(at("G2:1 r:2", bar, B, vel=75))

    kt = kit(dyn=[(0, .35)])
    kt.add(roll(beat(28) + 1, 2, 57, rate=0.0625, v0=15, v1=60))
    # A triangle on the second pulse of each fog bar, like a distant buoy bell.
    for bar in (21, 23, 25, 27):
        kt.add([Note(beat(bar) + 1.5, 1.0, 81, v=45)])

    parts = [clar, flt, ob, bsn, pz, hp, vla, vc, cb, trem, vln, hn, gl, tp, kt]
    return Piece("map", bpm=99, beats=48 * B, parts=parts, rt60=2.2, wet=0.3, lufs=-18.5,
                 chords=allc, tempo=breathe(99, B, [4, 20, 28, 44, 48], 0.05, span=1.5))
