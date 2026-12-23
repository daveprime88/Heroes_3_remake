"""Adventure map: "Roads in the Starry Fog". G major, 6/8, 48 bars.

A 6/8 bar is three quarter-note beats here, so an eighth note is 0.5 and the
two main pulses fall on beats 0 and 1.5. The tempo is 66 dotted quarters a
minute (99 quarter notes).

The road tune reshapes the lantern motif: the same rise to the sixth
(G D E) and the same flutter through the raised fourth (D C# D B).

The track is heard longest, so its arc stays gentle: strings, woodwinds
and horns, with no trumpets, trombones or cymbal crash, and percussion only
at the turns. Orchestra: flute, oboe, clarinet, bassoon; horns; timpani,
suspended cymbal, triangle, glockenspiel, harp; first and second violins,
violas, cellos and basses, arco, pizzicato and tremolo.

Bars 1-4    The second violins rise over two cello pulses per bar.
Bars 5-12   The first violins play the road tune. The clarinet joins the
            second phrase and the flute echoes the flutter.
Bars 13-20  The cellos answer the first violins. The second violins and
            violas sustain the chords.
Bars 21-28  The violas play the E minor fog tune an octave below the oboe.
            The flute doubles the oboe as the fog lifts, and a soft timpani
            roll and cymbal swell lead into bar 29.
Bars 29-36  The fullest part: the tune on violins and clarinet, flute
            descant, horn chords, cello counter-line and arco basses.
Bars 37-44  The flute and violins share the second half, the horns take the
            counter-line from bar 13, and the strings fade.
Bars 45-48  The pulse thins out, and soft horn chords in bars 47-48 lead back
            to bar 1.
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

# A tenor counter-line under the second half of the road tune. The cellos
# play it in bars 13-20 and the horns take it over in bars 37-44.
CELLO_COUNTER = ("E3:1.5 G3:1.5 | C4:3 | A3:1.5 C4:1.5 | B3:3 | C4:1.5 E4:1.5 | D4:1.5 B3:1.5 | "
                 "E4:1.5 D4:1.5 | G3:1.5 B3:1.5")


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
    r1 = chords_at(ROAD_1_CHORDS, 5, B)
    r2 = chords_at(ROAD_2_CHORDS, 13, B)
    a1 = r1 + r2
    fog = chords_at(FOG_CHORDS, 21, B)
    s1 = chords_at(ROAD_1_CHORDS, 29, B)
    s2 = chords_at(ROAD_2_CHORDS, 37, B)
    a2 = s1 + s2
    outro = chords_at("G:1.5 C/G:1.5 | A/G:1.5 G:1.5 | Cmaj7:3 | D7sus4:1.5 D7:1.5", 45, B)
    allc = intro + a1 + fog + a2 + outro

    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Woodwinds ---------------------------------------------------------
    clar = clarinet(dyn=[(beat(9), .27), (beat(12), .3), (beat(29), .32), (beat(37), .29),
                         (beat(45), .32), (beat(49), .28)])
    clar.add(at(bars(ROAD_1, 5, 8), 9, B, vel=65))
    # Bars 29-36: the clarinet doubles the violins' tune, for a warmer unison.
    clar.add(at(ROAD_1, 29, B, vel=60))
    clar.add(at("G4:1 D5:.5 E5:1.5 | D5:.5 C#5:.5 D5:.5 B4:1.5 | r:3 | r:3", 45, B, vel=65))

    flt = flute(lp=7000, dyn=[(0, .3), (beat(25), .25), (beat(28), .3), (beat(29), .27), (beat(37), .28),
                              (beat(41), .26), (beat(44), .22)])
    # Echoes of the flutter at the ends of the phrases.
    flt.add(at("r:1.5 D6:.25 C#6:.25 D6:.25 B5:.75", 8, B, vel=70))
    flt.add(at("r:1.5 A5:.25 G#5:.25 A5:.25 F#5:.75", 12, B, vel=70))
    flt.add(at("r:1.5 G5:.25 F#5:.25 G5:.25 E5:.75", 16, B, vel=70))
    # Bars 25-28: the flute doubles the oboe an octave up as the fog lifts.
    flt.add(at(bars(FOG, 5, 8), 25, B, transpose=12, vel=55))
    # Bars 29-36: a descant over the violins. Bars 37-44: the tune an octave up.
    flt.add(at("B5:1.5 C6:1.5 | C#6:1.5 B5:1.5 | C6:1.5 A5:1.5 | A5:1.5 F#5:1.5 | B5:1.5 C6:1.5 | "
               "C#6:1.5 D6:1.5 | "
               "D6:1.5 B5:1.5 | C6:1.5 B5:1.5", 29, B))
    flt.add(at(ROAD_2, 37, B, transpose=12, vel=55))

    ob = oboe(dyn=[(beat(21), .32), (beat(25), .37), (beat(27), .34), (beat(29), .28), (beat(37), .29)])
    ob.add(at(FOG, 21, B))
    # Bars 37-40: the oboe joins the first violins for half a phrase.
    ob.add(at(bars(ROAD_2, 1, 4), 37, B, vel=55))

    bsn = bassoon(dyn=[(0, .25), (beat(29), .34), (beat(41), .36)])
    bsn.add(at("G2:3 | A2:3 | G2:3 | A2:3", 1, B, vel=70))
    bsn.add(walking_bass(a2, pitch("G2"), pitch("D3") + 5))
    bsn.add(at("G2:3 | A2:3 | C3:3 | D3:3", 45, B, vel=70))

    # --- Horns -------------------------------------------------------------
    hn = horns(dyn=[(beat(21), .35), (beat(25), .45), (beat(29), .32), (beat(33), .34),
                    (beat(37), .48), (beat(41), .42), (beat(45), .3)])
    # Bars 21-28: a slow horn line beneath the oboe.
    hn.add(at("B3:3 | E4:3 | E4:1.5 C4:1.5 | F#3:1.5 D#4:1.5 | B3:3 | C4:3 | C4:1.5 D4:1.5 | A3:3", 21, B))
    hn.add(pad(s1, pitch("G3"), pitch("E4"), 2))
    hn.add(at(CELLO_COUNTER, 37, B))
    # Bars 47-48: soft horn chords after the clarinet's last phrase, into the loop.
    hn.add(at("B3+E4:3 | C4+A4:1.5 C4+F#4:1.5", 47, B, vel=45))

    # --- Strings -----------------------------------------------------------
    pz = pizz(gain_db=14, dyn=[(0, .45), (beat(5), .5), (beat(13), .42), (beat(21), .3),
                               (beat(29), .48), (beat(45), .45)])
    pz.add(walking_bass(intro + a1, pitch("E2"), pitch("D3") + 5))
    pz.add(walking_bass(a2 + outro, pitch("E2"), pitch("D3") + 5))

    vln = violins(lp=6500, swell=.14,
                  dyn=[(beat(5), .4), (beat(7), .46), (beat(8), .38), (beat(10), .48), (beat(12), .38),
                       (beat(13), .44), (beat(17), .5), (beat(20), .38), (beat(29), .5), (beat(33), .56),
                       (beat(37), .58), (beat(41), .52), (beat(44), .42), (beat(45), .3)])
    vln.add(at(ROAD_1, 5, B))
    vln.add(at(ROAD_2, 13, B))
    vln.add(at(ROAD_1, 29, B)).add(at(ROAD_2, 37, B))

    vln2 = violins2(lp=5500,
                    dyn=[(0, .35), (beat(3), .4), (beat(5), .24), (beat(13), .28), (beat(17), .34), (beat(21), .24),
                         (beat(29), .38), (beat(37), .42), (beat(41), .36), (beat(45), .24)])
    vln2.add(at("B4:1.5 D5:1.5 | C#5:3 | B4:1.5 D5:1.5 | E5:1.5 C#5:1.5", 1, B))
    vln2.add(at("D4:1.5 E4:1.5 | E4:1.5 D4:1.5 | E4:3 | F#4:3 | D4:1.5 E4:1.5 | "
                "E4:1.5 D4:1.5 | F#4:1.5 G4:1.5 | F#4:1.5 D4:1.5", 5, B))
    vln2.add(pad(r2, pitch("D4"), pitch("B4"), 2))
    vln2.add(pad(a2, pitch("D4"), pitch("B4"), 2))

    vla = violas(lp=5500, dyn=[(0, .32), (beat(5), .28), (beat(13), .3), (beat(21), .4),
                               (beat(25), .47), (beat(28), .38), (beat(29), .34),
                               (beat(37), .38), (beat(41), .32), (beat(45), .26)])
    vla.add(at("G3+D4:3 | A3+E4:3 | G3+D4:3 | A3+E4:3", 1, B, vel=60))
    vla.add(at("B3:1.5 C4:1.5 | C#4:1.5 B3:1.5 | C4:3 | A3:3 | B3:1.5 C4:1.5 | "
               "C#4:1.5 B3:1.5 | D4:1.5 B3:1.5 | C4:1.5 B3:1.5", 5, B))
    vla.add(pad(r2, pitch("G3"), pitch("D4"), 1))
    vla.add(at(FOG, 21, B, transpose=-12))
    vla.add(at(ROAD_1, 29, B, transpose=-12))
    vla.add(pad(s2 + outro, pitch("G3"), pitch("D4"), 2))

    vc = cellos(dyn=[(0, .36), (beat(4), .31), (beat(5), .34), (beat(9), .38), (beat(13), .38),
                     (beat(17), .42), (beat(20), .32), (beat(21), .28), (beat(29), .35),
                     (beat(41), .36), (beat(45), .3)])
    # The cellos mark both pulses while the plucked bass returns to G each bar.
    vc.add(at("G3:1 D3:.5 B2:1.5 | A2:1 E3:.5 A3:1.5 | G3:1 D3:.5 B2:1.5 | A2:1 E3:.5 A3:1.5", 1, B))
    vc.add(at("G3:1.5 E3:1.5 | A3:1.5 G3:1.5 | E3:1.5 A2:1.5 | D3:1.5 F#3:1.5 | "
              "G3:1.5 E3:1.5 | A3:1.5 G3:1.5 | B2:1.5 E3:1.5 | D3:1.5 G3:1.5", 5, B))
    vc.add(at(CELLO_COUNTER, 13, B))
    vc.add(pad(fog, pitch("E3"), pitch("B3"), 1))
    vc.add(at("G3:1.5 C4:1.5 | A3:1.5 B3:1.5 | C4:1.5 A3:1.5 | D4:1.5 F#3:1.5 | G3:1.5 E3:1.5 | "
              "A3:1.5 D3:1.5 | B3:1.5 E3:1.5 | D3:1.5 G3:1.5 | E3:1.5 G3:1.5 | C3:1.5 E3:1.5 | "
              "A2:1.5 C3:1.5 | B2:3 | A2:1.5 C3:1.5 | B2:1.5 E3:1.5 | C3:1.5 D3:1.5 | G2:3", 29, B))

    cb = basses(dyn=[(beat(21), .35), (beat(29), .38), (beat(37), .4), (beat(41), .34)])
    cb.add(roots(fog + a2, pitch("E2"), pitch("D#3")))

    trem = tremolo(dyn=[(beat(21), .2), (beat(25), .35), (beat(27), .3), (beat(29), .15)])
    trem.add(pad(fog, pitch("G4"), pitch("E5"), 3))

    # --- Harp and percussion -----------------------------------------------
    hp = harp(gain_db=5, dyn=[(0, .32), (beat(21), .28), (beat(29), .38), (beat(45), .32)])
    hp.add(arpeggio(intro + a1, [0, 2, 4, 5, 4, 2], 0.5, pitch("G2"), pitch("D5")))
    hp.add(arpeggio(fog, [0, 2, 4, 5], 0.75, pitch("E2"), pitch("E5")))
    # D F# A: the Dsus4 and D under the sweep, and the D that resolves to G.
    hp.add(gliss(beat(28) + 1.5, 1.5, pitch("D3"), pitch("D6"), {2, 6, 9}))
    hp.add(arpeggio(a2 + outro, [0, 2, 4, 5, 4, 2], 0.5, pitch("G2"), pitch("D5")))

    gl = glock(gain_db=10, dyn=[(0, .3)])
    for bar in (30, 34, 42):
        gl.add(at("r:1.5 D6:.25 C#6:.25 D6:.25 B5:.75", bar, B))
    gl.add(at("r:1.5 B5:1.5", 24, B, vel=60))
    gl.add(at("r:1.5 F#6:1.5", 28, B, vel=60))

    tp = timpani(dyn=[(0, .35)])
    tp.add(roll(beat(28) + 1.5, 1.5, pitch("D3"), v0=30, v1=75))
    for bar in (29, 37):
        tp.add(at("G2:1 r:2", bar, B, vel=75))

    kt = kit(dyn=[(0, .35)])
    kt.add(swell(beat(28) + 1, 2, v0=15, v1=55))
    # A triangle on the second pulse of each fog bar, like a distant buoy bell.
    for bar in (21, 23, 25, 27):
        kt.add([Note(beat(bar) + 1.5, 1.0, 81, v=45)])

    parts = [clar, flt, ob, bsn, hn, pz, vln, vln2, vla, vc, cb, trem, hp, gl, tp, kt]
    return Piece("map", bpm=99, beats=48 * B, parts=orchestra(parts), rt60=2.4, wet=0.32, lufs=-18.5,
                 chords=allc, tempo=breathe(99, B, [4, 20, 28, 44, 48], 0.05, span=1.5))
