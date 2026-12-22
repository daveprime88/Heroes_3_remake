"""List long notes that are not in the chord under them, for a composer to review.

Usage: python -B harmony_report.py [title map map_2 map_3 town battle beacon flotilla]

A note is listed when it starts on a beat (on a dotted-quarter pulse in the
6/8 map track), lasts a beat or more and is not a tone of the written chord.
Some listed notes are intended: a pedal under a slash chord, a passing tone
or the raised fourth of the moth flutter. Others are mistakes. The report
does not decide which. Percussion is skipped.
"""

from __future__ import annotations

import importlib
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from notation import chord_at, name  # noqa: E402

PULSE = {"title": 1.0, "map": 1.5, "town": 1.0, "battle": 1.0, "beacon": 1.0, "flotilla": 1.0}
PULSE |= {"map_2": 1.5, "map_3": 1.5}
BAR = {"title": 4, "map": 3, "town": 3, "battle": 4, "beacon": 4, "flotilla": 4}
BAR |= {"map_2": 3, "map_3": 3}
# The town's second and third tracks.
PULSE.update({"town_2": 1.0, "town_3": 1.0})
BAR.update({"town_2": 3, "town_3": 3})
PULSE.update({"battle_2": 1.0, "battle_3": 1.0})
BAR.update({"battle_2": 4, "battle_3": 4})


def main() -> None:
    for piece_name in sys.argv[1:] or list(PULSE):
        piece = importlib.import_module(f"pieces.{piece_name}").build()
        print(f"== {piece_name}")
        for part in piece.parts:
            if part.drum or part.name in ("timpani", "bass_drum"):
                continue
            for n in part.notes:
                c = chord_at(piece.chords, n.t)
                on_pulse = (n.t % PULSE[piece_name]) < 1e-6
                if on_pulse and n.d >= 1.0 and n.p % 12 not in c.pcs:
                    bar = int(n.t // BAR[piece_name]) + 1
                    beat = n.t % BAR[piece_name] + 1
                    print(f"  {part.name:11s} bar {bar:2d} beat {beat:4.2f} {name(n.p):4s} "
                          f"lasts {n.d:.2f} over chord tones {sorted(c.pcs)}")


if __name__ == "__main__":
    main()
