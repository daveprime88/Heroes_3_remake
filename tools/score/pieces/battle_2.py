"""Battle 2: "Skirmish in the Glade". D dorian, 4/4, 150 beats a minute, 56 bars.

The forest fights are the first and easiest, so this track is quick and
light, alert and not grim. It keeps the battle family's key, metre and
motif, but the minor sixth of "Storm at the Breakwater" becomes the major
sixth of D dorian: D A B, the lantern motif as first written, over a minor
chord. The moth flutter A G# A F E stays. Running eighths in the strings
drive every section, in place of the storm's 3+3+2 low-string ostinato.

The strings lead from start to end. Woodwinds and horns double them or add
one-beat colours. There is no harp, celesta or glockenspiel, and only light
brass and percussion.

Bars 1-4    The spiccato ostinato in the violas' register, light quarter
            notes in the cellos and basses, a soft horn fifth.
Bars 5-12   The glade tune on the first violins, with a cello counter-line.
            The second violins join an octave below in bar 9.
Bars 13-20  The cellos and violas take the tune in the tenor register. The
            ostinato moves up into the violins' register.
Bars 21-28  The clearing: a lyrical tune in F major on the first violins,
            with the second violins in sixths below and a walking cello line.
            The flute and the clarinet each play one short moth flutter.
Bars 29-36  The build: the first violins call the motif head on each rising
            chord, and the violas and cellos answer it in octaves below.
            Tremolo strings and a timpani roll swell into bar 37, and the
            violins run up into it, doubled by the flute and the clarinet.
Bars 37-44  Tutti: the tune on both violin sections in octaves, the cello
            counter-line, horn chords, trumpet calls, snare and cymbals.
Bars 45-52  The tune again, first on the cellos and violas, then on the
            violins, settling.
Bars 53-56  The opening texture again, which leads back to bar 1.
"""

from engine import Part, Piece
from notation import Chord, Note, bass_pitch, chord_at, name, pitch
from pieces.common import *

B = 4

GLADE = ("D5:.5 A5:.5 B5:1 A5:.5 G5:.5 F5:.5 E5:.5 | A5:.5 G#5:.5 A5:.5 F5:.5 E5:2 | "
         "D5:.5 A5:.5 B5:1 C6:.5 B5:.5 A5:.5 G5:.5 | F5:.5 G5:.5 A5:1 E5:2 | "
         "F5:.5 G5:.5 A5:.5 B5:.5 C6:1 B5:.5 A5:.5 | G5:.5 A5:.5 B5:.5 G5:.5 E5:2 | "
         "F5:.5 E5:.5 D5:.5 E5:.5 F5:.5 G5:.5 A5:.5 C#5:.5 | D5:2 r:2")
GLADE_CHORDS = "Dm6:4 | F:2 A:2 | Dm6:2 G:2 | Dm:2 Am:2 | F:2 C/E:2 | G:2 A:2 | Dm:2 A7:2 | Dm:4"
# The cellos' counter-line under the glade tune.
COUNTER = ("D3:2 F3:1 B3:1 | A3:2 C#4:2 | D4:1 B3:1 G3:2 | F3:2 E3:2 | A3:1 F3:1 G3:2 | "
           "B3:2 C#4:1 A3:1 | D4:1 F3:1 E3:1 G3:1 | D3:2 A2:2")

# The clearing: the motif head in F major, then the flutter through B
# natural, the raised fourth of F, the lantern's lydian colour.
CLEARING = ("F4:1.5 C5:.5 D5:2 | C5:.5 B4:.5 C5:.5 A4:.5 G4:2 | A4:1.5 E5:.5 F5:2 | "
            "E5:1.5 D5:.5 C5:2 | Bb4:1.5 F5:.5 G5:2 | F5:.5 E5:.5 F5:.5 D5:.5 C5:2 | "
            "Bb4:1 A4:1 G4:1 C#5:1 | D5:2 E5:1 C#5:1")
CLEARING_SECONDS = ("A3:2 F4:2 | E4:.5 D4:.5 E4:.5 C4:.5 B3:2 | C4:2 A4:2 | G4:2 E4:2 | "
                    "D4:2 Bb4:2 | A4:2 E4:2 | D4:1 A3:1 C4:1 E4:1 | F4:2 G4:1 E4:1")
CLEARING_CELLOS = ("F3:2 D3:2 | F3:2 G3:2 | A3:2 F3:2 | E3:2 C3:2 | D3:2 Bb2:2 | A2:2 C3:2 | "
                   "G2:1 F2:1 E2:1 A2:1 | D3:2 C#3:2")
CLEARING_CHORDS = ("F:2 Bb/F:2 | G/F:4 | Am:2 Dm:2 | C:4 | Bb:2 Gm:2 | Dm:2 Am:2 | "
                   "Gm:1 Dm/F:1 C/E:1 A:1 | Dm:2 A7:2")

OUTER_CHORDS = "Dm:4 | Dm6:4 | F:2 G:2 | A:4"
# One chord a bar for the motif calls, then a turn onto A. Each chord holds
# the sixth that the motif head rises to, the colour of the lantern.
RISE_CHORDS = "Gm6:4 | Fmaj7/A:4 | Bb6:4 | C6:4 | Dm6:4 | G6:4 | Bb6:2 C6:2 | A:4"
RUN = "r:2 A4:.25 B4:.25 C#5:.25 D5:.25 E5:.25 F5:.25 G5:.25 A5:.25"

# Indexes into the chord tones counted up from the root: root, fifth, octave,
# fifth, third, fifth, octave, fifth. Over Dm6 the "octave" is the dorian B.
RUNNING = [0, 2, 3, 2, 1, 2, 3, 2]
LIGHT = [0, 2, 1, 2, 0, 2, 1, 2]
ACCENTS = {0: 96, 4: 88, 2: 74, 6: 74}


def tones_from(c: Chord, low: int) -> list[int]:
    """The chord tones upward from the first root at or above ``low``."""
    root = next(p for p in range(low, low + 12) if p % 12 == c.root)
    return [p for p in range(root, root + 25) if p % 12 in c.pcs]


def running(chords: list[Chord], low: int, shape=RUNNING, length: float = 0.3) -> list[Note]:
    """Short bowed eighths on the chord tones. The shape keeps its place across chord changes."""
    out = []
    for c in chords:
        tones = tones_from(c, low)
        for i in range(int(c.d * 2)):
            k = int(round(c.t * 2)) + i
            out.append(Note(c.t + i * 0.5, length, tones[shape[k % 8]], v=ACCENTS.get(k % 8, 64)))
    return out


def pulse(chords: list[Chord], low: int, high: int) -> list[Note]:
    """Light quarter notes on the bass: root, octave, fifth, octave."""
    out = []
    for c in chords:
        root = bass_pitch(c, low, high)
        for i in range(int(c.d)):
            k = int(round(c.t)) + i
            step = [0, 12, 7, 12][k % 4]
            out.append(Note(c.t + i, 0.4, root + step, v=92 if k % 2 == 0 else 70))
    return out


def call(root: int, six: int) -> str:
    """The motif head (1 5 6) in two beats, as melody text."""
    return f"{name(root)}:.5 {name(root + 7)}:.5 {name(root + six)}:1"


def build() -> Piece:
    intro = chords_at(OUTER_CHORDS, 1, B)
    a1 = chords_at(GLADE_CHORDS, 5, B)
    a2 = chords_at(GLADE_CHORDS, 13, B)
    clear = chords_at(CLEARING_CHORDS, 21, B)
    rise = chords_at(RISE_CHORDS, 29, B)
    a3 = chords_at(GLADE_CHORDS, 37, B)
    a4 = chords_at(GLADE_CHORDS, 45, B)
    outro = chords_at(OUTER_CHORDS, 53, B)
    allc = intro + a1 + a2 + clear + rise + a3 + a4 + outro
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Strings: the ostinato ----------------------------------------------
    # The short "fast strings" preset, like the storm's ostinato, renders
    # about 15 dB under the sustained presets. -15 cents keeps it 10 cents
    # from the violins and 5 from the storm's low strings.
    spic = Part("spiccato", 48, pan=0.05, gain_db=14, reverb=0.3, vel=(45, 100), hp=140, humanize=0.004,
                detune=-15.0,
                dyn=[(0, .55), (beat(5), .5), (beat(13), .55), (beat(21), .45), (beat(29), .5),
                     (beat(36), .72), (beat(37), .7), (beat(45), .55), (beat(53), .55), (beat(57), .55)])
    spic.add(running(intro + a1, pitch("D3")))
    spic.add(running(a2, pitch("A4"), shape=LIGHT))
    spic.add(running(clear, pitch("C3"), shape=LIGHT))
    spic.add(running(rise[:6], pitch("D3"), shape=LIGHT))
    spic.add(running(rise[6:] + a3 + a4 + outro, pitch("D3")))

    low = Part("low_strings", 48, pan=0.4, gain_db=15, reverb=0.25, vel=(45, 100), hp=40, humanize=0.004,
               dyn=[(0, .5), (beat(5), .52), (beat(21), .45), (beat(29), .55), (beat(36), .72),
                    (beat(37), .72), (beat(45), .55), (beat(53), .5)])
    low.add(pulse(intro + a1 + a2 + rise + a3 + a4 + outro, pitch("D2"), pitch("C#3")))

    cb = basses(dyn=[(0, .4), (beat(5), .45), (beat(21), .5), (beat(29), .5), (beat(36), .68),
                     (beat(37), .7), (beat(45), .5), (beat(53), .4)])
    cb.add(roots(allc, pitch("C#2"), pitch("C3")))

    # --- Strings: the tunes ---------------------------------------------------
    vln = violins(dyn=[(beat(5), .62), (beat(9), .68), (beat(12) + 3, .6), (beat(21), .6), (beat(25), .66),
                       (beat(29), .62), (beat(35), .74), (beat(37), .82), (beat(44), .78),
                       (beat(49), .64), (beat(52) + 3, .5)])
    vln.add(at(GLADE, 5, B))
    vln.add(at(CLEARING, 21, B))
    for bar, c in zip(range(29, 35), rise[:6]):
        root = next(p for p in range(pitch("G4"), pitch("G5")) if p % 12 == c.bass)
        six = 8 if c.bass == 9 else 9  # the call on A takes the minor sixth, F, inside D dorian
        vln.add(at(call(root, six) + " r:2", bar, B))
    vln.add(at("Bb4:.5 F5:.5 G5:1 C5:.5 G5:.5 A5:1", 35, B))
    vln.add(at(RUN, 36, B, vel=90))
    vln.add(at(GLADE, 37, B))
    vln.add(at(bars(GLADE, 5, 8), 49, B))

    vln2 = violins2(dyn=[(beat(9), .58), (beat(13), .4), (beat(21), .52), (beat(25), .58),
                         (beat(29), .4), (beat(36), .6), (beat(37), .74), (beat(45), .45)])
    vln2.add(at(bars(GLADE, 5, 8), 9, B, transpose=-12))
    # Long chord tones under the cellos' tune.
    vln2.add(pad(a2, pitch("A4"), pitch("F5"), 1))
    vln2.add(at(CLEARING_SECONDS, 21, B))
    vln2.add(pad(rise[:6], pitch("D4"), pitch("A4"), 1))
    vln2.add(at(RUN, 36, B, transpose=-12, vel=85))
    vln2.add(at(GLADE, 37, B, transpose=-12))
    vln2.add(pad(a4[:7], pitch("A4"), pitch("F5"), 1))

    vla = violas(dyn=[(beat(13), .6), (beat(17), .66), (beat(20) + 3, .55), (beat(29), .55),
                      (beat(35), .68), (beat(45), .55), (beat(48) + 3, .5)])
    vla.add(at(GLADE, 13, B, transpose=-12))
    for bar, c in zip(range(29, 35), rise[:6]):
        root = next(p for p in range(pitch("G3"), pitch("G4")) if p % 12 == c.bass)
        six = 8 if c.bass == 9 else 9
        vla.add(at("r:2 " + call(root, six), bar, B))
    vla.add(at(bars(GLADE, 1, 4), 45, B, transpose=-12))

    # The counter-line sits a little under the violins' tune.
    vc = cellos(dyn=[(beat(5), .36), (beat(9), .4), (beat(13), .62), (beat(17), .68), (beat(20) + 3, .55),
                     (beat(21), .5), (beat(29), .55), (beat(35), .66), (beat(37), .58),
                     (beat(45), .6), (beat(48) + 3, .5)])
    vc.add(at(COUNTER, 5, B))
    vc.add(at(GLADE, 13, B, transpose=-12))
    vc.add(at(CLEARING_CELLOS, 21, B))
    for bar, c in zip(range(29, 35), rise[:6]):
        root = next(p for p in range(pitch("G2"), pitch("G3")) if p % 12 == c.bass)
        six = 8 if c.bass == 9 else 9
        vc.add(at("r:2 " + call(root, six), bar, B))
    vc.add(at("Bb2:2 C3:2 | A2:4", 35, B))
    vc.add(at(COUNTER, 37, B))
    vc.add(at(bars(GLADE, 1, 4), 45, B, transpose=-12))

    trem = tremolo(dyn=[(beat(29), .25), (beat(33), .38), (beat(35), .5), (beat(36), .64), (beat(37), .25)])
    trem.add(pad(rise, pitch("A4"), pitch("F5"), 2))

    # --- Woodwinds: doubling and colour ------------------------------------
    flt = flute(dyn=[(beat(21), .45), (beat(36), .5), (beat(37), .46), (beat(45), .4)])
    flt.add(at("r:2 C6:.25 B5:.25 C6:.25 A5:.25 G5:1", 22, B, vel=62))
    flt.add(at(RUN, 36, B, transpose=12, vel=66))
    # In unison with the first violins, well under them.
    flt.add(at(GLADE, 37, B, vel=50))

    clr = clarinet(dyn=[(beat(9), .4), (beat(21), .42), (beat(36), .5), (beat(37), .45), (beat(45), .38)])
    clr.add(at("r:2 G4:.25 F4:.25 G4:.25 E4:.25 C4:1", 24, B, vel=62))
    clr.add(at(RUN, 36, B, vel=70))
    clr.add(at(GLADE, 37, B, transpose=-12, vel=52))

    ob = oboe(dyn=[(beat(5), .4), (beat(37), .4)])
    # A one-beat echo of the moth flutter under each held E.
    for bar in (6, 10):
        ob.add(at("r:2 A4:.25 G#4:.25 A4:.25 F4:.25 E4:1", bar, B, vel=58))

    bsn = bassoon(dyn=[(beat(9), .42), (beat(13), .45), (beat(21), .38), (beat(37), .5), (beat(45), .42)])
    bsn.add(at(bars(COUNTER, 5, 8), 9, B))
    bsn.add(at(COUNTER, 37, B, vel=70))

    # --- Brass, light --------------------------------------------------------
    # The horns stay under the strings: a soft bed, never the tune.
    hn = horns(dyn=[(0, .34), (beat(5), .33), (beat(13), .38), (beat(21), .32), (beat(29), .34),
                    (beat(35), .36), (beat(37), .44), (beat(45), .4), (beat(53), .34)])
    hn.add(at("D3+A3:4 | D3+A3:4 | F3+A3:2 G3+B3:2 | A3+C#4:4", 1, B, vel=48))
    hn.add(pad(a2, pitch("F3"), pitch("D4"), 2))
    hn.add(pad(clear, pitch("A3"), pitch("F4"), 3))
    hn.add(pad(rise[6:], pitch("A3"), pitch("F4"), 3))
    hn.add(pad(a3, pitch("A3"), pitch("F4"), 3))
    hn.add(at("D3+A3:4 | D3+A3:4 | F3+A3:2 G3+B3:2 | A3+C#4:4", 53, B, vel=48))

    tpt = trumpets(dyn=[(beat(37), .48), (beat(45), .4)])
    for bar in (37, 39):
        tpt.add(at("D4:.5 A4:.5 B4:1 r:2", bar, B, vel=70))
    tpt.add(at("r:2 A4:.5 C#5:.5 E5:1", 43, B, vel=66))

    # --- Percussion, light -----------------------------------------------------
    tp = timpani(gain_db=2, dyn=[(0, .45), (beat(13), .5), (beat(29), .45), (beat(36), .7), (beat(37), .65),
                                 (beat(45), .5)])
    for c in allc:
        if c.t % 8 == 0 and not 29 <= c.t // 4 + 1 <= 36:
            root = bass_pitch(c, pitch("D2"), pitch("C#3"))
            tp.add([Note(c.t, 0.6, root, v=80)])
    for bar in (4, 12, 20, 28, 44, 52, 56):
        tp.add([Note(beat(bar) + 3, 0.3, pitch("A2"), v=62), Note(beat(bar) + 3.5, 0.3, pitch("A2"), v=72)])
    tp.add(roll(beat(35), 8, pitch("A2"), rate=0.125, v0=30, v1=100))

    kt = kit(gain_db=15, lp=6000, dyn=[(0, .35), (beat(13), .38), (beat(36), .5), (beat(37), .45), (beat(45), .35)])
    # Brushed snare on beats 2 and 4, with a light pickup.
    for bar in list(range(13, 21)) + list(range(37, 45)):
        kt.add([Note(beat(bar) + o, 0.2, 38, v=v) for o, v in ((1, 55), (3, 58), (3.5, 45))])
    kt.add(swell(beat(36), 4, v0=10, v1=52))
    for bar in (37, 41):
        kt.add([Note(beat(bar), 2.0, 57, v=78 if bar == 37 else 62)])
    kt.add(swell(beat(20) + 2, 2, v0=8, v1=40))

    parts = [spic, low, cb, vln, vln2, vla, vc, trem, flt, clr, ob, bsn, hn, tpt, tp, kt]
    return Piece("battle_2", bpm=150, beats=56 * B, parts=orchestra(parts), rt60=1.8, wet=0.27, lufs=-17.0,
                 chords=allc)
