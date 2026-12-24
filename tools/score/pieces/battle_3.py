"""Battle 3: "Lanterns in the Square". D minor, 4/4, 116 beats a minute, 44 bars.

The market fights happen at dusk, between the stalls. This track is tense
and close: slower than "Storm at the Breakwater", but busy with short bowed
sixteenths, and it lives in the low and middle strings until a firm string
tutti. The tune is the lantern motif in the minor, D A B flat, in a dotted
rhythm, with the moth flutter A G# A F E. Its answer climbs a fourth to
G D E flat. E flat over a D pedal, the flat second of the key, gives the
square its uneasy colour.

The strings lead from start to end. Woodwinds and horns double them under
the tune or hold chords. There is no harp, celesta, glockenspiel or flute.

Bars 1-4    A galloping figure in the cellos and basses on a D pedal, short
            bowed sixteenth pairs in the violas, a soft tremolo chord and
            soft horns.
Bars 5-12   The cellos play the dusk tune, with the bassoon under them.
Bars 13-20  The violas and second violins play the tune in octaves. The cellos
            hold a slow counter-line, and the first violins take over the
            sixteenth pairs above.
Bars 21-28  The build: the first violins climb in long notes while the
            violas and second violins snap the motif head in short bowed
            figures. The cellos play the motif head in long notes, tremolo
            strings and a timpani roll swell into bar 29.
Bars 29-36  Tutti: the tune on all the strings in three octaves, with horn
            chords, trumpet calls, trombones, tuba and snare.
Bars 37-40  The motif in long notes on all the strings, ending firmly on D.
Bars 41-44  The opening texture again, which leads back to bar 1.
"""

from engine import Part, Piece
from notation import Chord, Note, bass_pitch, chord_at, name, pitch
from pieces.common import *

B = 4

DUSK = ("D3:.75 A3:.25 Bb3:1.5 A3:.5 G#3:.5 A3:.5 | F3:.5 E3:.5 D3:1 r:1 E3:.5 F3:.5 | "
        "G3:.75 D4:.25 Eb4:1.5 D4:.5 C#4:.5 D4:.5 | Bb3:.5 A3:.5 G3:1 r:1 A3:.5 Bb3:.5 | "
        "A3:.5 Bb3:.5 C4:.5 D4:.5 Eb4:1 D4:1 | C#4:.5 D4:.5 E4:.5 F4:.5 G4:1 F4:.5 E4:.5 | "
        "F4:.5 E4:.5 D4:.5 C#4:.5 D4:.5 Bb3:.5 A3:.5 G#3:.5 | A3:2 r:2")
DUSK_CHORDS = ("Dm:1 Bb/D:2 A/C#:1 | Dm:4 | Gm:1 Eb/G:2 Gm:1 | Eb:2 Gm:2 | F/A:2 Cm:1 Bb:1 | "
               "A/C#:2 Gm/Bb:2 | Dm:2 Bb:1 E7:1 | A:4")
# The cellos' slow counter-line while the violas have the tune.
COUNTER = "D3:3 C#3:1 | D3:2 A2:2 | G2:3 Bb2:1 | Eb3:2 D3:2 | C3:3 D3:1 | E3:2 D3:2 | F3:2 D3:1 E3:1 | A2:4"

OUTER_CHORDS = "Dm:4 | Eb/D:4 | Dm:4 | A/C#:4"
BUILD_CHORDS = "Dm:4 | Eb/D:4 | Dm:4 | Eb/D:4 | Gm:4 | Eb:4 | E7:4 | A:4"
BUILD_LINE = "F4:4 | G4:4 | A4:4 | Bb4:4 | Bb4:2 D5:2 | Eb5:4 | D5:2 B4:2 | C#5:2 E5:2"
BUILD_CELLOS = "D3:2 A3:2 | Bb3:4 | D3:2 A3:2 | Bb3:4 | G2:2 D3:2 | Eb3:4 | E3:2 G#3:2 | A2:2 C#3:2"
CLIMAX = "D5:2 A5:2 | Bb5:3 A5:1 | G#5:1 A5:1 F5:1 E5:1 | D5:2 r:2"
CLIMAX_CHORDS = "Dm:4 | Bbmaj7:4 | E7/G#:1 A:1 Dm/F:1 A/E:1 | Dm:4"

# The motif head's sixth on each root, inside D minor with its flat second
# and leading note: the minor sixth where the key allows it.
KEY = {2, 4, 5, 7, 9, 10, 0, 1, 3}


def gallop(chords: list[Chord], low: int, high: int) -> list[Note]:
    """An eighth and two sixteenths on every beat, on the chord's bass note."""
    out = []
    for c in chords:
        p = bass_pitch(c, low, high)
        for i in range(int(c.d)):
            t = c.t + i
            first = 100 if t % 4 == 0 else 86
            out += [Note(t, 0.3, p, v=first), Note(t + 0.5, 0.17, p, v=68), Note(t + 0.75, 0.17, p, v=74)]
    return out


def pairs(chords: list[Chord], low: int) -> list[Note]:
    """Short bowed sixteenth pairs after each beat, on the fifth and then the third."""
    out = []
    for c in chords:
        root = next(p for p in range(low, low + 12) if p % 12 == c.root)
        tones = [p for p in range(root, root + 25) if p % 12 in c.pcs]
        for i in range(int(c.d)):
            t = c.t + i
            out += [Note(t + 0.5, 0.15, tones[2], v=86), Note(t + 0.75, 0.15, tones[1], v=70)]
    return out


def motif_figures(chords: list[Chord], low: int) -> list[Note]:
    """The motif head as a snapped figure on beats 1 and 3: root, fifth, sixth."""
    out = []
    for c in chords:
        root = next(p for p in range(low, low + 12) if p % 12 == c.root)
        six = 8 if (c.root + 8) % 12 in KEY else 9
        for t in (c.t, c.t + 2):
            if t < c.t + c.d:
                out += [Note(t, 0.2, root, v=90), Note(t + 0.25, 0.2, root + 7, v=78),
                        Note(t + 0.5, 0.4, root + six, v=84)]
    return out


def build() -> Piece:
    intro = chords_at(OUTER_CHORDS, 1, B)
    a1 = chords_at(DUSK_CHORDS, 5, B)
    a2 = chords_at(DUSK_CHORDS, 13, B)
    rise = chords_at(BUILD_CHORDS, 21, B)
    a3 = chords_at(DUSK_CHORDS, 29, B)
    peak = chords_at(CLIMAX_CHORDS, 37, B)
    outro = chords_at(OUTER_CHORDS, 41, B)
    allc = intro + a1 + a2 + rise + a3 + peak + outro
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Strings: the short bowed figures ----------------------------------
    # The short "fast strings" preset renders about 15 dB under the
    # sustained presets, as in the storm's ostinato.
    low = Part("low_strings", 48, pan=0.4, gain_db=15, reverb=0.22, vel=(45, 105), hp=40, humanize=0.004,
               dyn=[(0, .63), (beat(4) + 2, .63), (beat(5), .55), (beat(13), .6), (beat(21), .55), (beat(27), .72),
                    (beat(29), .78), (beat(36), .82), (beat(37), .7), (beat(40), .6), (beat(41), .55),
                    (beat(44), .55), (beat(45), .63)])
    low.add(gallop(intro + a1 + a2 + rise + a3, pitch("D2"), pitch("C#3")))
    # In the climax the gallop drops out and returns on the last chord.
    low.add([n for n in gallop(peak[-1:], pitch("D2"), pitch("C#3")) if n.t >= beat(40) + 2])
    low.add(gallop(outro, pitch("D2"), pitch("C#3")))

    # -15 cents keeps these 10 cents from the violins and 5 from the gallop.
    spic = Part("spiccato", 48, pan=0.1, gain_db=14, reverb=0.28, vel=(45, 100), hp=140, humanize=0.004,
                detune=-15.0,
                dyn=[(0, .59), (beat(4) + 2, .59), (beat(5), .5), (beat(13), .52), (beat(21), .6), (beat(27), .72),
                     (beat(29), .5), (beat(37), .5), (beat(41), .52), (beat(44), .52), (beat(45), .59)])
    spic.add(pairs(intro, pitch("D4")))
    spic.add(pairs(a1 + a2, pitch("A4")))
    spic.add(motif_figures(rise, pitch("A3")))
    spic.add(pairs(a3, pitch("A4")))
    spic.add(pairs(outro, pitch("D4")))

    # 3 dB under the default: the gallop already carries the bass, and a phone
    # speaker cannot play the low D pedal.
    cb = basses(gain_db=1, dyn=[(0, .42), (beat(5), .38), (beat(13), .42), (beat(21), .5), (beat(27), .65),
                     (beat(29), .72), (beat(37), .78), (beat(41), .42), (beat(45), .42)])
    cb.add(roots(allc, pitch("C#2"), pitch("C3")))

    # --- Strings: the tune and the lines ---------------------------------------
    vc = cellos(dyn=[(beat(5), .7), (beat(6), .615), (beat(9), .66), (beat(12) + 2, .55),
                     (beat(13), .36), (beat(20) + 3, .36), (beat(21), .5),
                     (beat(25), .6), (beat(28), .72), (beat(29), .74), (beat(33), .8), (beat(37), .86),
                     (beat(40) + 2, .5)])
    vc.add(at(DUSK, 5, B))
    vc.add(at(COUNTER, 13, B))
    vc.add(at(BUILD_CELLOS, 21, B))
    vc.add(at(DUSK, 29, B, transpose=-12))
    vc.add(at(CLIMAX, 37, B, transpose=-36))

    vla = violas(dyn=[(beat(13), .68), (beat(17), .72), (beat(20) + 2, .55), (beat(29), .7), (beat(33), .76),
                      (beat(37), .8), (beat(40) + 2, .5)])
    vla.add(at(DUSK, 13, B))
    vla.add(at(DUSK, 29, B))
    vla.add(at(CLIMAX, 37, B, transpose=-24))

    vln2 = violins2(dyn=[(beat(13), .62), (beat(17), .66), (beat(20) + 2, .5), (beat(29), .7), (beat(33), .76),
                         (beat(37), .8), (beat(40) + 2, .5)])
    vln2.add(at(DUSK, 13, B, transpose=12))
    vln2.add(at(DUSK, 29, B, transpose=12))
    vln2.add(at(CLIMAX, 37, B, transpose=-12))

    vln = violins(dyn=[(beat(21), .45), (beat(25), .58), (beat(28), .72), (beat(29), .74), (beat(33), .8),
                       (beat(37), .86), (beat(40) + 2, .5)])
    vln.add(at(BUILD_LINE, 21, B))
    vln.add(at(DUSK, 29, B, transpose=12))
    vln.add(at(CLIMAX, 37, B))

    trem = tremolo(dyn=[(0, .31), (beat(4), .3), (beat(5), .25), (beat(21), .25), (beat(25), .4), (beat(28), .6),
                        (beat(29), .25), (beat(41), .28), (beat(45), .28)])
    trem.add(pad(intro, pitch("A4"), pitch("F5"), 2))
    trem.add(pad(rise[4:], pitch("G4"), pitch("E5"), 3))
    trem.add(pad(outro, pitch("A4"), pitch("F5"), 2))

    # --- Woodwinds: under and inside the strings --------------------------------
    bsn = bassoon(dyn=[(beat(5), .42), (beat(13), .38), (beat(29), .5), (beat(37), .55), (beat(40) + 2, .4)])
    bsn.add(at(DUSK, 5, B, vel=64))
    bsn.add(at(DUSK, 29, B, transpose=-12, vel=66))
    bsn.add(at(CLIMAX, 37, B, transpose=-24, vel=66))

    clr = clarinet(dyn=[(beat(13), .38), (beat(29), .42), (beat(37), .46), (beat(40) + 2, .35)])
    clr.add(at(DUSK, 13, B, transpose=12, vel=56))
    clr.add(at(DUSK, 29, B, transpose=12, vel=56))
    clr.add(at(CLIMAX, 37, B, transpose=-12, vel=58))

    ob = oboe(dyn=[(beat(29), .38), (beat(37), .42), (beat(40) + 2, .3)])
    ob.add(at(DUSK, 29, B, transpose=12, vel=52))
    ob.add(at(CLIMAX, 37, B, transpose=-12, vel=54))

    # --- Brass --------------------------------------------------------------------
    # The horns stay under the strings: chords, never the tune.
    hn = horns(dyn=[(0, .36), (beat(4), .35), (beat(5), .3), (beat(13), .28), (beat(21), .3), (beat(27), .42),
                    (beat(29), .4), (beat(37), .48), (beat(40) + 2, .34), (beat(41), .32), (beat(45), .32)])
    outer_horns = "D3+A3:4 | Eb3+G3:4 | D3+A3:4 | C#3+E3:4"
    hn.add(at(outer_horns, 1, B, vel=50))
    hn.add(pad(a2, pitch("F3"), pitch("C4"), 2))
    hn.add(pad(rise, pitch("F3"), pitch("D4"), 2))
    hn.add(pad(a3, pitch("A3"), pitch("F4"), 3))
    hn.add(pad(peak[:-1], pitch("A3"), pitch("F4"), 3))
    hn.add(at("D4+F4+A4:2 r:2", 40, B))
    hn.add(at(outer_horns, 41, B, vel=50))

    tpt = trumpets(dyn=[(beat(29), .45), (beat(37), .52), (beat(40) + 2, .4)])
    tpt.add(at("D4:.75 A4:.25 Bb4:1 r:2", 29, B, vel=72))
    tpt.add(at("G4:.75 D5:.25 Eb5:1 r:2", 31, B, vel=72))
    tpt.add(at("A4:2 C#5:1 E5:1", 36, B, vel=66))
    tpt.add(at("D4:2 A4:2 | Bb4:4 | r:4 | D5:2 r:2", 37, B, vel=70))

    tbn = trombones(gain_db=-5, dyn=[(0, .3), (beat(21), .3), (beat(27), .42), (beat(29), .42), (beat(37), .5),
                                     (beat(40) + 2, .3), (beat(41), .3)])
    tbn.add(at("r:4 | Bb2+Eb3:4 | r:4 | r:4", 1, B, vel=55))
    tbn.add(pad(rise[4:], pitch("Bb2"), pitch("G3"), 2))
    tbn.add(pad(a3, pitch("A2"), pitch("F3"), 2))
    tbn.add(pad(peak[:-1], pitch("A2"), pitch("F3"), 2))
    tbn.add(at("D3+A3:2 r:2", 40, B))
    tbn.add(at("r:4 | Bb2+Eb3:4 | r:4 | r:4", 41, B, vel=55))

    tb = tuba(dyn=[(beat(29), .45), (beat(37), .52), (beat(40) + 2, .3)])
    tb.add(roots(a3 + peak[:-1], pitch("D2"), pitch("C#3")))
    tb.add(at("D2:2 r:2", 40, B))

    # --- Percussion ---------------------------------------------------------------
    tp = timpani(gain_db=2, dyn=[(0, .45), (beat(13), .5), (beat(21), .5), (beat(29), .65), (beat(37), .75),
                                 (beat(41), .45), (beat(45), .45)])
    for c in intro + a1 + a2 + rise[:6] + a3 + outro:
        if c.t % 4 == 0:
            tp.add([Note(c.t, 0.5, bass_pitch(c, pitch("D2"), pitch("C#3")), v=78)])
    tp.add(roll(beat(27), 8, pitch("A2"), rate=0.125, v0=30, v1=100))
    tp.add([Note(beat(37), 1.0, pitch("D2"), v=105), Note(beat(39), 0.5, pitch("A2"), v=90),
            Note(beat(39) + 2, 0.5, pitch("D3"), v=90), Note(beat(40), 1.0, pitch("D2"), v=110)])

    bd = bass_drum(dyn=[(0, .4), (beat(29), .55), (beat(37), .62), (beat(41), .4), (beat(45), .4)])
    # A heartbeat: a soft stroke on beat 1 and a softer one just after.
    for bar in list(range(1, 5)) + list(range(41, 45)):
        bd.add([Note(beat(bar), 0.8, pitch("C2"), v=70), Note(beat(bar) + 0.75, 0.8, pitch("C2"), v=55)])
    for bar in range(29, 41):
        bd.add([Note(beat(bar), 1.0, pitch("C2"), v=95 if bar % 4 == 1 else 75)])

    kt = kit(gain_db=12, lp=6000, dyn=[(0, .4), (beat(27), .5), (beat(29), .5), (beat(37), .55), (beat(41), .4)])
    # Snare on beat 4 with a short drag, and on beat 2 in the tutti.
    for bar in range(29, 37):
        kt.add([Note(beat(bar) + o, 0.2, 38, v=v)
                for o, v in ((1, 62), (2.75, 48), (2.875, 54), (3, 72))])
    kt.add(roll(beat(28), 4, 38, rate=0.0625, v0=20, v1=78))
    kt.add(swell(beat(28), 4, v0=10, v1=45))
    for bar in (29, 33, 37):
        kt.add([Note(beat(bar), 2.0, 57, v=82 if bar != 33 else 66)])

    parts = [low, spic, cb, vc, vla, vln2, vln, trem, bsn, clr, ob, hn, tpt, tbn, tb, tp, bd, kt]
    # Reserve headroom for the peaks of the short bows after Vorbis encoding.
    return Piece("battle_3", bpm=116, beats=44 * B, parts=orchestra(parts), rt60=1.9, wet=0.26, lufs=-16.94, ceiling_db=-2.0,
                 chords=allc)
