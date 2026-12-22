"""Battle: "Storm at the Breakwater". D minor, 4/4, 132 beats a minute, 48 bars.

The battle tune is the lantern motif in the minor: D A B flat is the rise
to the (now minor) sixth, and A G# A F E keeps the moth flutter. A driving
string ostinato in 3+3+2 eighths carries every section, so a battle never
feels static. The brass is filtered to avoid harshness on a phone speaker.

Full orchestra: piccolo, flute, oboe, clarinet, bassoon; horns, trumpets,
trombones, tuba; timpani, bass drum, snare, cymbals, harp; first and second
violins, violas, cellos and basses, with bowed tremolo.

Bars 1-4    Ostinato in the low strings and timpani. Trombones and tuba swell
            on the B flat and A chords.
Bars 5-12   Horns and bassoon state the battle tune, trumpets answer.
Bars 13-20  The violins take the tune in octaves, doubled by flute, oboe and
            clarinet, with snare, bass drum and brass punctuation.
Bars 21-28  The heroine's turn: the lantern theme in F major on both violin
            sections, flute and oboe, a cello counter-line, horn chords and
            harp.
Bars 29-36  The storm builds over rising chords: tremolo strings, horn and
            trumpet calls, woodwind flutters, a timpani and snare roll and a
            cymbal swell. In bar 36 the woodwinds double the violins' run.
Bars 37-44  Tutti: the battle tune on violins, piccolo and flute in unison,
            and trumpets, horns an octave below, trombones and tuba, crashes
            and snare.
Bars 45-48  The ostinato settles and leads back to bar 1.
"""

from engine import Part, Piece
from notation import Chord, Note, bass_pitch, chord_at, name, pitch, voice
from pieces.common import *

B = 4

STORM = ("D4:1.5 A4:.5 Bb4:2 | A4:.5 G#4:.5 A4:.5 F4:.5 E4:2 | D4:1.5 A4:.5 Bb4:1 D5:1 | "
         "C#5:1.5 Bb4:.5 A4:2 | F5:1.5 E5:.5 D5:1 Bb4:1 | C5:1 D5:1 E5:1 G5:1 | "
         "F5:1.5 E5:.5 D5:1 C#5:.5 E5:.5 | D5:4")
STORM_CHORDS = "Dm:2 Bb/D:2 | Bb:2 A:2 | Gm:2 Bb:2 | A:4 | Bb:4 | C:4 | Gm:2 A7:2 | Dm:4"
HEROINE_CHORDS = ("F:2 Bb/F:2 | G/F:4 | Dm7:2 Bbmaj7:2 | Am7:2 Csus4:1 C:1 | Bbmaj7:2 Gm7:2 | "
                  "Dm:2 F/C:2 | Gm7:2 C7:2 | F:4")
RISING_CHORDS = "Bb:4 | C:4 | Dm:2 Bb/D:2 | Eb:4 | F:4 | G:4 | A:4 | A7:4"

# 3+3+2 eighths: accents on eighths 0, 3 and 6.
OSTINATO = [0, 0, 12, 0, 0, 12, 0, 7]
ACCENTS = {0: 100, 3: 92, 6: 92}


def ostinato(chords: list[Chord], low: int, high: int, shape=OSTINATO) -> list[Note]:
    out = []
    for c in chords:
        root = bass_pitch(c, low, high)
        for i in range(int(c.d * 2)):
            p = root + shape[(int((c.t * 2)) + i) % len(shape)]
            out.append(Note(c.t + i * 0.5, 0.32, p, v=ACCENTS.get((int(c.t * 2) + i) % 8, 72)))
    return out


def timpani_part(chords: list[Chord]) -> list[Note]:
    """Root on beat 1, and two eighths leading into the next bar."""
    out = []
    for c in chords:
        root = bass_pitch(c, pitch("D2"), pitch("C#3"))
        if c.t % 4 == 0:
            out.append(Note(c.t, 0.9, root, v=95))
        if (c.t + c.d) % 4 == 0:
            fifth = root + 7 if root + 7 <= pitch("A3") else root - 5
            out += [Note(c.t + c.d - 1, 0.45, fifth, v=70), Note(c.t + c.d - 0.5, 0.45, fifth, v=78)]
    return out


def motif_call(root: int, minor_sixth: bool) -> str:
    """The motif head (1 5 6) on any root, as melody text."""
    six = root + (8 if minor_sixth else 9)
    return f"{name(root)}:1.5 {name(root + 7)}:.5 {name(six)}:2"


def build() -> Piece:
    intro = chords_at("Dm:4 | Dm:4 | Bb:4 | A:4", 1, B)
    a = chords_at(STORM_CHORDS, 5, B)
    a1 = chords_at(STORM_CHORDS, 13, B)
    hero = chords_at(HEROINE_CHORDS, 21, B)
    rise = chords_at(RISING_CHORDS, 29, B)
    a2 = chords_at(STORM_CHORDS, 37, B)
    turn = chords_at("Dm:4 | Bb:4 | Gm:4 | A:4", 45, B)
    allc = intro + a + a1 + hero + rise + a2 + turn
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Strings -----------------------------------------------------------
    # The low strings play the ostinato with the short "fast strings" preset,
    # which renders about 15 dB quieter than the sustained presets.
    low = Part("low_strings", 48, pan=0.4, gain_db=15, reverb=0.25, vel=(45, 105), hp=40, humanize=0.004,
               dyn=[(0, .55), (beat(5), .6), (beat(13), .7), (beat(21), .6), (beat(29), .5),
                    (beat(36), .8), (beat(37), .82), (beat(45), .65), (beat(48), .55)])
    low.add(ostinato(intro + a + a1, pitch("D2"), pitch("C#3")))
    # The heroine's section rolls in plain root-fifth eighths.
    low.add(ostinato(hero, pitch("D2"), pitch("C#3"), shape=[0, 7, 12, 7, 0, 7, 12, 7]))
    low.add(ostinato(rise + a2 + turn, pitch("D2"), pitch("C#3")))

    vla = Part("violas", 48, pan=0.15, gain_db=14, reverb=0.28, vel=(40, 95), hp=120, humanize=0.004,
               dyn=[(0, .4), (beat(3), .45), (beat(13), .55), (beat(21), .5), (beat(29), .45), (beat(36), .7),
                    (beat(45), .45)])
    vla.add(ostinato(intro[2:] + a + a1, pitch("D3"), pitch("C#4")))
    vla.add(ostinato(rise + a2, pitch("D3"), pitch("C#4")))

    cb = basses(dyn=[(0, .5), (beat(21), .55), (beat(29), .5), (beat(37), .72), (beat(45), .5)])
    cb.add(roots(allc, pitch("C#2"), pitch("C3")))

    vln = violins(dyn=[(beat(13), .65), (beat(17), .7), (beat(21), .72), (beat(25), .78),
                       (beat(28), .7), (beat(29), .5), (beat(36), .78), (beat(37), .86),
                       (beat(45), .5)])
    vln.add(at(STORM, 13, B, transpose=12))
    vln.add(at(LANTERN_THEME, 21, B, transpose=15))
    # A rising run into the final statement (A harmonic minor).
    vln.add(at("r:2 A4:.25 B4:.25 C5:.25 D5:.25 E5:.25 F5:.25 G#5:.25 A5:.25", 36, B, vel=90))
    vln.add(at(STORM, 37, B, transpose=12))

    # The second violins play each tune an octave under the first violins.
    vln2 = violins2(dyn=[(beat(13), .55), (beat(17), .6), (beat(21), .6), (beat(25), .66), (beat(29), .4),
                         (beat(37), .72), (beat(45), .4)])
    vln2.add(at(STORM, 13, B))
    vln2.add(at(LANTERN_THEME, 21, B, transpose=3))
    vln2.add(at(STORM, 37, B))

    vc = cellos(dyn=[(beat(21), .58), (beat(25), .64), (beat(29), .5)])
    # A counter-line under the heroine's theme.
    vc.add(at("F3:2 Bb3:1 D4:1 | F3:2 G3:2 | D3:2 Bb2:2 | A2:2 C3:2 | Bb2:2 G2:2 | D3:2 C3:2 | "
              "G2:2 C3:2 | F3:4", 21, B))

    trem = tremolo(dyn=[(beat(29), .3), (beat(33), .42), (beat(35), .55), (beat(36), .68), (beat(37), .3)])
    trem.add(pad(rise, pitch("F4"), pitch("E5"), 3))

    # --- Woodwinds ---------------------------------------------------------
    picc = piccolo(dyn=[(beat(37), .5), (beat(41), .45)])
    # In unison with the flute: the piccolo's highest sample is C6, and the
    # octave above would stretch it by up to 14 semitones.
    picc.add(at(bars(STORM, 1, 4), 37, B, transpose=12))

    flt = flute(dyn=[(beat(13), .5), (beat(21), .5), (beat(25), .58), (beat(29), .45), (beat(36), .55),
                     (beat(37), .62), (beat(45), .4)])
    flt.add(at(STORM, 13, B, transpose=12, vel=60))
    flt.add(at(LANTERN_THEME, 21, B, transpose=15, vel=60))
    ob = oboe(dyn=[(beat(13), .45), (beat(21), .48), (beat(29), .42), (beat(37), .55), (beat(45), .38)])
    ob.add(at(STORM, 13, B, vel=60))
    ob.add(at(LANTERN_THEME, 21, B, transpose=3, vel=58))
    clr = clarinet(dyn=[(beat(13), .45), (beat(29), .45), (beat(36), .55), (beat(37), .5), (beat(45), .4)])
    clr.add(at(STORM, 13, B, vel=60))
    for bar in range(29, 36):
        # The moth flutter on the fifth of the chord under beats 3 and 4.
        c = chord_at(rise, beat(bar) + 2)
        r = next(p for p in range(pitch("Bb4"), pitch("A5") + 1) if p % 12 == c.root)
        five, four, three = r + 7, r + 6, r + (3 if 3 in c.intervals else 4)
        fig = f"r:2 {name(five)}:.25 {name(four)}:.25 {name(five)}:.25 {name(three)}:.25 {name(five)}:1"
        flt.add(at(fig, bar, B, vel=75))
        # The oboe's highest sample is B flat 5, so it drops an octave above C6.
        ob.add(at(fig, bar, B, transpose=-12 if five > pitch("C6") else 0, vel=62))
        clr.add(at(fig, bar, B, transpose=-12, vel=70))
    # Bar 36: the woodwinds double the violins' run into the tutti.
    run = "r:2 A4:.25 B4:.25 C5:.25 D5:.25 E5:.25 F5:.25 G#5:.25 A5:.25"
    flt.add(at(run, 36, B, transpose=12, vel=80))
    ob.add(at(run, 36, B, vel=72))
    clr.add(at(run, 36, B, vel=75))
    flt.add(at(STORM, 37, B, transpose=12, vel=62))
    ob.add(at(STORM, 37, B, vel=60))
    clr.add(at(STORM, 37, B, vel=60))

    bsn = bassoon(dyn=[(beat(5), .5), (beat(13), .55), (beat(21), .45), (beat(37), .55), (beat(45), .45)])
    bsn.add(at(bars(STORM, 1, 4), 5, B, transpose=-12))
    bsn.add(at(STORM, 13, B, transpose=-12, vel=65))
    bsn.add(at(STORM, 37, B, transpose=-12, vel=70))

    # --- Brass -------------------------------------------------------------
    hn = horns(dyn=[(0, .45), (beat(5), .62), (beat(13), .6), (beat(20) + 3, .55), (beat(21), .45),
                    (beat(28) + 3, .45), (beat(29), .5),
                    (beat(35), .75), (beat(37), .8), (beat(45), .5), (beat(48), .4)])
    hn.add(at("D3+A3:4 | D3+A3:4 | r:4 | r:4", 1, B, vel=60))
    hn.add(at(bars(STORM, 1, 4), 5, B))
    hn.add(at(STORM, 13, B, transpose=-12, vel=70))
    hn.add(pad(hero, pitch("A3"), pitch("F4"), 3))
    calls = []
    for bar in range(29, 36):
        c = chord_at(rise, beat(bar))
        root = bass_pitch(c, pitch("Bb3"), pitch("A4"))
        calls.append((bar, root, motif_call(root, minor_sixth=bar == 31)))
    # The horns call on the lower chords and hand the top two to the trumpets.
    for bar, root, text in calls:
        if root <= pitch("F4"):
            hn.add(at(text, bar, B))
    hn.add(at(STORM, 37, B, transpose=-12, vel=75))
    hn.add(at("D4:1.5 A4:.5 Bb4:2 | r:4 | D4:1.5 A4:.5 Bb4:2 | A4:4", 45, B, vel=65))

    tpt = trumpets(dyn=[(beat(9), .5), (beat(17), .55), (beat(29), .5), (beat(36), .7),
                        (beat(37), .74), (beat(45), .4)])
    tpt.add(at(bars(STORM, 5, 8), 9, B))
    tpt.add(at(bars(STORM, 5, 8), 17, B))
    for bar, root, text in calls:
        if root > pitch("F4"):
            tpt.add(at(text, bar, B, vel=75))
    tpt.add(at("E5:4", 36, B, vel=70))
    tpt.add(at(STORM, 37, B))

    tbn = trombones(gain_db=-5, dyn=[(0, .35), (beat(4), .5), (beat(13), .5), (beat(20) + 3, .42),
                                     (beat(21), .35), (beat(28) + 3, .35), (beat(29), .5), (beat(37), .65),
                                     (beat(45), .4)])
    tbn.add(pad(intro[2:], pitch("D3"), pitch("A3"), 2))
    for chords_ in (a1, a2):
        for c in chords_:
            # Short chords on beat 1 and on the "and" of beat 2, a brass punctuation.
            v = voice(c, pitch("D3"), pitch("D4"), 3)
            hits = [0.0, 1.5] if c.d == 4 else [0.0]
            for h in hits:
                tbn.add([Note(c.t + h, 0.45, p, v=85 if h == 0 else 75) for p in v])
    tbn.add(pad(hero, pitch("Bb2"), pitch("F3"), 2))
    tbn.add(pad(rise, pitch("Bb2"), pitch("G3"), 2))

    tb = tuba(dyn=[(0, .35), (beat(4), .5), (beat(13), .5), (beat(21), .42), (beat(29), .5),
                   (beat(37), .62), (beat(45), .4)])
    tb.add(roots(intro[2:], pitch("D2"), pitch("C#3")))
    for chords_ in (a1, a2):
        for c in chords_:
            tb.add([Note(c.t, 0.9, bass_pitch(c, pitch("D2"), pitch("C#3")), v=85)])
    tb.add(roots(hero + rise, pitch("D2"), pitch("C#3")))

    # --- Harp and percussion -----------------------------------------------
    hp = harp(dyn=[(beat(21), .5), (beat(25), .55), (beat(28), .45)])
    hp.add(arpeggio(hero, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, pitch("F2"), pitch("F5")))
    hp.add(gliss(beat(28) + 3, 1.0, pitch("D3"), pitch("D6"), {10, 2, 5}))

    tp = timpani(gain_db=3, dyn=[(0, .55), (beat(13), .65), (beat(29), .5), (beat(36), .75), (beat(37), .8),
                                 (beat(45), .6)])
    tp.add(timpani_part(intro + a + a1 + hero + rise[:7] + a2 + turn))
    tp.add(roll(beat(36), 4, pitch("A2"), rate=0.125, v0=40, v1=105))
    tp.add(roll(beat(48) + 2, 2, pitch("A2"), rate=0.125, v0=35, v1=75))

    bd = bass_drum(dyn=[(0, .5), (beat(37), .65), (beat(45), .45)])
    for bar in list(range(13, 21)) + list(range(37, 45)):
        bd.add([Note(beat(bar), 1.0, pitch("C2"), v=95 if bar % 4 == 1 else 75)])

    kt = kit(dyn=[(0, .45), (beat(29), .35), (beat(36), .6), (beat(37), .55), (beat(45), .35)])
    # Snare (note 38) on beats 2 and 4 with light pickups.
    for bar in list(range(13, 21)) + list(range(29, 36)) + list(range(37, 45)):
        kt.add([Note(beat(bar) + o, 0.2, 38, v=v)
                for o, v in ((1, 70), (1.25, 55), (1.5, 75), (3, 70), (3.5, 80))])
    kt.add(roll(beat(36), 4, 38, rate=0.0625, v0=25, v1=85))
    kt.add(swell(beat(36), 4, v0=15, v1=78))
    for bar in (13, 21, 37, 41):
        kt.add([Note(beat(bar), 2.0, 57, v=95 if bar != 21 else 70)])
    kt.add(swell(beat(12) + 2, 2, v0=10, v1=60))
    kt.add(swell(beat(20) + 2, 2, v0=10, v1=50))

    parts = [low, vla, cb, vln, vln2, vc, trem, picc, flt, ob, clr, bsn, hn, tpt, tbn, tb, hp, tp, bd, kt]
    return Piece("battle", bpm=132, beats=48 * B, parts=orchestra(parts), rt60=1.9, wet=0.28, lufs=-17.0,
                 chords=allc)
