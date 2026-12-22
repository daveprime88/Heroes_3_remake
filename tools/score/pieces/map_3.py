"""Adventure map, third area: "The Tide Road Home". D major, 6/8, 48 bars.

This track plays on the tide road and in the harbour, when the last lantern
is near. It belongs to the family of "Roads in the Starry Fog" (map.py): the
same 6/8 metre and the same lantern motif. It is in D major, the key of the
title and the endings, so the music arrives home as the hero does. The tide
theme states the motif in long notes, D A B, then the flutter A G# A F#
through the raised fourth.

A 6/8 bar is three quarter-note beats, so an eighth note is 0.5 and the two
main pulses fall on beats 0 and 1.5. The tempo is 60 dotted quarters a
minute (90 quarter notes).

The sea is in the accompaniment. One string section at a time plays the
waves: eighth notes that climb through the chord for one bar and fall back
for the next, with a swell in loudness that crests on the second bar. The
strings carry every tune. Woodwinds and horns only double the strings or
answer for a bar or two. There is no celesta, glockenspiel or pizzicato, and
the harp plays only the sweep into bar 29. Orchestra: flute, oboe, clarinet,
bassoon; horns; timpani, suspended cymbal, harp; first and second violins,
violas, cellos and basses.

Bars 1-4    The cellos' waves over a held bass D and soft second violins.
            The horns call the rise (D A B) from far off.
Bars 5-12   The tide theme on second violins and violas in unison, over the
            cellos' waves.
Bars 13-20  The theme's second half on the first violins, with a cello
            counter-line. The violas take the waves.
Bars 21-28  Open water: B minor. The cellos and violas sing a broad tune in
            unison, and the second violins take the waves above. The first
            violins hold a soft line from bar 25. A timpani roll, a cymbal
            swell and a harp sweep lead into bar 29.
Bars 29-36  The fullest part: the theme on first and second violins an
            octave apart, the violas' waves, the cello counter-line, horns, and
            woodwinds doubling the strings.
Bars 37-44  The second half on first and second violins in unison. The
            strings fade towards the cadence in bar 44.
Bars 45-48  The cellos' waves again, the horns' call, and an A7 that leads
            back to bar 1.
"""

from engine import Piece
from notation import Chord, Note, bass_pitch, pitch
from pieces.common import *

B = 3  # quarter-note beats per 6/8 bar

TIDE_1 = ("D5:2 A5:1 | B5:3 | A5:.5 G#5:.5 A5:.5 F#5:1.5 | E5:3 | "
          "F#5:2 E5:1 | D5:1.5 B4:1.5 | C#5:1 D5:.5 E5:1 A5:.5 | F#5:1.5 E5:1.5")
TIDE_1_CHORDS = ("D:3 | G/D:3 | E/D:1.5 D:1.5 | A:3 | Bm:3 | Gmaj7:3 | A/C#:1.5 A7:1.5 | "
                 "D/F#:1.5 Asus4:1.5")
TIDE_2 = ("D5:2 A5:1 | B5:2 D6:1 | C#6:1 B5:.5 A5:1 F#5:.5 | B5:3 | "
          "A5:1.5 F#5:1.5 | G5:1 F#5:.5 E5:1.5 | E5:1 F#5:.5 G5:1 C#5:.5 | D5:3")
TIDE_2_CHORDS = "D:3 | G:3 | F#m7:3 | Gmaj7:3 | D/A:1.5 Bm7:1.5 | Em7:3 | A7sus4:1.5 A7:1.5 | D:3"
OPEN = ("F#4:2 B4:1 | A4:1.5 F#4:1.5 | G4:2 D4:1 | E4:3 | "
        "F#4:2 A4:1 | D5:1.5 C#5:1.5 | B4:1 C#5:.5 D5:1 B4:.5 | D5:1.5 C#5:1.5")
OPEN_CHORDS = ("Bm:3 | Bm7/A:3 | Gmaj7:3 | Em7:1.5 A:1.5 | D/F#:3 | G:1.5 A/G:1.5 | Em7:1.5 E7:1.5 | "
               "Asus4:1.5 A7:1.5")

# Tenor counter-lines for the cellos, under each half of the theme.
CELLO_1 = ("F#3:1.5 A3:1.5 | B3:1.5 G3:1.5 | G#3:1.5 F#3:1.5 | E3:1.5 C#4:1.5 | D4:1.5 B3:1.5 | "
           "B3:1.5 F#3:1.5 | E3:1.5 G3:1.5 | A3:1.5 D4:1.5")
CELLO_2 = ("F#3:1.5 A3:1.5 | B3:1.5 D4:1.5 | C#4:1.5 A3:1.5 | B3:1.5 F#3:1.5 | A3:1.5 B3:1.5 | "
           "G3:1.5 B3:1.5 | D4:1.5 C#4:1.5 | D4:1.5 A3:1.5")

# The rise of the motif, as a distant call on the horns.
CALL = "D4:2 A4:1 | B4:3"

UP = [0, 1, 2, 3, 4, 5]
DOWN = [6, 5, 4, 3, 2, 1]


def waves(chords: list[Chord], low: int, high: int, ring: float = 0.75) -> list[Note]:
    """Eighth notes that climb through the chord in odd bars and fall in even bars.

    Each note rings a little into the next, so the figure sounds like one
    rising and falling swell. The figure follows the position in the bar, so
    a chord that changes on the second pulse continues the wave. ``low`` and
    ``high`` bound the bass note and the top of the wave.
    """
    out = []
    for c in chords:
        base = bass_pitch(c, low, low + 11)
        tones = [base] + [p for p in range(base + 1, high + 1) if p % 12 in c.pcs]
        rising = int(c.t // B + 1e-9) % 2 == 0
        t = c.t
        while t < c.t + c.d - 1e-6:
            k = int(round((t % B) / 0.5)) % 6
            idx = (UP if rising else DOWN)[k]
            out.append(Note(t, ring, tones[min(idx, len(tones) - 1)], v=84 if k == 0 else 76))
            t += 0.5
    return out


def tide(first: int, last: int, low: float, crest: float) -> list[tuple[float, float]]:
    """A dynamic curve that swells for each two bars from ``first`` to ``last``.

    The level rises from ``low`` to ``crest`` over the first bar of each pair
    and falls back over the second, like a slow sea swell.
    """
    pts = []
    for bar in range(first, last + 1, 2):
        pts += [((bar - 1) * B, low), ((bar - 1) * B + 3.75, crest)]
    pts.append((last * B, low))
    return pts


def build() -> Piece:
    intro = chords_at("D:3 | G/D:3 | D:3 | G/D:3", 1, B)
    t1 = chords_at(TIDE_1_CHORDS, 5, B)
    t2 = chords_at(TIDE_2_CHORDS, 13, B)
    open_ = chords_at(OPEN_CHORDS, 21, B)
    s1 = chords_at(TIDE_1_CHORDS, 29, B)
    s2 = chords_at(TIDE_2_CHORDS, 37, B)
    outro = chords_at("D:3 | G/D:3 | Em7:3 | Asus4:1.5 A7:1.5", 45, B)
    allc = intro + t1 + t2 + open_ + s1 + s2 + outro

    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Strings -----------------------------------------------------------
    # The top of the strings is filtered, for a phone speaker and to
    # leave room for the interface sounds. The solo violin layer under the
    # first violins sits 3 dB lower than in the other tracks, for less edge.
    vln = violins(lp=5500, layers=[(40, -12.0, 0.0)],
                  dyn=[(beat(13), .44), (beat(17), .52), (beat(20), .48), (beat(25), .3), (beat(28), .4),
                       (beat(29), .54), (beat(33), .62), (beat(36), .58), (beat(37), .56), (beat(41), .5),
                       (beat(44), .4)])
    vln.add(at(TIDE_2, 13, B))
    # Bars 25-28: a soft held line over the open-water tune, rising into bar 29.
    vln.add(at("A5:3 | B5:1.5 A5:1.5 | G5:1.5 B5:1.5 | A5:1.5 G5:1.5", 25, B, vel=60))
    vln.add(at(TIDE_1, 29, B)).add(at(TIDE_2, 37, B))

    vln2 = violins2(lp=5500, dyn=[(0, .24), (beat(5) - .25, .28), (beat(5), .42), (beat(9), .48),
                                  (beat(12), .42), (beat(13), .26), (beat(20), .26)] +
                    tide(21, 28, .26, .36) +
                    [(beat(29), .5), (beat(33), .56), (beat(36), .52), (beat(37), .5), (beat(41), .44),
                     (beat(44), .34)])
    vln2.add(at("A4:3 | B4:3 | A4:3 | B4:3", 1, B, vel=60))
    vln2.add(at(TIDE_1, 5, B, transpose=-12))
    vln2.add(pad(t2, pitch("D4"), pitch("B4"), 2))
    vln2.add(waves(open_, pitch("F#4"), pitch("B5")))
    # Bars 29-36: the theme an octave below the first violins. Bars 37-44: in unison.
    vln2.add(at(TIDE_1, 29, B, transpose=-12))
    vln2.add(at(TIDE_2, 37, B))

    # The violas use the "fast strings" preset, so the waves' eighth notes speak clearly.
    vla = violas(program=48, lp=5500,
                 dyn=[(beat(5), .42), (beat(9), .46), (beat(12), .42)] + tide(13, 20, .3, .4) +
                 [(beat(21), .46), (beat(25), .52), (beat(28), .5)] +
                 tide(29, 40, .36, .48) + tide(41, 44, .3, .38))
    vla.add(at(TIDE_1, 5, B, transpose=-12))
    vla.add(waves(t2, pitch("D3"), pitch("D5")))
    vla.add(at(OPEN, 21, B))
    vla.add(waves(s1 + s2, pitch("D3"), pitch("D5")))

    vc = cellos(lp=5000, dyn=tide(1, 4, .34, .46) + tide(5, 12, .26, .36) +
                [(beat(13), .3), (beat(17), .32), (beat(20), .3), (beat(21), .46), (beat(25), .52),
                 (beat(28), .5), (beat(29), .4), (beat(33), .44), (beat(37), .38), (beat(41), .26)] +
                tide(45, 48, .32, .44))
    vc.add(waves(intro + t1, pitch("D2"), pitch("D4")))
    vc.add(at(CELLO_2, 13, B))
    vc.add(at(OPEN, 21, B))
    vc.add(at(CELLO_1, 29, B)).add(at(CELLO_2, 37, B))
    vc.add(waves(outro, pitch("D2"), pitch("D4")))

    cb = basses(dyn=tide(1, 4, .32, .38) + tide(5, 20, .28, .34) +
                [(beat(21), .36), (beat(29), .42), (beat(37), .4), (beat(41), .34)] +
                tide(45, 48, .3, .36))
    cb.add(at("D3:3 | D3:3 | D3:3 | D3:3", 1, B))
    cb.add(roots(t1 + t2 + open_ + s1 + s2 + outro, pitch("E2"), pitch("D#3")))

    # --- Woodwinds ---------------------------------------------------------
    clar = clarinet(dyn=[(beat(5), .3), (beat(12), .3), (beat(29), .32), (beat(36), .3)])
    # The clarinet warms the theme in the middle octave, under the strings.
    clar.add(at(TIDE_1, 5, B, transpose=-12, vel=58))
    clar.add(at(TIDE_1, 29, B, transpose=-12, vel=58))

    flt = flute(lp=7000, dyn=[(beat(12), .3), (beat(29), .28), (beat(36), .26)])
    # A one-bar echo of the flutter as the first statement closes.
    flt.add(at("r:1.5 A5:.25 G#5:.25 A5:.25 F#5:.75", 12, B, vel=60))
    # Bars 29-36: the flute doubles the first violins quietly, as colour.
    flt.add(at(TIDE_1, 29, B, vel=48))

    ob = oboe(dyn=[(beat(24), .34)])
    # The flutter, once, in the open-water section.
    ob.add(at("r:1.5 E5:.25 D#5:.25 E5:.25 C#5:.75", 24, B, vel=58))

    bsn = bassoon(dyn=[(beat(29), .32), (beat(36), .3)])
    bsn.add(at(CELLO_1, 29, B, vel=55))

    # --- Horns -------------------------------------------------------------
    hn = horns(dyn=[(beat(3), .3), (beat(5), .22), (beat(13), .26), (beat(21), .3), (beat(25), .34),
                    (beat(29), .34), (beat(33), .38), (beat(37), .32), (beat(41), .28), (beat(45), .3),
                    (beat(48), .24)])
    hn.add(at(CALL, 3, B, vel=70))
    hn.add(pad(t1, pitch("F#3"), pitch("D4"), 2))
    hn.add(pad(open_, pitch("F#3"), pitch("D4"), 2))
    hn.add(pad(s1 + s2, pitch("A3"), pitch("F#4"), 2))
    hn.add(at(CALL, 45, B, vel=66))
    hn.add(at("G3+B3:3 | A3+E4:1.5 G3+C#4:1.5", 47, B, vel=55))

    # --- Harp and percussion -----------------------------------------------
    hp = harp(dyn=[(0, .4)])
    # A C# E G: the A7 under the sweep into bar 29.
    hp.add(gliss(beat(28) + 1.5, 1.5, pitch("A3"), pitch("A6"), {9, 1, 4, 7}))

    tp = timpani(dyn=[(0, .35)])
    tp.add(roll(beat(28) + 1.5, 1.5, pitch("A2"), v0=30, v1=72))
    tp.add(at("D3:1 r:2", 29, B, vel=72))
    tp.add(at("D3:1 r:2", 37, B, vel=60))

    kt = kit(dyn=[(0, .35)])
    kt.add(swell(beat(28) + 1, 2, v0=15, v1=52))

    parts = [vln, vln2, vla, vc, cb, clar, flt, ob, bsn, hn, hp, tp, kt]
    return Piece("map_3", bpm=90, beats=48 * B, parts=orchestra(parts), rt60=2.6, wet=0.34, lufs=-18.5,
                 chords=allc, tempo=breathe(90, B, [4, 12, 20, 28, 36, 44, 48], 0.05, span=1.5))
