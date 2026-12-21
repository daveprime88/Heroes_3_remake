"""Town: "Saltmere Hearth". F major, 3/4, 96 beats a minute, 52 bars.

The hearth tune puts the lantern motif into a slow waltz: F C D is the rise
to the sixth, and C B C A is the moth flutter through the raised fourth.
The texture stays in the middle register and leaves room for interface
sounds over it.

Bars 1-4    Harp and celesta, with the flutter over a G/F chord.
Bars 5-20   The hearth tune on horn over a pizzicato waltz; cellos answer.
Bars 21-36  D minor: oboe and clarinet in thirds over harp, then back to F.
Bars 37-52  The tune on violins with a flute descant and a cello counter-line.
"""

from engine import Piece
from notation import Chord, Note, pitch, voice
from pieces.common import *

B = 3

HEARTH_1 = ("F4:2 C5:1 | D5:3 | C5:1 B4:.5 C5:.5 A4:1 | G4:3 | F4:2 C5:1 | D5:1 E5:1 F5:1 | "
            "E5:1 C5:1 G4:1 | A4:3")
HEARTH_1_CHORDS = "F:3 | Bb/F:3 | F:3 | C7sus4:2 C:1 | Dm:3 | Bb:3 | C7:3 | F:3"
HEARTH_2 = ("F4:2 C5:1 | D5:2 F5:1 | E5:1 D5:.5 E5:.5 C5:1 | A4:3 | Bb4:2 D5:1 | C5:1 A4:1 F4:1 | "
            "G4:1.5 A4:.5 Bb4:1 | F4:3")
HEARTH_2_CHORDS = "F:3 | Bb:3 | Am7:3 | Dm:3 | Gm7:3 | F/C:3 | C7:3 | F:3"
MEMORY_1 = ("A4:2 D5:1 | C5:1 Bb4:1 A4:1 | G4:2 Bb4:1 | A4:3 | A4:1 D5:1 E5:1 | F5:2 E5:.5 D5:.5 | "
            "E5:1.5 D5:.5 C#5:1 | D5:3")
MEMORY_1_HARMONY = ("F4:2 F4:1 | D4:1 D4:1 F4:1 | D4:2 D4:1 | C#4:3 | F4:1 F4:1 G4:1 | "
                    "A4:2 G4:.5 F4:.5 | G4:1.5 F4:.5 E4:1 | F4:3")
MEMORY_1_CHORDS = "Dm:3 | Bb:2 F/A:1 | Gm:3 | A7:3 | Dm:3 | Bbmaj7:3 | A7:3 | Dm:3"
MEMORY_2 = ("A4:2 D5:1 | C5:1 Bb4:1 A4:1 | G4:2 Bb4:1 | A4:3 | F4:1 A4:1 C5:1 | Bb4:2 A4:.5 G4:.5 | "
            "A4:1.5 G4:.5 F4:1 | E4:2 G4:1")
MEMORY_2_HARMONY = ("F4:2 F4:1 | D4:1 D4:1 F4:1 | D4:2 D4:1 | C#4:3 | C4:1 F4:1 A4:1 | G4:2 F4:.5 E4:.5 | "
                    "F4:1.5 E4:.5 C4:1 | C4:2 E4:1")
MEMORY_2_CHORDS = "Dm:3 | Bb:2 F/A:1 | Gm:3 | A7:3 | F:3 | Gm7:3 | F/C:3 | C7:3"


def waltz(chords: list[Chord], low: int, high: int) -> list[Note]:
    """Short chords on beats 2 and 3 of each bar, as in a slow waltz."""
    out, prev = [], None
    for c in chords:
        v = voice(c, low, high, 3, prev)
        prev = v
        for b in (1.0, 2.0):
            if b < c.d:
                out += [Note(c.t + b, 0.55, p, v=62 if b == 1 else 55) for p in v]
    return out


def build() -> Piece:
    intro = chords_at("F:3 | G/F:3 | F:3 | C7sus4:2 C7:1", 1, B)
    a = chords_at(HEARTH_1_CHORDS, 5, B) + chords_at(HEARTH_2_CHORDS, 13, B)
    mem = chords_at(MEMORY_1_CHORDS, 21, B) + chords_at(MEMORY_2_CHORDS, 29, B)
    a2 = chords_at(HEARTH_1_CHORDS, 37, B) + chords_at(HEARTH_2_CHORDS, 45, B)
    allc = intro + a + mem + a2
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    hn = horns(dyn=[(0, .4), (beat(9), .45), (beat(13), .42), (beat(19), .4), (beat(21), .3)])
    hn.add(at(HEARTH_1, 5, B)).add(at(HEARTH_2, 13, B))
    hn.add(pad(a2, pitch("C3"), pitch("A3"), 2))

    vc = cellos(dyn=[(0, .3), (beat(13), .38), (beat(21), .32), (beat(37), .4), (beat(45), .45),
                     (beat(51), .38), (beat(53), .28)])
    vc.add(at("F3:3 | D3:3 | C3:3 | D3:2 C3:1 | Bb2:3 | C3:3 | C3:2 E3:1 | F3:3", 13, B))
    vc.add(roots(mem, pitch("C3"), pitch("B3")))
    vc.add(at("F3:3 | D3:3 | C3:3 | D3:2 C3:1 | Bb2:3 | C3:3 | C3:2 E3:1 | F3:3", 45, B))

    bsn = bassoon(dyn=[(0, .35)])
    for bar in (8, 16, 44):
        bsn.add(at("r:1 C3:.5 D3:.5 E3:1", bar, B, vel=75))

    pz = pizz(dyn=[(0, .4), (beat(21), .3), (beat(37), .45)])
    pz.add(roots(intro + a + mem + a2, pitch("C2"), pitch("B2"), rhythm=[3]))

    # Violas play the waltz chords with the short "fast strings" preset.
    vla = Part("waltz", 48, pan=0.2, gain_db=16, reverb=0.32, vel=(35, 80), hp=150,
               dyn=[(0, .4), (beat(37), .45)])
    vla.add(waltz(a, pitch("A3"), pitch("F4")))
    vla.add(waltz(a2, pitch("A3"), pitch("F4")))

    ob = oboe(dyn=[(beat(21), .42), (beat(26), .5), (beat(29), .45), (beat(35), .38)])
    ob.add(at(MEMORY_1, 21, B)).add(at(MEMORY_2, 29, B))
    cl = clarinet(dyn=[(beat(21), .38), (beat(26), .45), (beat(29), .4), (beat(35), .35)])
    cl.add(at(MEMORY_1_HARMONY, 21, B)).add(at(MEMORY_2_HARMONY, 29, B))

    strings = violins2(gain_db=4, dyn=[(beat(21), .22), (beat(26), .3), (beat(29), .26), (beat(37), .2)])
    strings.add(pad(mem, pitch("D3") + 12, pitch("A4"), 2))

    hp = harp(dyn=[(0, .45), (beat(21), .45), (beat(37), .35)])
    hp.add(arpeggio(intro, [0, 2, 4, 5, 6, 4], 0.5, pitch("F2"), pitch("C5")))
    hp.add(arpeggio(mem, [0, 2, 4, 5, 4, 2], 0.5, pitch("D2"), pitch("D5")))
    hp.add(arpeggio(a2, [0, None, 3, 4, 5, None], 0.5, pitch("F2"), pitch("C5")))

    cel = celesta(dyn=[(0, .45)])
    cel.add(at("r:1 C6:.25 B5:.25 C6:.25 A5:.25 G5:1", 2, B))
    cel.add(at("r:1 C6:.25 B5:.25 C6:.25 A5:.25 G5:1", 4, B))
    cel.add(at("r:2 A5:.5 F6:.5", 12, B, vel=60))
    cel.add(at("r:1 D6:.5 E6:.5 F6:1", 28, B, vel=55))

    vln = violins(dyn=[(beat(37), .4), (beat(41), .5), (beat(45), .48), (beat(49), .52), (beat(51), .42), (beat(53), .25)])
    vln.add(at(HEARTH_1, 37, B)).add(at(HEARTH_2, 45, B))

    flt = flute(dyn=[(beat(37), .35), (beat(45), .4), (beat(51), .32), (beat(53), .2)])
    flt.add(at("A5:3 | Bb5:3 | A5:2 C6:1 | Bb5:2 G5:1 | A5:3 | F5:3 | G5:1.5 Bb5:1.5 | A5:3", 37, B))
    flt.add(at(HEARTH_2, 45, B, transpose=12, vel=55))

    gl = glock(dyn=[(0, .35)])
    for bar in (39, 47):
        gl.add(at("r:1 C6:.25 B5:.25 C6:.25 A5:.25 G5:1", bar, B, vel=65))

    kt = kit(dyn=[(0, .3)])
    kt.add(roll(beat(36) + 1, 2, 57, rate=0.0625, v0=10, v1=50))

    parts = [hn, vc, bsn, pz, vla, ob, cl, strings, hp, cel, vln, flt, gl, kt]
    return Piece("town", bpm=96, beats=52 * B, parts=parts, rt60=2.0, wet=0.3, lufs=-19.0,
                 chords=allc, tempo=breathe(96, B, [4, 12, 20, 28, 36, 44, 52], 0.07))
