"""Title: "Lanterns over Saltmere". D major, 4/4, 72 beats a minute, 32 bars.

Full orchestra: flute, oboe, clarinet, bassoon; horns, trumpets, trombones,
tuba; timpani, suspended cymbal, harp, celesta, choir; first and second
violins, violas, cellos and basses.

Bars 1-4    Mist. High violins, a low string pedal, harp ripples and the moth
            flutter on celesta.
Bars 5-8    Quiet statement: the lantern theme on flute over the string
            section, with a clarinet inner line.
Bars 9-12   Build: the theme passes to cellos and horns, the flute sings a
            descant above, bowed tremolo and a timpani roll and cymbal swell
            grow into bar 13.
Bars 13-20  Tutti: violins, flute and oboe play the theme in octaves with the
            second violins and clarinet. Horns and trumpets ring the motif,
            then the horns turn to a counter-line. Trombones, tuba and timpani
            hold the bass.
Bars 21-24  Release into fog. A B minor melody for cellos and bassoon, horn
            in thirds, choir.
Bars 25-28  A smaller swell: the violins answer, doubled by the flute.
Bars 29-32  The motif fades on clarinet over a D pedal and leads back to bar 1.
"""

from engine import Note, Piece
from notation import pitch
from pieces.common import *

B = 4  # beats per bar

# The theme as the tutti plays it: the last bar turns to F sharp for B minor.
THEME_TURN = LANTERN_THEME.replace("D4:4", "D4:2 C#4:1 A#3:1")
FOG_ANSWER = ("B4:1.5 C#5:.5 D5:1 F#5:1 | G5:3 F#5:.5 E5:.5 | E5:1.5 D5:.5 C#5:1 A4:1 | "
              "B4:1 C#5:1 D5:1 E5:1")


def build() -> Piece:
    intro = chords_at("D:4 | E/D:4 | D:4 | E/D:4", 1, B)
    a1 = chords_at(LANTERN_CHORDS, 5, B)
    # The last bar turns to F sharp major so the theme leads into B minor.
    a2 = chords_at(LANTERN_CHORDS.removesuffix("D:4") + "D:2 F#7:2", 13, B)
    fog = chords_at("Bm:4 | G:4 | D/F#:4 | Em7:2 F#7:2 | Bm:4 | Gmaj7:4 | Em7:2 A:2 | Gmaj7:2 Asus4:2", 21, B)
    coda = chords_at("D:2 G/D:2 | E/D:4 | Gmaj7/D:4 | Asus4/D:2 D:2", 29, B)
    allc = intro + a1 + a2 + fog + coda
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Woodwinds ---------------------------------------------------------
    flt = flute(dyn=[(0, .38), (beat(9), .42), (beat(12), .5), (beat(13), .62), (beat(17), .68),
                     (beat(20), .6), (beat(25), .45), (beat(27), .5), (beat(29), .35)])
    flt.add(at(bars(LANTERN_THEME, 1, 4), 5, B, transpose=12))
    # Bars 9-12: a descant over the cellos and horns.
    flt.add(at("B5:2 G5:2 | F#5:2 A5:2 | B5:1.5 A5:.5 G5:1 E5:1 | F#5:2 r:2", 9, B, vel=70))
    flt.add(at(THEME_TURN, 13, B, transpose=12))
    flt.add(at(FOG_ANSWER, 25, B, transpose=12, vel=55))

    ob = oboe(dyn=[(beat(17), .5), (beat(20), .45), (beat(27), .42)])
    ob.add(at(bars(THEME_TURN, 5, 8), 17, B, transpose=12, vel=62))
    ob.add(at("r:2 E5:1 C#5:1 | D5:4", 27, B, vel=70))

    clar = clarinet(dyn=[(0, .3), (beat(5), .3), (beat(13), .5), (beat(20), .45),
                         (beat(29), .38), (beat(32), .22)])
    # Bars 5-8: a quiet inner line under the flute.
    clar.add(at("F#4:2 G4:2 | G#4:4 | F#4:2 F#4:2 | E4:2 E4:1 C#4:1", 5, B, vel=60))
    clar.add(at(THEME_TURN, 13, B, vel=65))
    # Bars 29-31: the motif, slower and lower, as the fog returns.
    clar.add(at("D4:1.5 A4:.5 B4:2 | A4:.5 G#4:.5 A4:.5 F#4:.5 E4:2 | D4:4 | r:4", 29, B))

    bsn = bassoon(dyn=[(beat(9), .4), (beat(13), .5), (beat(21), .45), (beat(25), .35)])
    # Bars 9-12: the bass line an octave up, while the cellos sing.
    bsn.add(roots(within(a1, 9, 12, B), pitch("G2"), pitch("F#3")))
    bsn.add(at("D3:2 G3:1 B3:1 | D3:2 E3:2 | B2:2 G2:2 | F#2:2 A2:2 | G2:2 E2:2 | B2:2 A2:2 | "
               "E2:2 A2:2 | D3:2 F#2:2", 13, B, vel=70))
    bsn.add(at("F#3:2 B3:1 C#4:1 | D4:3 C#4:.5 B3:.5 | A3:1.5 F#3:.5 A3:1 D4:1 | G3:1 B3:1 A#3:2",
               21, B, vel=70))

    # --- Brass -------------------------------------------------------------
    hn = horns(dyn=[(0, .3), (beat(9), .42), (beat(12), .55), (beat(13), .66), (beat(17), .6),
                    (beat(20), .55), (beat(21), .48), (beat(25), .4), (beat(29), .3)])
    hn.add(at(bars(LANTERN_THEME, 5, 8), 9, B))
    hn.add(at(bars(THEME_TURN, 1, 4), 13, B))
    # Bars 17-20: a counter-line against the second half of the theme.
    hn.add(at("D4:2 E4:2 | F#4:2 F#4:1 E4:1 | D4:1 B3:1 C#4:1 E4:1 | F#4:2 E4:1 C#4:1", 17, B))
    # Bars 21-24: horn sings above the cellos, in thirds and sixths.
    hn.add(at("D4:2 F#4:1 E4:1 | B3:3 E4:.5 D4:.5 | D4:4 | B3:2 C#4:2", 21, B, vel=70))
    hn.add(pad(within(fog, 25, 28, B), pitch("D4"), pitch("A4"), 2))
    hn.add(at("A3+D4:4 | B3+E4:4", 29, B, vel=55))

    tpt = trumpets(dyn=[(beat(13), .5), (beat(19), .52), (beat(20), .4)])
    tpt.add(at("D4:1.5 A4:.5 B4:2 | r:4 | D4:1.5 A4:.5 B4:1 D5:1 | r:4 | r:4 | r:4 | "
               "G4:1.5 F#4:.5 E4:1 C#4:.5 E4:.5 | D4:2 r:2", 13, B, vel=70))

    tbn = trombones(gain_db=-6, dyn=[(beat(13), .42), (beat(17), .48), (beat(20), .4)])
    tbn.add(pad(a2, pitch("F3"), pitch("D4"), 2))

    tb = tuba(dyn=[(beat(13), .42), (beat(17), .48), (beat(20), .4)])
    tb.add(roots(a2, pitch("D2"), pitch("C#3")))

    # --- Strings -----------------------------------------------------------
    vln = violins(dyn=[(0, .25), (beat(4), .3), (beat(13), .68), (beat(17), .74), (beat(20), .66),
                       (beat(21), .45), (beat(25), .5), (beat(26), .58), (beat(28), .48),
                       (beat(29), .38), (beat(32), .24)])
    # Mist: a soft high fifth that brightens with the lydian chord.
    vln.add(at("A5+D6:4 | B5+E6:4 | A5+D6:4 | B5+E6:2 G#5+E6:2", 1, B, vel=60))
    vln.add(at(THEME_TURN, 13, B, transpose=12))
    # Bars 25-28: the violins answer the cellos' fog melody.
    vln.add(at(FOG_ANSWER, 25, B))
    vln.add(at("F#5+A5:4 | G#5+B5:4 | F#5+B5:4 | E5+A5:2 F#5+A5:2", 29, B, vel=55))

    vln2 = violins2(dyn=[(0, .25), (beat(5), .3), (beat(9), .34), (beat(12), .48), (beat(13), .62),
                         (beat(20), .55), (beat(21), .4), (beat(26), .45), (beat(29), .3)])
    vln2.add(pad(a1, pitch("F#4"), pitch("D5"), 2))
    vln2.add(at(THEME_TURN, 13, B))
    vln2.add(pad(fog, pitch("F#4"), pitch("D5"), 2))

    vla = violas(dyn=[(0, .25), (beat(5), .3), (beat(9), .34), (beat(12), .46), (beat(13), .55),
                      (beat(20), .5), (beat(21), .4), (beat(26), .44), (beat(29), .3), (beat(32), .24)])
    vla.add(pad(intro, pitch("D4"), pitch("A4"), 2))
    # Bars 9-12: the violas rest, to leave the tenor register to the melody.
    vla.add(pad(within(a1, 5, 8, B) + a2 + fog, pitch("A3"), pitch("F#4"), 2))
    vla.add(pad(coda, pitch("D4"), pitch("A4"), 2))

    vc = cellos(dyn=[(0, .26), (beat(5), .3), (beat(8) + 3, .32), (beat(9), .45), (beat(12), .55),
                     (beat(13), .6), (beat(20), .55), (beat(21), .5), (beat(25), .45), (beat(29), .32), (beat(32), .26)])
    # Mist: an open fifth an octave above the basses, so a phone speaker keeps the pedal.
    vc.add(at("D3+A3:4 | D3+B3:4 | D3+A3:4 | D3+B3:4", 1, B, vel=60))
    vc.add(roots(within(a1, 5, 8, B), pitch("D3"), pitch("C#4")))
    vc.add(at(bars(LANTERN_THEME, 5, 8), 9, B))
    # Bars 13-20: a moving counter-line under the violins.
    vc.add(at("D3:2 G3:1 B3:1 | D3:2 E3:2 | B2:2 G2:2 | F#2:2 A2:2 | G2:2 E2:2 | B2:2 A2:2 | "
              "E2:2 A2:2 | D3:2 F#2:2", 13, B))
    # Bars 21-24: the fog melody.
    vc.add(at("F#3:2 B3:1 C#4:1 | D4:3 C#4:.5 B3:.5 | A3:1.5 F#3:.5 A3:1 D4:1 | G3:1 B3:1 A#3:2", 21, B))
    vc.add(roots(within(fog, 25, 28, B), pitch("B1") + 12, pitch("A#2") + 12))
    vc.add(roots(coda, pitch("D2") + 12, pitch("D3")))

    cb = basses(dyn=[(0, .28), (beat(9), .36), (beat(13), .55), (beat(20), .5), (beat(21), .42),
                     (beat(29), .3), (beat(32), .24)])
    cb.add(roots(allc, pitch("C#2"), pitch("C3")))

    trem = tremolo(dyn=[(beat(11), .15), (beat(12) + 3, .45), (beat(13), .2)])
    trem.add(pad(within(a1, 11, 12, B), pitch("G4"), pitch("E5"), 3))

    # --- Harp, keyboards and voices ---------------------------------------
    hp = harp(dyn=[(0, .4), (beat(13), .5), (beat(21), .45), (beat(29), .38)])
    hp.add(arpeggio(intro, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, pitch("D3"), pitch("A5")))
    hp.add(arpeggio(a1, [0, 2, 3, 4, 5, 4, 3, 2], 0.5, pitch("D3"), pitch("E5")))
    hp.add(gliss(beat(12) + 3, 1.0, pitch("D3"), pitch("D6"), {2, 4, 6, 7, 9, 11, 1}))
    hp.add(arpeggio(a2, [0, 2, 4, None, 3, 5, None, 4], 0.5, pitch("D3"), pitch("A5")))
    hp.add(arpeggio(fog, [0, 1, 2, 3, 4, 3, 2, 1], 0.5, pitch("B2"), pitch("D5")))
    # D E A sit in the Asus4 under the sweep and in the D chord of the coda.
    hp.add(gliss(beat(28) + 3, 1.0, pitch("D3"), pitch("D6"), {2, 4, 9}))
    hp.add(arpeggio(coda, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, pitch("D3"), pitch("A5")))

    cel = celesta(dyn=[(0, .45), (beat(21), .4)])
    for bar in (2, 4, 30, 32):
        cel.add(at("r:2 " + FLUTTER + " E5:1", bar, B))
    cel.add(at("r:3 " + FLUTTER, 8, B))
    for bar in (22, 26):
        cel.add(at("r:2 D6:.5 C#6:.5 B5:1", bar, B, vel=60))

    ch = choir(dyn=[(beat(17), .25), (beat(19), .35), (beat(21), .3), (beat(23), .4), (beat(27), .45),
                    (beat(29), .2)])
    ch.add(pad(within(a2, 17, 20, B), pitch("F#4"), pitch("D5"), 3))
    ch.add(pad(fog, pitch("F#4"), pitch("D5"), 3))

    # --- Percussion --------------------------------------------------------
    tp = timpani(dyn=[(0, .42)])
    tp.add(roll(beat(12) + 2, 2, pitch("A2"), v0=30, v1=85))
    tp.add(at("D2:1 r:3", 13, B, vel=90))
    tp.add(roll(beat(16), 2, pitch("A2"), v0=40, v1=80))
    tp.add(at("G2:1 r:3", 17, B, vel=75))
    tp.add(at("r:2 F#2:1 F#2:1 | B2:1 r:3", 20, B, vel=70))

    kt = kit(dyn=[(0, .42)])
    kt.add(swell(beat(12) + 2, 2, v0=15, v1=72))
    kt.add([Note(beat(13), 3.0, 57, v=58)])  # the swell lands softly on bar 13

    parts = [flt, ob, clar, bsn, hn, tpt, tbn, tb, vln, vln2, vla, vc, cb, trem, hp, cel, ch, tp, kt]
    return Piece("title", bpm=72, beats=32 * B, parts=orchestra(parts), rt60=2.6, wet=0.34,
                 lufs=-18.0, chords=allc, tempo=breathe(72, B, [4, 12, 20, 28, 32], 0.08, span=1.5))
