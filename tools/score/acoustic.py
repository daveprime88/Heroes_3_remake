"""Mix the recorded orchestral parts as a small ensemble."""

import random
from dataclasses import replace
from typing import TYPE_CHECKING

import numpy as np

import chamber

if TYPE_CHECKING:
    from engine import Part, Piece

# Fader offsets in dB after the score's own balance. The two later maps
# have a single sweep in the written harp part, so they need less lift.
TRIMS = {
    "map": dict(harp=12, pizz=2, clarinet=3, oboe=1, bassoon=-2, horns=-9, violins2=-5,
                violas=-3, cellos=-3, flute=-3),
    "map_2": dict(harp=2, clarinet=4, flute=2, horns=-8, violins2=-10, violas=-3,
                  low_strings=4, bassoon=-2),
    "map_3": dict(harp=2, clarinet=3, flute=1, horns=-3, violins2=-7, cellos=-3,
                  bassoon=1, violas=-1),
    "town": dict(harp=11, pizz=2, waltz=4, violins2=-6, violas=-3, cellos=-2, horns=-7,
                 clarinet=3, flute=-2),
    "town_2": dict(harp=4, pizz=3, waltz=-9, violins2=-5, violas=-3, cellos=-2, horns=-9,
                   flute=3, clarinet=1, bassoon=-2),
    "town_3": dict(harp=9, violins2=-7, violas=-5, cellos=-3, horns=-8, clarinet=4,
                   flute=3, oboe=2),
    "battle": dict(harp=4, bassoon=3, horns=-5, violins2=-5, flute=-6, oboe=-2,
                   low_strings=-2, violas=-3, kit=-4, timpani=-4),
    "battle_2": dict(clarinet=4, bassoon=3, horns=-9, violins2=-7, violas=-2,
                     cellos=-3, spiccato=2, kit=-3, flute=-3),
    "battle_3": dict(horns=-8, bassoon=2, clarinet=3, cellos=-2, violins2=-6, oboe=-2,
                     low_strings=-1, spiccato=2, kit=-3, timpani=1),
    "title": dict(harp=4, clarinet=1, horns=-6, cellos=-2, flute=-3, violins2=-5,
                  violas=-3, bassoon=-2),
    "beacon": dict(harp=5, horns=-5, violins2=-6, violas=-3, flute=-2, bells=2,
                   bells_far=3, clarinet=2),
    "flotilla": dict(harp=5, horns=-5, violins2=-6, violas=-3, flute=-2, clarinet=2),
}

# Each pair gives the one-based bar and gain in dB. Keep a held chord
# audible at the join and make room when a second player takes the tune.
REPRISE = {"harp": [(6, 0), (7, -4), (8, 0)], "celesta": [(21, 0), (22, 4)],
           "cellos": [(21, 0), (22, 5)], "violas": [(21, 0), (22, 5)],
           "flute": [(6, 0), (7, -2), (8, 0)], "basses": [(21, 0), (22, 4)]}
RIDES = {
    "map": {"horns": [(46, 0), (47, 8)], "pizz": [(1, -2), (2, 0)]},
    "map_2": {"violas": [(4, 3), (5, -2), (12, -2), (13, 1), (21, -2), (37, 0)]},
    "map_3": {"cellos": [(12, 6), (13, 0), (28, 0), (29, 4), (45, 6)],
              "violins2": [(4, 5), (5, 0), (20, 0), (21, 4), (29, 0)]},
    "town": {"harp": [(4, -2), (5, 0)], "pizz": [(1, -3), (3, 0)],
             "cellos": [(51, 0), (52, 3)]},
    "town_2": {"pizz": [(1, -2), (2, 0), (20, 0), (21, -3), (36, -3), (37, 0)]},
    "town_3": {"violas": [(3, 4), (5, 0), (42, 0), (44, 3)]},
    "battle": {"low_strings": [(4, 3), (5, 0), (46, 0), (48, 3)],
               "timpani": [(4, 2), (5, 0), (47, 0), (48, 4)]},
    "battle_3": {"spiccato": [(43, 0), (44, 3)], "low_strings": [(43, 0), (44, 3)]},
    "beacon": REPRISE,
    "flotilla": REPRISE | {"clarinet": [(6, -2), (7, 0)], "harp": [(5, -2), (7, -4), (8, 0)]},
}

# A piano or harp decays before the repeat, while the next downbeat
# has several simultaneous attacks. Ease into the join over whole bars.
LOOP_BALANCE = {
    "map": [(1, -5), (2, -2), (3, 0), (46, 0), (48, 4)],
    "map_2": [(1, -2), (3, 0), (43, 0), (44, 1)],
    "map_3": [(1, -2), (2, 0)],
    "town_3": [(1, -3), (2, 0), (43, 0), (44, 4)],
    "title": [(1, -1), (2, 0), (31, 0), (32, 1)],
    "flotilla": [(21, 0), (22, 1.5)],
}

BACK_ROW = dict(tremolo=-12, basses=-4, glock=-6, celesta=-5, choir=-11,
                trumpets=-6, trombones=-8, tuba=-7, piccolo=-8)
BOWS = {"violins", "violins2", "violas", "cellos", "basses", "low_strings", "waltz", "spiccato"}
WINDS = {"flute", "oboe", "clarinet", "bassoon", "horns", "trumpets", "trombones"}


def balance(piece: "Piece") -> "Piece":
    """Keep the dry takes intact so the score and the effects can share them."""
    if piece.name not in TRIMS:
        return piece
    trims = BACK_ROW | TRIMS[piece.name]
    parts = []
    for p in piece.parts:
        gain = p.gain_db + trims.get(p.name, 0)
        layers = p.layers
        lp = p.lp
        if p.name in BOWS:
            lp = min(lp or 5000, 3150 if p.name in ("violins", "violas") else 4400)
            # The SFZ gain reference puts the soloist 11 dB above
            # the string section in the original layered part.
            if p.layers and p.program in (48, 49):
                gain -= 11
                layers = [(program, 11, *detune) for program, _, *detune in p.layers]
            elif p.program in (42, 43):
                layers = []
        parts.append(replace(p, gain_db=gain, layers=layers, lp=lp))
    return replace(piece, parts=parts, rt60=piece.rt60 * 0.56, wet=0.46)


def ride(x: np.ndarray, piece: "Piece", points: list, sr: int) -> None:
    """Interpolate gain between one-based bar positions on the score's tempo map."""
    if points:
        beats = 3 if piece.name.startswith(("map", "town")) else 4
        frames = [piece.seconds((bar - 1) * beats) * sr for bar, _ in points]
        x *= np.interp(np.arange(len(x)), frames, [10 ** (db / 20) for _, db in points])[:, None]


def phrase(x: np.ndarray, piece: "Piece", part: "Part", sr: int) -> None:
    """Shape a stereo stem in place without moving attacks or the loop point."""
    ride(x, piece, RIDES.get(piece.name, {}).get(part.name, []), sr)
    # The rolling harp figures share the cello's written line. Let the
    # strings ring between plucks instead of applying a change of bow.
    if chamber.instrument(piece.name, part.name) == chamber.FOLK:
        return
    if piece.name not in TRIMS or part.name not in BOWS | WINDS or not part.notes:
        return
    # A chord has one attack. Separate fades per pitch would cut the
    # whole stem several times when players change notes together.
    starts = sorted({n.t for n in part.notes})
    times = [piece.seconds(t) for t in starts]
    times.append(piece.seconds(max(n.t + n.d for n in part.notes)))
    rng = random.Random(f"{part.name}/{piece.seed}")
    points = [(0, 1.0)]
    for a, b in zip(times, times[1:]):
        span = b - a
        if span < 0.09:
            continue
        peak = rng.uniform(0.89, 1.12)
        if span < 0.45 and part.name in ("low_strings", "spiccato", "cellos", "violas"):
            # A short stroke needs a gap before the next attack. The room
            # return carries the decay through that gap.
            points.extend([(a + span * 0.29, peak * 1.4), (a + span * 0.63, 0.56),
                           (b, rng.uniform(0.10, 0.23))])
            continue
        if part.name in WINDS:
            release = 0.70
        elif span < 0.45:
            release = rng.uniform(0.26, 0.52)
        else:
            release = rng.uniform(0.43, 0.68)
        points.extend([(a + min(0.08, span * 0.32), peak),
                       (a + span * 0.58, peak * 0.9),
                       (b, release)])
    frames, levels = np.array(points).T
    x *= np.interp(np.arange(len(x)), frames * sr, levels)[:, None]
