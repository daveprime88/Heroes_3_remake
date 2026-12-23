"""Town: "Saltmere Hearth". F major, 3/4, 96 beats a minute, 52 bars.

The hearth tune puts the lantern motif into a slow waltz: F C D is the rise
to the sixth, and C B C A is the moth flutter through the raised fourth.
The texture stays in the middle register and leaves room for interface
sounds over it.

The track sits under menus, so it stays calm: the brass is horns only, the
percussion is one soft cymbal swell and two timpani notes, and the violins
stay below the top of the treble staff. Orchestra: flute, oboe, clarinet,
bassoon; horns; timpani, suspended cymbal, glockenspiel, harp, celesta;
first and second violins, violas, cellos and basses, arco and pizzicato.

Bars 1-4    Bowed strings over harp. The first violins play the flutter
            with a soft celesta an octave above.
Bars 5-12   The first violins play over a cello line and short waltz chords.
            The horns join an octave below for the second phrase.
Bars 13-20  The tune passes to the cellos, with the violas an octave above.
            The second violins take the waltz chords, and the flute answers
            at the phrase ends.
Bars 21-28  The oboe and clarinet begin the D minor duet. The second
            violins and violas join them halfway through.
Bars 29-36  Build: the violins and violas take the memory tune, doubled by
            oboe and clarinet, and the horns join. A cymbal swell and a harp
            sweep lead into bar 37.
Bars 37-44  The fullest part: the hearth tune on violins and clarinet, a flute
            descant, a horn counter-line, and arco cellos and basses.
Bars 45-52  Release: the violins and the flute an octave apart, the strings
            fade back to the harp of bar 1.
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
    h1 = chords_at(HEARTH_1_CHORDS, 5, B)
    h2 = chords_at(HEARTH_2_CHORDS, 13, B)
    a = h1 + h2
    m1 = chords_at(MEMORY_1_CHORDS, 21, B)
    m2 = chords_at(MEMORY_2_CHORDS, 29, B)
    mem = m1 + m2
    k1 = chords_at(HEARTH_1_CHORDS, 37, B)
    k2 = chords_at(HEARTH_2_CHORDS, 45, B)
    a2 = k1 + k2
    allc = intro + a + mem + a2
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Woodwinds ---------------------------------------------------------
    ob = oboe(dyn=[(beat(21), .36), (beat(26), .33), (beat(29), .28), (beat(35), .31), (beat(37), .25)])
    ob.add(at(MEMORY_1, 21, B))
    ob.add(at(MEMORY_2, 29, B, vel=60))
    cl = clarinet(dyn=[(beat(21), .3), (beat(26), .29), (beat(29), .26), (beat(35), .28), (beat(37), .3),
                       (beat(45), .3)])
    cl.add(at(MEMORY_1_HARMONY, 21, B))
    cl.add(at(MEMORY_2_HARMONY, 29, B, vel=60))
    cl.add(at(HEARTH_1, 37, B, vel=58))

    flt = flute(lp=7000, dyn=[(beat(13), .3), (beat(37), .27), (beat(41), .31), (beat(45), .27),
                              (beat(51), .22), (beat(53), .18)])
    # Bars 16 and 20: the flute answers the cellos while they hold a note.
    flt.add(at("r:1 F5:.5 E5:.5 D5:1", 16, B, vel=65))
    flt.add(at("r:1 C6:.5 A5:.5 F5:1", 20, B, vel=65))
    flt.add(at("A5:3 | Bb5:3 | A5:2 C6:1 | Bb5:2 G5:1 | A5:3 | F5:3 | G5:1.5 Bb5:1.5 | A5:3", 37, B))
    flt.add(at(HEARTH_2, 45, B, transpose=12, vel=55))

    bsn = bassoon(dyn=[(0, .35), (beat(29), .32), (beat(37), .36)])
    for bar in (8, 16, 44):
        bsn.add(at("r:1 C3:.5 D3:.5 E3:1", bar, B, vel=75))
    # Bars 29-36: the bass line an octave up, under the strings' build.
    bsn.add(roots(m2, pitch("C3"), pitch("B3")))

    # --- Horns -------------------------------------------------------------
    hn = horns(dyn=[(beat(9), .28), (beat(11), .34), (beat(13), .24), (beat(33), .24),
                    (beat(36), .27), (beat(36) + 2, .31),
                    (beat(37), .42), (beat(41), .45), (beat(45), .34), (beat(51), .26), (beat(53), .2)])
    hn.add(at(bars(HEARTH_1, 5, 8), 9, B, transpose=-12))
    hn.add(pad(within(m2, 33, 36, B), pitch("A3"), pitch("F4"), 2))
    # Bars 37-44: a tenor counter-line that moves while the violins hold.
    hn.add(at("A3:3 | Bb3:1 C4:1 D4:1 | C4:3 | Bb3:2 G3:1 | A3:2 F3:1 | D4:3 | C4:2 Bb3:1 | A3:3",
              37, B))
    hn.add(pad(k2, pitch("F3"), pitch("D4"), 2))

    # --- Strings -----------------------------------------------------------
    vln = violins(lp=6200, swell=.15,
                  dyn=[(0, .32), (beat(2), .36), (beat(4), .3), (beat(5), .42), (beat(6), .46),
                       (beat(8), .35), (beat(10), .48), (beat(12), .4), (beat(13), .28),
                       (beat(29), .4), (beat(33), .46), (beat(36), .49), (beat(37), .51), (beat(41), .56),
                       (beat(45), .5), (beat(49), .44), (beat(51), .36), (beat(53), .24)])
    flutter = "r:1 C5:.25 B4:.25 C5:.25 A4:.25 G4:1"
    for bar in (2, 4):
        vln.add(at(flutter, bar, B))
    vln.add(at(HEARTH_1, 5, B))
    vln.add(at(MEMORY_2, 29, B))
    vln.add(at(HEARTH_1, 37, B)).add(at(HEARTH_2, 45, B))

    # Bars 1-4: the second violins and violas hold the opening chords softly.
    vln2 = violins2(lp=5600, dyn=[(0, .32), (beat(3), .37), (beat(5), .26), (beat(13), .3),
                                 (beat(21), .24), (beat(25), .4), (beat(28), .36), (beat(29), .26),
                                 (beat(35), .32), (beat(37), .38), (beat(45), .33), (beat(51), .26)])
    vln2.add(at("A4:2 C5:1 | B4:1 r:2 | A4:2 C5:1 | Bb4:1 r:2", 1, B))
    vln2.add(at("C4:2 F4:1 | F4:3 | F4:2 C4:1 | F4:2 E4:1 | D4:2 F4:1 | F4:3 | E4:2 C4:1 | C4:3", 5, B))
    vln2.add(waltz(h2, pitch("C4"), pitch("A4")))
    vln2.add(pad(within(m1, 21, 24, B), pitch("D4"), pitch("A4"), 2))
    vln2.add(at(bars(MEMORY_1, 5, 8), 25, B))
    vln2.add(pad(m2, pitch("A4"), pitch("F5"), 1))
    vln2.add(at("A4:3 | Bb4:3 | A4:2 F4:1 | F4:2 E4:1 | D4:2 A4:1 | Bb4:2 D5:1 | "
                "C5:1 G4:1 E4:1 | F4:3", 37, B))
    vln2.add(pad(k2, pitch("C4"), pitch("A4"), 1))

    vla = violas(lp=5500, dyn=[(0, .32), (beat(5), .26), (beat(13), .42), (beat(17), .46),
                              (beat(20), .36), (beat(21), .2), (beat(25), .32), (beat(29), .34),
                              (beat(35), .42), (beat(37), .36), (beat(44), .3)])
    vla.add(at("C4:3 | D4:3 | F4:3 | F4:2 E4:1", 1, B))
    # Bars 13-20: the violas double the cellos an octave up, so a phone speaker keeps the tune.
    vla.add(at(HEARTH_2, 13, B))
    vla.add(at(bars(MEMORY_1_HARMONY, 5, 8), 25, B))
    vla.add(at(MEMORY_2_HARMONY, 29, B))
    vla.add(at(HEARTH_1, 37, B, transpose=-12))

    # The waltz and viola parts share samples. Keep them 5 cents apart on unisons.
    wz = Part("waltz", 48, pan=0.2, gain_db=14, reverb=0.32, detune=10, vel=(35, 80), hp=150,
              dyn=[(0, .4), (beat(13), .36), (beat(37), .45), (beat(49), .38)])
    wz.add(waltz(h1, pitch("A3"), pitch("F4")))
    wz.add(waltz(a2, pitch("A3"), pitch("F4")))

    vc = cellos(dyn=[(0, .32), (beat(5), .34), (beat(9), .3), (beat(13), .4), (beat(17), .4), (beat(20), .34),
                     (beat(21), .32), (beat(29), .36), (beat(37), .36), (beat(44) + 2, .36), (beat(45), .44),
                     (beat(51), .36),
                     (beat(53), .26)])
    # The cellos drop below the horns when they enter in bar 9.
    vc.add(at("F3:3 | F3:3 | F3:3 | C3:3", 1, B, vel=60))
    vc.add(at("F3:2 A3:1 | Bb3:2 D4:1 | C4:2 A3:1 | G3:2 E3:1 | D3:3 | Bb2:3 | C3:2 E3:1 | F3:3", 5, B))
    vc.add(at(HEARTH_2, 13, B, transpose=-12))
    vc.add(roots(mem, pitch("C3"), pitch("B3")))
    # Bar 44: the cellos and basses rest on beat 3 for the bassoon's pickup.
    vc.add(roots(k1[:-1], pitch("C3"), pitch("B3"))).add(at("F3:2 r:1", 44, B))
    vc.add(at("F3:3 | D3:3 | C3:3 | D3:2 C3:1 | Bb2:3 | C3:3 | C3:2 E3:1 | F3:3", 45, B))

    pz = pizz(dyn=[(0, .4), (beat(21), .3), (beat(37), .42)])
    pz.add(roots(intro + a + mem + a2, pitch("C2"), pitch("B2"), rhythm=[3]))

    cb = basses(dyn=[(beat(29), .26), (beat(35), .34), (beat(37), .36), (beat(45), .32), (beat(51), .24)])
    cb.add(roots(m2 + k1[:-1], pitch("C2"), pitch("B2"))).add(at("F2:2 r:1", 44, B))
    cb.add(roots(k2, pitch("C2"), pitch("B2")))

    # --- Harp, keyboards and percussion -------------------------------------
    hp = harp(gain_db=7, dyn=[(0, .33), (beat(21), .34), (beat(37), .3)])
    hp.add(arpeggio(intro, [0, 2, 4, 5, 6, 4], 0.5, pitch("F2"), pitch("C5")))
    hp.add(arpeggio(mem, [0, 2, 4, 5, 4, 2], 0.5, pitch("D2"), pitch("D5")))
    # C E G: the C7 under the sweep, and the fifth and the ninth of the F it lands on.
    hp.add(gliss(beat(36) + 1, 2.0, pitch("C3"), pitch("C6"), {0, 4, 7}))
    hp.add(arpeggio(a2, [0, None, 3, 4, 5, None], 0.5, pitch("F2"), pitch("C5")))

    cel = celesta(gain_db=8, dyn=[(0, .32)])
    for bar in (2, 4):
        cel.add(at(flutter, bar, B, transpose=12, vel=68))
    cel.add(at("r:2 A5:.5 F6:.5", 12, B, vel=60))
    cel.add(at("r:1 D6:.5 E6:.5 F6:1", 28, B, vel=55))

    gl = glock(gain_db=9, dyn=[(0, .28)])
    for bar in (39, 47):
        gl.add(at("r:1 C6:.25 B5:.25 C6:.25 A5:.25 G5:1", bar, B, vel=65))

    tp = timpani(dyn=[(0, .3)])
    tp.add(roll(beat(36), 3, pitch("C3"), v0=25, v1=60))
    tp.add(at("F2:3", 37, B, vel=70))
    tp.add(at("F2:3", 45, B, vel=55))

    kt = kit(dyn=[(0, .3)])
    kt.add(swell(beat(36) + 1, 2, v0=10, v1=50))

    parts = [ob, cl, flt, bsn, hn, vln, vln2, vla, wz, vc, pz, cb, hp, cel, gl, tp, kt]
    return Piece("town", bpm=96, beats=52 * B, parts=orchestra(parts), rt60=2.2, wet=0.32, lufs=-19.0,
                 chords=allc, tempo=breathe(96, B, [4, 12, 20, 28, 36, 44, 52], 0.07))
