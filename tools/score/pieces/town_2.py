"""Town, one lantern lit: "The Market Wakes". F major, 3/4, 126 beats a minute, 60 bars.

This track plays in Saltmere when one lantern is lit and the market is
open again. It is a quicker waltz than "Saltmere Hearth". Pizzicato and
short bowed chords play the waltz together, like stalls opening one by
one. The tune puts the lantern motif into a dance: F C D is the rise to
the sixth, and C B C A is the moth flutter through the raised fourth.

The strings carry the tune all the way through. The woodwinds and horns
only double the strings or answer at the ends of phrases. Orchestra:
flute, oboe, clarinet, bassoon; horns; timpani, suspended cymbal, harp;
first and second violins, violas, cellos and basses, arco and pizzicato.

Bars 1-4    The waltz starts: pizzicato basses and chords with short bowed
            chords, and the second violins holding A B A G.
Bars 5-12   The market tune on the first violins. The cellos and basses
            hold the bass notes softly under the pizzicato.
Bars 13-20  The tune again, with the second violins a third below, the
            violas holding the harmony and a cello counter-line.
Bars 21-28  B flat major: a broader tune for the cellos and violas in
            unison. The pizzicato and the bowed chords move above it.
Bars 29-36  The broad tune on the first violins and clarinet, an octave
            up, over a cello counter-line. The horns join and a timpani
            roll, a cymbal swell and a harp sweep lead into bar 37.
Bars 37-52  The fullest part: the market tune on both violin sections in
            thirds, doubled by the clarinet, with the cello counter-line,
            the violas and horns in the middle and arco basses.
Bars 53-60  Release: the motif passes from the cellos to the first
            violins, then both violin sections close in F over the violas
            a third below, and the waltz leads back to bar 1.
"""

from engine import Piece
from notation import Chord, Note, chord_at, pitch, voice
from pieces.common import *

B = 3

F_MAJOR = {5, 7, 9, 10, 0, 2, 4}
BB_MAJOR = {10, 0, 2, 3, 5, 7, 9}

INTRO_CHORDS = "F:3 | G/F:3 | F:3 | C7:3"
MARKET_1 = ("F4:1 C5:1 D5:1 | C5:.5 B4:.5 C5:1 A4:1 | Bb4:1 G4:1 E4:1 | F4:1 A4:1 C5:1 | "
            "D5:1 F5:1 D5:1 | C5:.5 B4:.5 C5:1 A4:1 | G4:1 Bb4:1 E5:1 | F5:2 r:1")
MARKET_1_CHORDS = "F6:3 | F:3 | C7:3 | F:3 | Bb:3 | F/A:3 | C7:3 | F:3"
MARKET_2 = ("F4:1 C5:1 D5:1 | C5:.5 B4:.5 C5:1 A4:1 | D5:1 F5:1 A5:1 | G5:1.5 F5:.5 D5:1 | "
            "C5:1 A4:1 F4:1 | Bb4:1 D5:1 F5:1 | E5:.5 F5:.5 G5:1 E5:1 | F5:2 r:1")
MARKET_2_CHORDS = "F6:3 | F:3 | Dm:3 | Gm7:3 | F/C:3 | Bb:3 | C7:3 | F:3"
# The broad tune: the motif in B flat (Bb F G, then F E F D).
BROAD_1 = ("Bb3:2 F4:1 | G4:3 | F4:1 E4:.5 F4:.5 D4:1 | C4:3 | Eb4:2 G4:1 | F4:2 D4:1 | "
           "C4:1.5 D4:.5 E4:1 | F4:3")
BROAD_1_CHORDS = "Bb:3 | Eb/Bb:3 | Bb:3 | F:3 | Eb:3 | Bb:3 | C7:3 | F:3"
BROAD_2 = ("Bb4:2 F5:1 | G5:3 | F5:1 E5:.5 F5:.5 D5:1 | C5:3 | Bb4:1 D5:1 G5:1 | F5:2 E5:1 | "
           "D5:1 C5:1 Bb4:1 | C5:3")
BROAD_2_CHORDS = "Bb:3 | Eb/Bb:3 | Bb:3 | F:3 | Gm:3 | C7sus4:2 C7:1 | Gm7:3 | C7:3"
CODA_CHORDS = "F6:3 | F:3 | Bb:3 | C7:3 | F6:3 | F:3 | C7:3 | F:3"
# Bars 57-60: the first four bars of the market tune, closing in F.
CODA_TUNE = "F4:1 C5:1 D5:1 | C5:.5 B4:.5 C5:1 A4:1 | G4:1 Bb4:1 E4:1 | F4:2 r:1"

# The cello counter-lines move in half notes against the tune's quarters.
CELLO_1 = "C4:2 D4:1 | C4:3 | Bb3:2 G3:1 | A3:2 C4:1 | D4:2 F4:1 | C4:2 A3:1 | C4:2 Bb3:1 | A3:3"
CELLO_2 = "C4:2 D4:1 | C4:3 | F4:2 D4:1 | Bb3:2 D4:1 | C4:3 | F4:2 D4:1 | C4:1 Bb3:1 G3:1 | A3:3"
CELLO_B2 = "D4:2 C4:1 | Bb3:3 | D4:1 C4:1 Bb3:1 | A3:3 | Bb3:2 D4:1 | C4:2 Bb3:1 | G3:2 F3:1 | E3:3"


def thirds(melody: list[Note], chords: list[Chord], scale: set[int], low: int) -> list[Note]:
    """A second voice a third below the tune, in the key.

    A note that lasts a beat or more keeps to the chord under it: if the
    third below is not a chord tone, the voice takes the sixth below or the
    nearest chord tone a third to a sixth down. Notes below ``low`` move up
    an octave.
    """
    out = []
    for n in melody:
        q = next((p for p in (n.p - 3, n.p - 4) if p % 12 in scale), n.p - 3)
        pcs = chord_at(chords, n.t).pcs
        if n.d >= 1.0 and q % 12 not in pcs:
            options = [p for p in (n.p - 8, n.p - 9) if p % 12 in pcs and p % 12 in scale]
            options += [p for p in range(n.p - 3, n.p - 10, -1) if p % 12 in pcs]
            q = options[0] if options else q
        while q < low:
            q += 12
        out.append(Note(n.t, n.d, q, n.v))
    return out


def market_waltz(chords: list[Chord], first: int, last: int, low: int, high: int, n: int = 3,
                 bass: tuple[int, int] | None = None, beats: tuple[int, ...] = (1, 2)) -> list[Note]:
    """Waltz chords on beats 2 and 3 of bars ``first`` to ``last``, with an optional bass on beat 1.

    The voicing follows the chord sounding on each beat, so a bar such as
    ``C7sus4:2 C7:1`` resolves on beat 3.
    """
    out, prev = [], None
    for bar in range(first, last + 1):
        t0 = (bar - 1) * B
        if bass:
            c = chord_at(chords, t0)
            p = next(p for p in range(bass[0], bass[1] + 1) if p % 12 == c.bass)
            out.append(Note(t0, 1.0, p, 72))
        for b in beats:
            c = chord_at(chords, t0 + b)
            v = voice(c, low, high, n, prev)
            prev = v
            out += [Note(t0 + b, 0.5, p, 64 if b == 1 else 56) for p in v]
    return out


def tie_over(notes: list[Note], end: float, beats: float) -> list[Note]:
    """Hold the notes that stop at ``end`` for ``beats`` more, across the loop point.

    The engine folds everything after the end of the score onto its start,
    so a held note sounds on into bar 1 of every repeat and of the first
    pass. Bar 1 then must not start the same note again.
    """
    for n in notes:
        if abs(n.t + n.d - end) < 1e-6:
            n.d += beats
    return notes


def build() -> Piece:
    intro = chords_at(INTRO_CHORDS, 1, B)
    a1 = chords_at(MARKET_1_CHORDS, 5, B)
    a2 = chords_at(MARKET_2_CHORDS, 13, B)
    b1 = chords_at(BROAD_1_CHORDS, 21, B)
    b2 = chords_at(BROAD_2_CHORDS, 29, B)
    c1 = chords_at(MARKET_1_CHORDS, 37, B)
    c2 = chords_at(MARKET_2_CHORDS, 45, B)
    coda = chords_at(CODA_CHORDS, 53, B)
    allc = intro + a1 + a2 + b1 + b2 + c1 + c2 + coda
    beat = lambda bar: (bar - 1) * B  # noqa: E731

    # --- Strings: the tune ---------------------------------------------------
    # A lower dynamic with more gain, a solo layer 4 dB quieter than SECTION_LAYERS
    # and a low-pass at 5 kHz keep the violins' tone soft on a phone speaker.
    vln = violins(lp=5000, gain_db=1.5, layers=[(40, -13.0, 0.0)],
                  dyn=[(0, .3), (beat(5), .48), (beat(12), .44), (beat(13), .46), (beat(19), .5),
                       (beat(21), .3), (beat(29), .44), (beat(33), .5), (beat(36), .52),
                       (beat(37), .52), (beat(41), .54), (beat(45), .52), (beat(49), .54), (beat(52), .48),
                       (beat(55), .42), (beat(57), .36), (beat(60), .3)])
    vln.add(at(MARKET_1, 5, B)).add(at(MARKET_2, 13, B))
    vln.add(at(BROAD_2, 29, B))
    vln.add(at(MARKET_1, 37, B)).add(at(MARKET_2, 45, B))
    vln.add(at("D5:1 F5:1 D5:1 | E5:1 C5:1 Bb4:1", 55, B)).add(at(CODA_TUNE, 57, B))

    vln2 = violins2(lp=6000, dyn=[(0, .36), (beat(4), .3), (beat(5), .2), (beat(13), .34),
                                 (beat(21), .26), (beat(29), .36), (beat(37), .44), (beat(45), .46),
                                 (beat(52), .4), (beat(57), .36), (beat(60), .28), (beat(61), .36)])
    # Bars 1-4: a slow shadow of the flutter, A B A G, over the waltz. Its A
    # starts on the last beat of bar 60 and is held across the loop point.
    vln2.add(at("r:3 | B4:3 | A4:3 | G4:2 r:1", 1, B, vel=78))
    vln2.add([Note(beat(60) + 2, 4, pitch("A4"), 70)])
    vln2.add(thirds(at(MARKET_2, 13, B), a2, F_MAJOR, pitch("G3")))
    # Bars 21-28: high held notes above the low tune.
    vln2.add(pad(b1, pitch("Bb4"), pitch("F5"), 1))
    vln2.add(thirds(at(BROAD_2, 29, B), b2, BB_MAJOR, pitch("G3")))
    vln2.add(thirds(at(MARKET_1, 37, B), c1, F_MAJOR, pitch("G3")))
    vln2.add(thirds(at(MARKET_2, 45, B), c2, F_MAJOR, pitch("G3")))
    vln2.add(at(CODA_TUNE, 57, B))

    vla = violas(dyn=[(0, .24), (beat(13), .3), (beat(21), .44), (beat(25), .48), (beat(28), .4),
                      (beat(29), .3), (beat(37), .36), (beat(53), .3), (beat(57), .38), (beat(60), .28)])
    vla.add(pad(a2, pitch("C4"), pitch("A4"), 2))
    vla.add(at(BROAD_1, 21, B))
    vla.add(pad(b2, pitch("D4"), pitch("Bb4"), 2))
    vla.add(pad(c1 + c2, pitch("C4"), pitch("A4"), 2))
    vla.add(thirds(at(CODA_TUNE, 57, B), coda, F_MAJOR, pitch("C3")))

    # The counter-lines stay a step below the violins' tune; bars 21-28 and 53-54 carry the tune.
    vc = cellos(dyn=[(0, .24), (beat(5), .22), (beat(13), .28), (beat(20), .3), (beat(21), .44), (beat(25), .48),
                     (beat(28), .4), (beat(29), .3), (beat(33), .34), (beat(36), .34), (beat(37), .34),
                     (beat(45), .36), (beat(52), .34), (beat(53), .42), (beat(54) + 2.5, .4), (beat(55), .22), (beat(60), .22)])
    # Bars 1-4 have only the F held over from bar 60, which keeps the intro light.
    vc.add(roots(a1, pitch("C3"), pitch("B3")))
    vc.add(at(CELLO_2, 13, B))
    vc.add(at(BROAD_1, 21, B))
    vc.add(at(CELLO_B2, 29, B))
    vc.add(at(CELLO_1, 37, B)).add(at(CELLO_2, 45, B))
    vc.add(at("F3:1 C4:1 D4:1 | C4:.5 B3:.5 C4:1 A3:1", 53, B))
    vc.add(tie_over(roots(within(coda, 55, 60, B), pitch("C3"), pitch("B3")), beat(61), B))

    cb = basses(dyn=[(0, .2), (beat(12), .2), (beat(13), .24), (beat(21), .3), (beat(29), .32),
                     (beat(36), .38), (beat(37), .38), (beat(52), .34), (beat(53), .28), (beat(60), .22)])
    # In bars 1-4 the arco basses only hold the F over from bar 60; the pizzicato plays the bass.
    cb.add(tie_over(roots(allc[len(intro):], pitch("C2"), pitch("B2")), beat(61), B))

    # --- Strings: the waltz ---------------------------------------------------
    # Pizzicato and short bowed chords play the same beats, like stalls opening.
    pz = pizz(hp=70, dyn=[(0, .4), (beat(21), .38), (beat(29), .36), (beat(37), .42), (beat(53), .38)])
    pz.add(market_waltz(intro + a1 + a2, 1, 20, pitch("A3"), pitch("F4"), bass=(pitch("C2"), pitch("B2"))))
    # Bar 1 also plucks the chord on the downbeat, so the loop starts as firmly as it ends.
    pz.add(market_waltz(intro, 1, 1, pitch("A3"), pitch("F4"), beats=(0,)))
    pz.add(market_waltz(b1 + b2, 21, 36, pitch("Bb4"), pitch("F5"), bass=(pitch("C2"), pitch("B2"))))
    pz.add(market_waltz(c1 + c2 + coda, 37, 60, pitch("A3"), pitch("F4"), bass=(pitch("C2"), pitch("B2"))))

    wz = Part("waltz", 48, pan=0.2, gain_db=16, reverb=0.32, vel=(35, 80), hp=150,
              dyn=[(0, .47), (beat(4) + 2, .51), (beat(5), .4), (beat(21), .36), (beat(29), .4), (beat(37), .46),
                   (beat(53), .4), (beat(60), .36)])
    wz.add(market_waltz(intro + a1 + a2, 1, 20, pitch("A3"), pitch("F4")))
    wz.add(market_waltz(b1 + b2, 21, 36, pitch("Bb4"), pitch("F5")))
    wz.add(market_waltz(c1 + c2 + coda, 37, 60, pitch("A3"), pitch("F4")))

    # --- Woodwinds ---------------------------------------------------------
    cl = clarinet(dyn=[(beat(29), .32), (beat(36), .4), (beat(37), .36), (beat(44), .34), (beat(45), .3)])
    cl.add(at(BROAD_2, 29, B, vel=60))
    cl.add(at(MARKET_1, 37, B, vel=60))

    fl = flute(dyn=[(0, .3)])
    # The flutter answers each market phrase on its last beat.
    for bar in (12, 20, 44):
        fl.add(at("r:2 C5:.25 B4:.25 C5:.25 A4:.25", bar, B, vel=62))

    ob = oboe(dyn=[(0, .34)])
    # Bars 24 and 28: the oboe answers the low tune while it holds a note.
    ob.add(at("r:1 A4:.5 Bb4:.5 C5:1", 24, B, vel=62))
    ob.add(at("r:1 A4:.5 G4:.5 F4:1", 28, B, vel=62))

    bsn = bassoon(dyn=[(0, .32), (beat(37), .34)])
    bsn.add(at("r:1 C3:.5 D3:.5 E3:1", 4, B, vel=72))
    # Bars 37-52: the bass line an octave up, which a phone speaker can play.
    bsn.add(roots(c1 + c2, pitch("C3"), pitch("B3")))

    # --- Horns -------------------------------------------------------------
    hn = horns(dyn=[(beat(13), .22), (beat(20), .2), (beat(33), .22), (beat(36), .32),
                    (beat(37), .3), (beat(45), .32), (beat(52), .26)])
    hn.add(pad(a2, pitch("F3"), pitch("C4"), 2))
    hn.add(pad(within(b2, 33, 36, B), pitch("G3"), pitch("E4"), 2))
    hn.add(pad(c1 + c2, pitch("F3"), pitch("D4"), 2))

    # --- Harp and percussion -------------------------------------------------
    hp = harp(dyn=[(0, .32)])
    # C E G Bb: the C7 under the sweep into bar 37.
    hp.add(gliss(beat(36) + 1, 2.0, pitch("C3"), pitch("C6"), {0, 4, 7, 10}))

    tp = timpani(dyn=[(0, .3)])
    tp.add(roll(beat(36), 3, pitch("C3"), v0=25, v1=60))
    tp.add(at("F2:3", 37, B, vel=70))
    tp.add(at("F2:3", 45, B, vel=55))

    kt = kit(dyn=[(0, .3)])
    kt.add(swell(beat(36) + 1, 2, v0=10, v1=50))

    parts = [vln, vln2, vla, vc, cb, pz, wz, cl, fl, ob, bsn, hn, hp, tp, kt]
    return Piece("town_2", bpm=126, beats=60 * B, parts=orchestra(parts), rt60=2.0, wet=0.3, lufs=-19.0,
                 chords=allc, tempo=breathe(126, B, [4, 12, 20, 28, 36, 44, 52, 60], 0.05))
