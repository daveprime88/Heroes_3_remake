"""Adventure map, second area: "Millwheel and Marsh". C major, 6/8, 44 bars.

This track plays in the mill country and the marsh, in the middle of the
adventure. It belongs to the family of "Roads in the Starry Fog" (map.py):
the same 6/8 metre, a key one fifth below (C major, the subdominant of G),
and the same lantern motif. Here the rise is C G A and the flutter through
the raised fourth is G F# G E. The marsh section puts the motif in A minor:
A E F, then the flutter E D# E C.

A 6/8 bar is three quarter-note beats, so an eighth note is 0.5 and the two
main pulses fall on beats 0 and 1.5. The tempo is 56 dotted quarters a
minute (84 quarter notes), slower than the first map track.

The walking tune moves in even dotted-quarter strides with wide leaps, over
cellos that roll in eighth notes like a turning mill wheel. The strings carry
every tune. Woodwinds and horns only double the strings or answer for a bar.
There is no celesta, glockenspiel or pizzicato, and the harp plays only the
sweep into bar 29. Orchestra: flute, oboe, clarinet, bassoon; horns;
timpani, suspended cymbal, harp; first and second violins, violas, cellos
(a tune part and a rolling part) and basses, arco and tremolo.

Bars 1-4    The rolling cellos, a held bass C and soft second violins. The
            violas sing the rise (C G A), and the horns answer with the
            flutter.
Bars 5-12   The walking tune on the first violins, with the violas an octave
            below. Second violins hold soft chords.
Bars 13-20  The answer phrase on first and second violins in unison, with a
            viola counter-line, and a brief flute echo of the flutter.
Bars 21-28  The marsh: A minor. The cellos carry the tune with the violas an
            octave above, over a slow rocking bass and soft tremolo. A timpani
            roll, a cymbal swell and a harp sweep lead into bar 29.
Bars 29-36  The fullest part: the walking tune on first and second violins in
            unison and the violas an octave below, a cello counter-line over
            the rolling cellos, horns, and woodwinds doubling the strings.
Bars 37-44  The answer phrase on the first violins, with the second violins
            in unison for four bars, over the viola counter-line. The strings
            fade, and the final C chord holds over into the rolling cellos of
            bar 1.
"""

from engine import Piece
from notation import Chord, Note, bass_pitch, pitch
from pieces.common import *

B = 3  # quarter-note beats per 6/8 bar

WALK_A = ("G4:1.5 C5:1.5 | G5:1.5 A5:1.5 | G5:.5 F#5:.5 G5:.5 E5:1.5 | D5:1.5 G4:1.5 | "
          "A4:1.5 E5:1.5 | F5:1.5 E5:1 C5:.5 | D5:1.5 A5:1 F5:.5 | D5:3")
WALK_A_CHORDS = ("C:3 | C:1.5 F/C:1.5 | D/C:1.5 C:1.5 | G:3 | Am:3 | F:1.5 C/E:1.5 | Dm7:3 | "
                 "Gsus4:1.5 G:1.5")
WALK_B = ("C5:1.5 F5:1.5 | E5:1.5 D5:1 C5:.5 | Bb4:1.5 D5:1.5 | C5:3 | "
          "A4:1.5 C5:1.5 | G5:1.5 E5:1.5 | F5:1 E5:.5 D5:1 B4:.5 | C5:3")
WALK_B_CHORDS = "C:1.5 F:1.5 | C/E:1.5 Dm7:1.5 | Bb:3 | F:3 | Am:3 | C/G:3 | F:1.5 G7:1.5 | C:3"
MARSH = ("A3:1.5 E4:1.5 | F4:3 | E4:.5 D#4:.5 E4:.5 C4:1.5 | B3:3 | "
         "C4:1.5 A4:1.5 | G4:1 F4:.5 E4:1.5 | E4:1 D4:.5 C4:1 A3:.5 | B3:1.5 D4:1.5")
MARSH_CHORDS = ("Am:3 | F:3 | B7/A:1.5 Am:1.5 | E7sus4:1.5 E7:1.5 | Am/C:1.5 F:1.5 | C:1.5 Am:1.5 | "
                "Am7:1.5 F:1.5 | G:1.5 G7:1.5")

# An alto counter-line under the answer phrase, for the violas.
VIOLA_B = ("G3:1.5 A3:1.5 | C4:1.5 A3:1.5 | D4:1.5 F4:1.5 | F4:1.5 E4:.5 D4:.5 C4:.5 | "
           "C4:1.5 E4:1.5 | E4:1.5 C4:1.5 | C4:1.5 B3:1.5 | E4:3")
# A tenor counter-line under the walking tune, for the cellos in bars 29-36.
CELLO_A = ("E3:1.5 G3:1.5 | C4:1.5 A3:1.5 | F#3:1.5 G3:1.5 | B3:1.5 D4:1.5 | C4:1.5 A3:1.5 | "
           "A3:1.5 G3:1.5 | F3:1.5 A3:1.5 | C4:1.5 B3:1.5")

# The mill-wheel figure: bass, fifth, octave, fifth, third, fifth in each bar.
ROLL = [0, 2, 3, 2, 1, 2]


def rolling(chords: list[Chord], low: int, high: int, accent: int = 6) -> list[Note]:
    """Eighth notes that roll up and back through each chord, from its bass note.

    The figure follows the position in the bar, so a chord that changes on
    the second pulse continues the roll and does not restart it. The bass of
    a slash chord such as D/C is the first tone even when it is not a chord
    tone. ``low`` and ``high`` bound the bass note and the top of the figure.
    """
    out = []
    for c in chords:
        base = bass_pitch(c, low, low + 11)
        tones = [base] + [p for p in range(base + 1, high + 1) if p % 12 in c.pcs]
        t = c.t
        while t < c.t + c.d - 1e-6:
            k = int(round((t % B) / 0.5)) % 6
            v = 80 + (accent if k in (0, 3) else 0)
            out.append(Note(t, 0.5, tones[min(ROLL[k], len(tones) - 1)], v=v))
            t += 0.5
    return out


def rocking(chords: list[Chord], low: int, high: int) -> list[Note]:
    """A slow rock for the marsh: the bass on each pulse, then the fifth or the next chord tone."""
    out = []
    for c in chords:
        base = bass_pitch(c, low, low + 11)
        out.append(Note(c.t, min(1.5, c.d), base))
        if c.d >= 3:
            upper = next(base + k for k in (7, 8, 5, 4, 3, 9, 10) if (base + k) % 12 in c.pcs)
            out.append(Note(c.t + 1.5, 1.5, upper if upper <= high else upper - 12, v=70))
    return out


def build() -> Piece:
    intro = chords_at("C:3 | F/C:3 | C:3 | Gsus4:1.5 G:1.5", 1, B)
    a1 = chords_at(WALK_A_CHORDS, 5, B)
    b1 = chords_at(WALK_B_CHORDS, 13, B)
    marsh = chords_at(MARSH_CHORDS, 21, B)
    a2 = chords_at(WALK_A_CHORDS, 29, B)
    b2 = chords_at(WALK_B_CHORDS, 37, B)
    allc = intro + a1 + b1 + marsh + a2 + b2

    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Strings -----------------------------------------------------------
    # The top of the strings is filtered, for a phone speaker and to
    # leave room for the interface sounds. The solo violin layer under the
    # first violins sits 3 dB lower than in the other tracks, for less edge.
    vln = violins(lp=5500, layers=[(40, -12.0, 0.0)],
                  dyn=[(0, .4), (beat(5), .42), (beat(9), .48), (beat(12), .44), (beat(13), .46),
                       (beat(17), .5), (beat(20), .44), (beat(29), .54), (beat(33), .6), (beat(36), .56),
                       (beat(37), .54), (beat(41), .46), (beat(44), .36), (beat(45), .34)])
    vln.add(at(WALK_A, 5, B)).add(at(WALK_B, 13, B))
    vln.add(at(WALK_A, 29, B)).add(at(WALK_B, 37, B))

    vln2 = violins2(lp=5500, dyn=[(0, .24), (beat(5), .26), (beat(12), .28), (beat(13), .44),
                                  (beat(17), .48), (beat(20), .4), (beat(21), .24), (beat(29), .5),
                                  (beat(33), .56), (beat(36), .5), (beat(37), .48), (beat(40), .4),
                                  (beat(41), .28), (beat(44), .22)])
    vln2.add(pad(intro + a1, pitch("E4"), pitch("C5"), 2))
    # Bars 13-20: the second violins join the first in unison, for a fuller section.
    vln2.add(at(WALK_B, 13, B))
    vln2.add(pad(marsh, pitch("E4"), pitch("C5"), 2))
    # Bars 29-36: the second violins join the first in unison again.
    vln2.add(at(WALK_A, 29, B))
    # Bars 37-40 in unison with the first violins, then chords that stop
    # before the last bar, so bar 44 is as thin as bar 1.
    vln2.add(at(bars(WALK_B, 1, 4), 37, B))
    vln2.add(pad(within(b2, 41, 43, B), pitch("E4"), pitch("C5"), 2))

    vla = violas(lp=5500, dyn=[(0, .36), (beat(3), .32), (beat(5), .4), (beat(9), .44), (beat(12), .4),
                               (beat(13), .34), (beat(20), .32), (beat(21), .44), (beat(25), .5),
                               (beat(28), .46), (beat(29), .44), (beat(33), .48), (beat(37), .4),
                               (beat(41), .3), (beat(44), .26)])
    vla.add(at("C4:1.5 G4:1.5 | A4:3 | E4:3 | D4:3", 1, B))
    vla.add(at(WALK_A, 5, B, transpose=-12))
    vla.add(at(VIOLA_B, 13, B))
    # The marsh tune an octave above the cellos.
    vla.add(at(MARSH, 21, B, transpose=12))
    # Bars 29-36: the tune an octave below the violins.
    vla.add(at(WALK_A, 29, B, transpose=-12))
    vla.add(at(VIOLA_B, 37, B))

    vc = cellos(lp=5000, dyn=[(beat(21), .42), (beat(25), .48), (beat(28), .44), (beat(29), .4),
                              (beat(33), .44), (beat(36), .38)])
    vc.add(at(MARSH, 21, B))
    vc.add(at(CELLO_A, 29, B))

    # The rolling cellos: a solo cello preset with the "fast strings" ensemble
    # under it, so the eighth notes speak clearly and still sound like a
    # section. The ensemble layer sits 15 cents below, away from the 5-cent
    # detune of the other string sections.
    wheel = Part("low_strings", 42, expressive=True, pan=0.3, reverb=0.3, legato=0.06, hp=55,
                layers=[(48, -3.0, -15.0)],
                dyn=[(0, .38), (beat(3), .4), (beat(5), .4), (beat(13), .4), (beat(20), .38),
                     (beat(21), .32), (beat(28), .36), (beat(29), .46), (beat(36), .44),
                     (beat(37), .44), (beat(41), .38), (beat(44), .32)])
    wheel.add(rolling(intro + a1 + b1, pitch("F2"), pitch("C4")))
    wheel.add(rocking(marsh, pitch("F2"), pitch("C4")))
    wheel.add(rolling(a2 + b2, pitch("F2"), pitch("C4")))

    cb = basses(dyn=[(0, .34), (beat(5), .32), (beat(13), .34), (beat(21), .34), (beat(29), .4),
                     (beat(37), .36), (beat(41), .32), (beat(44), .28)])
    cb.add(at("C3:3 | C3:3 | C3:3 | G2:3", 1, B))
    cb.add(roots(a1 + b1, pitch("E2"), pitch("D#3")))
    # The marsh holds a low A under its first four bars, like still water.
    cb.add(at("A2:3 | A2:3 | A2:3 | E2:3", 21, B))
    cb.add(roots(within(marsh, 25, 28, B), pitch("E2"), pitch("D#3")))
    cb.add(roots(a2 + b2, pitch("E2"), pitch("D#3")))

    trem = tremolo(lp=6000, dyn=[(beat(21), .16), (beat(24), .24), (beat(27), .22), (beat(29), .12)])
    trem.add(pad(marsh, pitch("G4"), pitch("E5"), 2))

    # --- Woodwinds ---------------------------------------------------------
    clar = clarinet(dyn=[(beat(5), .3), (beat(12), .3), (beat(29), .34), (beat(36), .3)])
    # The clarinet warms the violas' octave of the tune.
    clar.add(at(WALK_A, 5, B, transpose=-12, vel=60))
    clar.add(at(WALK_A, 29, B, transpose=-12, vel=60))

    flt = flute(lp=7000, dyn=[(beat(16), .32), (beat(29), .28), (beat(36), .26), (beat(40), .3)])
    # A one-bar echo of the flutter after each answer phrase starts to close.
    flt.add(at("r:1.5 G5:.25 F#5:.25 G5:.25 E5:.75", 16, B, vel=65))
    # Bars 29-36: the flute doubles the first violins quietly, as colour.
    flt.add(at(WALK_A, 29, B, vel=50))
    flt.add(at("r:1.5 G5:.25 F#5:.25 G5:.25 E5:.75", 40, B, vel=60))

    ob = oboe(dyn=[(beat(26), .34)])
    # The marsh flutter, once, between the cellos' phrases.
    ob.add(at("r:1.5 E5:.25 D#5:.25 E5:.25 C5:.75", 26, B, vel=60))

    bsn = bassoon(dyn=[(beat(21), .3), (beat(29), .34), (beat(36), .3)])
    bsn.add(at(MARSH, 21, B, vel=55))
    bsn.add(at(CELLO_A, 29, B, vel=55))

    # --- Horns -------------------------------------------------------------
    hn = horns(dyn=[(beat(3), .3), (beat(5), .2), (beat(13), .22), (beat(21), .3), (beat(25), .32),
                    (beat(29), .32), (beat(33), .36), (beat(37), .32), (beat(41), .26), (beat(44), .2)])
    hn.add(at("G4:.5 F#4:.5 G4:.5 E4:1.5 | D4:3", 3, B))
    hn.add(pad(b1, pitch("F3"), pitch("D4"), 2))
    hn.add(pad(marsh, pitch("E3"), pitch("C4"), 2))
    hn.add(pad(a2, pitch("G3"), pitch("E4"), 2))
    hn.add(pad(within(b2, 37, 42, B), pitch("F3"), pitch("D4"), 2))

    # --- Harp and percussion -----------------------------------------------
    hp = harp(dyn=[(0, .4)])
    # G B D F: the G7 under the sweep into bar 29.
    hp.add(gliss(beat(28) + 1.5, 1.5, pitch("G3"), pitch("G6"), {7, 11, 2, 5}))

    tp = timpani(dyn=[(0, .35)])
    tp.add(roll(beat(28) + 1.5, 1.5, pitch("G2"), v0=30, v1=72))
    tp.add(at("C3:1 r:2", 29, B, vel=72))

    kt = kit(dyn=[(0, .35)])
    kt.add(swell(beat(28) + 1, 2, v0=15, v1=52))

    # The C major chord of bar 44 holds one beat past the loop end. The
    # renderer folds that beat onto bar 1, so the chord carries across the
    # loop point while the bar 1 notes start, and the level does not dip.
    for part in (vln, vla, cb):
        for n in part.notes:
            if abs(n.t + n.d - 44 * B) < 1e-6:
                n.d += 1.0

    parts = [vln, vln2, vla, vc, wheel, cb, trem, clar, flt, ob, bsn, hn, hp, tp, kt]
    return Piece("map_2", bpm=84, beats=44 * B, parts=orchestra(parts), rt60=2.4, wet=0.32, lufs=-18.5,
                 chords=allc, tempo=breathe(84, B, [4, 12, 20, 28, 36, 44], 0.05, span=1.5))
