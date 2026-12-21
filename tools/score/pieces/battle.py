"""Battle: "Storm at the Breakwater". D minor, 4/4, 132 beats a minute, 48 bars.

The battle tune is the lantern motif in the minor: D A B flat is the rise
to the (now minor) sixth, and A G# A F E keeps the moth flutter. A driving
string ostinato in 3+3+2 eighths carries every section, so a battle never
feels static. The brass stays moderate and filtered to avoid harshness.

Bars 1-4    Ostinato and timpani.
Bars 5-12   Horns state the battle tune, trumpets answer.
Bars 13-20  Violins take the tune, with snare and brass punctuation.
Bars 21-28  The heroine's turn: the lantern theme in F major, broad strings.
Bars 29-36  The storm builds over rising chords, with horn calls and flutters.
Bars 37-44  Everyone plays the battle tune.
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

    # The low strings play the ostinato with the short "fast strings" preset,
    # which renders about 15 dB quieter than the sustained presets.
    low = Part("low_strings", 48, pan=0.4, gain_db=15, reverb=0.25, vel=(45, 105), hp=40, humanize=0.004,
               dyn=[(0, .55), (beat(5), .6), (beat(13), .7), (beat(21), .6), (beat(29), .45),
                    (beat(36), .8), (beat(37), .82), (beat(45), .65), (beat(48), .55)])
    low.add(ostinato(intro + a + a1, pitch("D2"), pitch("C#3")))
    # The heroine's section rolls in plain root-fifth eighths.
    low.add(ostinato(hero, pitch("D2"), pitch("C#3"), shape=[0, 7, 12, 7, 0, 7, 12, 7]))
    low.add(ostinato(rise + a2 + turn, pitch("D2"), pitch("C#3")))

    vla = Part("violas", 48, pan=0.15, gain_db=14, reverb=0.28, vel=(40, 95), hp=120, humanize=0.004,
               dyn=[(0, .4), (beat(13), .55), (beat(21), .5), (beat(29), .35), (beat(36), .7),
                    (beat(45), .45)])
    vla.add(ostinato(a1, pitch("D3"), pitch("C#4")))
    vla.add(ostinato(rise + a2, pitch("D3"), pitch("C#4")))

    cb = basses(dyn=[(0, .5), (beat(21), .55), (beat(29), .45), (beat(37), .7), (beat(45), .5)])
    cb.add(roots(allc, pitch("C#1") + 12, pitch("C2") + 12))

    hn = horns(dyn=[(0, .45), (beat(5), .62), (beat(13), .6), (beat(21), .55), (beat(29), .5),
                    (beat(35), .75), (beat(37), .8), (beat(45), .5), (beat(48), .4)])
    hn.add(at(bars(STORM, 1, 4), 5, B))
    hn.add(at(STORM, 13, B, transpose=-12, vel=70))
    hn.add(pad(hero, pitch("F3"), pitch("D4"), 3))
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
                        (beat(37), .72), (beat(45), .4)])
    tpt.add(at(bars(STORM, 5, 8), 9, B))
    tpt.add(at(bars(STORM, 5, 8), 17, B))
    for bar, root, text in calls:
        if root > pitch("F4"):
            tpt.add(at(text, bar, B, vel=75))
    tpt.add(at("E5:4", 36, B, vel=70))
    tpt.add(at(STORM, 37, B))

    tbn = trombones(gain_db=-5, dyn=[(beat(13), .5), (beat(21), .45), (beat(29), .5), (beat(37), .65),
                         (beat(45), .4)])
    for chords_ in (a1, a2):
        for c in chords_:
            # Short chords on beat 1 and on the "and" of beat 2, a brass punctuation.
            v = voice(c, pitch("D3"), pitch("D4"), 3)
            hits = [0.0, 1.5] if c.d == 4 else [0.0]
            for h in hits:
                tbn.add([Note(c.t + h, 0.45, p, v=85 if h == 0 else 75) for p in v])
    tbn.add(pad(hero, pitch("Bb2"), pitch("F3"), 2))
    tbn.add(pad(rise, pitch("Bb2"), pitch("G3"), 2))

    vln = violins(dyn=[(beat(13), .65), (beat(17), .7), (beat(21), .72), (beat(25), .78),
                       (beat(28), .7), (beat(29), .5), (beat(36), .75), (beat(37), .85),
                       (beat(45), .5)])
    vln.add(at(STORM, 13, B, transpose=12))
    vln.add(at(LANTERN_THEME, 21, B, transpose=15))
    # A rising run into the final statement (A harmonic minor).
    vln.add(at("r:2 A4:.25 B4:.25 C5:.25 D5:.25 E5:.25 F5:.25 G#5:.25 A5:.25", 36, B))
    vln.add(at(STORM, 37, B, transpose=12))

    vln2 = violins2(dyn=[(beat(21), .55), (beat(25), .62), (beat(29), .4), (beat(35), .6),
                         (beat(37), .7), (beat(45), .4)])
    vln2.add(pad(hero, pitch("A4"), pitch("F5"), 2))
    vln2.add(pad(rise, pitch("F4"), pitch("E5"), 2))
    vln2.add(pad(a2, pitch("F4"), pitch("D5"), 2))

    vc = cellos(dyn=[(beat(21), .6), (beat(25), .65), (beat(29), .5)])
    vc.add(at(LANTERN_THEME, 21, B, transpose=3 - 12))

    flt = flute(dyn=[(beat(29), .45), (beat(36), .55), (beat(37), .6), (beat(45), .4)])
    clr = clarinet(dyn=[(beat(29), .45), (beat(36), .55), (beat(45), .4)])
    for bar in range(29, 37):
        # The moth flutter on the fifth of the chord under beats 3 and 4.
        c = chord_at(rise, beat(bar) + 2)
        r = next(p for p in range(pitch("Bb4"), pitch("A5") + 1) if p % 12 == c.root)
        five, four, three = r + 7, r + 6, r + (3 if 3 in c.intervals else 4)
        fig = f"r:2 {name(five)}:.25 {name(four)}:.25 {name(five)}:.25 {name(three)}:.25 {name(five)}:1"
        flt.add(at(fig, bar, B, vel=75))
        clr.add(at(fig, bar, B, transpose=-12, vel=70))
    flt.add(at(STORM, 37, B, transpose=12, vel=60))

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
    for bar in list(range(13, 21)) + list(range(29, 36)):
        kt.add([Note(beat(bar) + o, 0.2, 38, v=v)
                for o, v in ((1, 70), (1.25, 55), (1.5, 75), (3, 70), (3.5, 80))])
    kt.add(roll(beat(36), 4, 38, rate=0.0625, v0=25, v1=95))
    for bar in (13, 37, 41):
        kt.add([Note(beat(bar), 2.0, 57, v=95)])
    kt.add(roll(beat(12) + 2, 2, 57, rate=0.0625, v0=10, v1=60))

    parts = [low, vla, cb, hn, tpt, tbn, vln, vln2, vc, flt, clr, tp, bd, kt]
    return Piece("battle", bpm=132, beats=48 * B, parts=parts, rt60=1.9, wet=0.28, lufs=-17.0,
                 chords=allc)
