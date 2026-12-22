"""Town, two or three lanterns lit: "Every Window Lit". F major, 3/4, 84 beats a minute, 44 bars.

This track plays in Saltmere when two or three lanterns are lit. It is the
warmest of the three town tracks: a broad string tune in long notes for
the full string section, like windows lighting up across the town. The
tune opens with the lantern motif, F C D, and its first phrase turns
through the moth flutter, D C B C A, over a G/F chord.

The strings carry the tune all the way through. The woodwinds and horns
only double the strings or fill the harmony. Orchestra: flute, oboe,
clarinet, bassoon; horns; timpani, suspended cymbal, harp; first and second
violins, violas, cellos and basses.

Bars 1-4    The cellos and violas play the motif under a held F in the
            violins, and the violins answer with the flutter.
Bars 5-12   The broad tune on the cellos and violas in unison, under soft
            held chords in the second violins.
Bars 13-20  The tune's second phrase on the first violins, the second violins
            a third below, a cello counter-line and the violas in the middle.
Bars 21-28  Build in B flat and G minor: the motif passes between the low
            strings and the violins every two bars, and the horns join. A
            timpani roll, a cymbal swell and a harp sweep lead into bar 29.
Bars 29-36  The fullest part: the second phrase on both violin sections and
            the clarinet, the violas a third below, the cello counter-line,
            horns, bassoon and arco basses.
Bars 37-44  Release: the opening of the tune on both violin sections with the
            violas a third below, then a plagal close on the cellos under a
            held F in the violins, which leads back to bar 1.
"""

from engine import Piece
from notation import Note, pitch
from pieces.common import *
from pieces.town_2 import F_MAJOR, thirds, tie_over

B = 3

INTRO_CHORDS = "F:3 | Bb/F:3 | F:3 | C7sus4:2 C7:1"
LIT_1 = ("F4:2 C5:1 | D5:2 F5:1 | D5:1.5 C5:.5 B4:1 | C5:1 A4:2 | Bb4:1 D5:1 F5:1 | A5:2 G5:1 | "
         "F5:1.5 E5:.5 D5:1 | C5:3")
LIT_1_CHORDS = "F:3 | Dm7:3 | G/F:3 | F:3 | Bb:3 | Dm:3 | Gm7:3 | C7sus4:2 C7:1"
LIT_2 = ("F4:2 C5:1 | D5:2 F5:1 | A5:2 F5:1 | G5:1.5 F5:.5 D5:1 | D5:1 F5:1 Bb5:1 | A5:2 F5:1 | "
         "G5:1 E5:1 C5:1 | F5:3")
LIT_2_CHORDS = "F:3 | Dm7:3 | Bbmaj7:3 | Gm7:3 | Bb:3 | F/C:3 | C7:3 | F:3"
BRIDGE_CHORDS = "Bb:3 | Eb/Bb:3 | Gm:3 | Eb:3 | Dm:3 | Bb:3 | Gm7:3 | C7:3"
CLOSE_CHORDS = "F:3 | Dm7:3 | G/F:3 | F:3 | Bb/F:3 | F:3 | Bb/F:3 | F:3"

# The cello counter-line under the second phrase: it falls while the tune climbs.
CELLO_2 = "C4:2 A3:1 | F3:2 C4:1 | D4:3 | Bb3:2 D4:1 | F3:1 Bb3:1 D4:1 | C4:2 A3:1 | Bb3:1 G3:1 E3:1 | A3:3"


def build() -> Piece:
    intro = chords_at(INTRO_CHORDS, 1, B)
    s1 = chords_at(LIT_1_CHORDS, 5, B)
    s2 = chords_at(LIT_2_CHORDS, 13, B)
    br = chords_at(BRIDGE_CHORDS, 21, B)
    cl2 = chords_at(LIT_2_CHORDS, 29, B)
    close = chords_at(CLOSE_CHORDS, 37, B)
    allc = intro + s1 + s2 + br + cl2 + close
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Strings -----------------------------------------------------------
    # A lower dynamic with more gain, a solo layer 4 dB quieter than SECTION_LAYERS
    # and a low-pass at 5 kHz keep the violins' tone soft on a phone speaker.
    vln = violins(lp=5000, gain_db=1.5, layers=[(40, -13.0, 0.0)],
                  dyn=[(0, .3), (beat(3), .4), (beat(4) + 2.5, .38), (beat(5), .26), (beat(13), .46),
                       (beat(17), .52), (beat(20), .46), (beat(21), .4), (beat(23), .46), (beat(27), .54), (beat(28), .58),
                       (beat(29), .56), (beat(33), .58), (beat(35), .56), (beat(36), .52),
                       (beat(37), .34), (beat(41), .3), (beat(45), .26)])
    # Bars 1-2: the F held over from bar 44, then the flutter.
    vln.add(at("r:3 | r:3 | C5:1.5 B4:.5 C5:1 | Bb4:2 G4:1", 1, B, vel=64))
    vln.add(at(LIT_2, 13, B))
    vln.add(at("G4:2 D5:1 | Eb5:3", 23, B)).add(at("D5:2 Bb4:1 | Bb4:1 G4:1 E4:1", 27, B))
    vln.add(at(LIT_2, 29, B))
    vln.add(at(bars(LIT_1, 1, 4), 37, B)).add([Note(beat(41), 18, pitch("F5"), 60)])

    vln2 = violins2(lp=6000, dyn=[(0, .26), (beat(5), .26), (beat(13), .36), (beat(21), .3), (beat(23), .4),
                         (beat(25), .34), (beat(27), .46), (beat(29), .54), (beat(33), .58),
                         (beat(36), .5), (beat(37), .4), (beat(41), .3), (beat(45), .26)])
    vln2.add(at("r:3 | Bb4:3 | A4:3 | G4:2 E4:1", 1, B, vel=70))
    vln2.add(pad(s1, pitch("C5"), pitch("A5"), 2))
    vln2.add(thirds(at(LIT_2, 13, B), s2, F_MAJOR, pitch("G3")))
    # Bars 21-28: held notes while the low strings call, a third below the violins' answers.
    vln2.add(at("F5:3 | G5:3", 21, B, vel=60)).add(at("F5:3 | F5:3", 25, B, vel=60))
    vln2.add(at("D4:2 Bb4:1 | G4:3", 23, B)).add(at("Bb4:2 G4:1 | G4:1 E4:1 C4:1", 27, B))
    vln2.add(at(LIT_2, 29, B))
    vln2.add(at(bars(LIT_1, 1, 4), 37, B))
    # The A of bar 44 is held across the loop point into bar 1.
    vln2.add(at("D5+Bb4:3 | C5+A4:3 | D5+Bb4:3 | C5:3", 41, B))
    vln2.add([Note(beat(44), 2 * B, pitch("A4"))])

    vla = violas(dyn=[(0, .3), (beat(5), .4), (beat(9), .44), (beat(12), .38), (beat(13), .32),
                      (beat(21), .44), (beat(25), .5), (beat(28), .5), (beat(29), .5), (beat(33), .54),
                      (beat(36), .46), (beat(37), .4), (beat(41), .3), (beat(45), .28)])
    vla.add(at("F3:2 C4:1 | D4:3", 1, B, vel=70))
    vla.add(at(LIT_1, 5, B, transpose=-12))
    vla.add(pad(s2, pitch("C4"), pitch("A4"), 2))
    vla.add(at("Bb3:2 F4:1 | G4:3", 21, B)).add(at("D4:2 A4:1 | Bb4:3", 25, B))
    vla.add(pad(within(br, 23, 24, B), pitch("G3"), pitch("Eb4"), 1))
    vla.add(pad(within(br, 27, 28, B), pitch("G3"), pitch("E4"), 1))
    vla.add(thirds(at(LIT_2, 29, B), cl2, F_MAJOR, pitch("C3")))
    vla.add(thirds(at(bars(LIT_1, 1, 4), 37, B), close, F_MAJOR, pitch("C3")))
    vla.add(pad(within(close, 41, 44, B), pitch("C4"), pitch("F4"), 1))

    # The cellos lead in bars 1-2, 5-12, 21-22, 25-26 and 41-44. Elsewhere they
    # hold or play a counter-line a step below the violins.
    vc = cellos(dyn=[(0, .32), (beat(3), .2), (beat(4) + 2.5, .22), (beat(5), .42), (beat(9), .46),
                     (beat(12), .4), (beat(13), .32), (beat(20) + 2.5, .32),
                     (beat(21), .46), (beat(22) + 2.5, .46), (beat(23), .34), (beat(24) + 2.5, .36),
                     (beat(25), .5), (beat(26) + 2.5, .5), (beat(27), .38), (beat(28), .4),
                     (beat(29), .4), (beat(33), .42), (beat(36), .38), (beat(37), .24), (beat(40), .26),
                     (beat(41), .4), (beat(44), .34), (beat(45), .32)])
    vc.add(at("F3:2 C4:1 | D4:3 | C4:3 | C4:3", 1, B, vel=70))
    vc.add(at(LIT_1, 5, B, transpose=-12))
    vc.add(at(CELLO_2, 13, B))
    vc.add(at("Bb3:2 F4:1 | G4:3 | G3:3 | G3:3 | D4:2 A4:1 | Bb4:3 | Bb3:3 | G3:1 E3:1 C3:1", 21, B))
    vc.add(at(CELLO_2, 29, B))
    vc.add(at("D4:2 C4:1 | C4:3 | D4:1.5 C4:.5 Bb3:1 | A3:3", 41, B))

    cb = basses(dyn=[(0, .26), (beat(3), .2), (beat(4) + 2.5, .22), (beat(5), .3), (beat(13), .3),
                     (beat(21), .3), (beat(27), .32), (beat(28), .38), (beat(29), .42), (beat(36), .36),
                     (beat(37), .22), (beat(41), .24), (beat(45), .26)])
    cb.add(tie_over(roots(allc[1:], pitch("C2"), pitch("B2")), beat(45), B))

    # --- Woodwinds ---------------------------------------------------------
    cl = clarinet(dyn=[(beat(23), .3), (beat(28), .38), (beat(29), .36), (beat(33), .4), (beat(36), .34)])
    cl.add(at("G4:2 D5:1 | Eb5:3", 23, B, vel=60)).add(at("D5:2 Bb4:1 | Bb4:1 G4:1 E4:1", 27, B, vel=60))
    cl.add(at(LIT_2, 29, B, vel=60))

    ob = oboe(dyn=[(0, .3)])
    # Bar 12: the oboe answers while the low tune holds its C.
    ob.add(at("r:1 C5:.5 B4:.5 C5:.5 A4:.5", 12, B, vel=60))

    fl = flute(dyn=[(0, .28)])
    # Bar 20: the flutter answers the first violins' cadence.
    fl.add(at("r:1 C5:.5 B4:.5 C5:.5 A4:.5", 20, B, vel=60))

    bsn = bassoon(dyn=[(beat(21), .26), (beat(28), .34), (beat(29), .36), (beat(36), .3)])
    # Bars 21-36: the bass line an octave up, which a phone speaker can play.
    bsn.add(roots(br + cl2, pitch("C3"), pitch("B3")))

    # --- Horns -------------------------------------------------------------
    hn = horns(dyn=[(beat(21), .2), (beat(25), .26), (beat(28), .3), (beat(29), .3), (beat(33), .32),
                    (beat(36), .28), (beat(37), .2)])
    hn.add(pad(br, pitch("F3"), pitch("D4"), 2))
    hn.add(pad(cl2, pitch("F3"), pitch("D4"), 3))

    # --- Harp and percussion -------------------------------------------------
    hp = harp(dyn=[(0, .3), (beat(13), .32), (beat(29), .36), (beat(37), .3)])
    hp.add(arpeggio(s1 + s2, [0, 2, 4], 1.0, pitch("F2"), pitch("F4")))
    # C E G Bb: the C7 under the sweep into bar 29.
    hp.add(gliss(beat(28) + 1, 2.0, pitch("C3"), pitch("C6"), {0, 4, 7, 10}))
    hp.add(arpeggio(cl2, [0, 2, 4, 5, 4, 2], 0.5, pitch("F2"), pitch("C5")))
    hp.add(arpeggio(close, [0, 2, 4], 1.0, pitch("F3"), pitch("A4")))

    tp = timpani(dyn=[(0, .3)])
    tp.add(roll(beat(28), 3, pitch("C3"), v0=25, v1=65))
    tp.add(at("F2:3", 29, B, vel=72))
    tp.add(at("F2:3", 33, B, vel=58))

    kt = kit(dyn=[(0, .3)])
    kt.add(swell(beat(28) + 1, 2, v0=10, v1=50))

    parts = [vln, vln2, vla, vc, cb, cl, ob, fl, bsn, hn, hp, tp, kt]
    return Piece("town_3", bpm=84, beats=44 * B, parts=orchestra(parts), rt60=2.2, wet=0.32, lufs=-19.0,
                 chords=allc, tempo=breathe(84, B, [4, 12, 20, 28, 36, 40, 44], 0.06))
