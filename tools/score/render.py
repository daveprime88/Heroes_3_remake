"""Render the music and effects for The Three Lanterns.

Usage, with the private toolchain's Python (see README.md):

    python -B render.py --out ../../game/assets/audio            # everything
    python -B render.py --out /tmp/audition title battle step      # a selection
    python -B render.py --out /tmp/audition --stems title          # also print stem levels
    python -B render.py --loop-offsets                             # print each loop start

Music tracks are written as loopable Ogg Vorbis files and effects as 16-bit
WAV files. An ending plays its opening once and then loops from its loop
start, which its Godot import file gives as ``loop_offset`` in seconds.
Rendering is deterministic: the same source gives the same audio.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import importlib  # noqa: E402

import numpy as np  # noqa: E402

import engine  # noqa: E402

MUSIC = ["title", "map", "town", "battle"]
# The other map areas, in the order the hero reaches them.
MUSIC += ["map_2", "map_3"]
# The town's second and third tracks, for one lantern lit and for two or three.
MUSIC += ["town_2", "town_3"]
# The two other battle tracks: the forest glade and the market square.
MUSIC += ["battle_2", "battle_3"]
ENDINGS = ["beacon", "flotilla"]
# Both endings ship together, so a lower Vorbis quality keeps the pair under 3 MiB.
ENDING_QUALITY = 0.5
EFFECTS = ["step", "pickup", "turn", "build", "lantern", "melee", "arrow", "spell",
           "defend", "victory", "defeat", "level", "tap"]


def stem_report(piece: engine.Piece) -> None:
    """Print each stem's loudness, to balance the orchestra by numbers."""
    _, stems = engine.mix(piece)
    for name, x in stems.items():
        active = x[np.abs(x).max(axis=1) > 1e-4]
        lufs = engine.loudness(active) if len(active) > engine.SR else float("nan")
        print(f"  {name:10s} {lufs:6.1f} LUFS while playing, peak "
              f"{20 * np.log10(np.abs(x).max() + 1e-12):6.1f} dBFS")


def loop_offset(name: str) -> float:
    """Seconds from the start of a music file to its loop start, to 6 decimals."""
    piece = importlib.import_module(f"pieces.{name}").build()
    return round(engine.loop_start_frame(piece) / engine.SR, 6)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path)
    ap.add_argument("--stems", action="store_true")
    ap.add_argument("--loop-offsets", action="store_true",
                    help="print 'name seconds' for each music file and exit")
    ap.add_argument("names", nargs="*")
    args = ap.parse_args()
    if args.loop_offsets:
        for name in MUSIC + ENDINGS:
            print(f"{name} {loop_offset(name):.6f}")
        return
    if args.out is None:
        ap.error("--out is required")
    args.out.mkdir(parents=True, exist_ok=True)
    names = args.names or MUSIC + ENDINGS + EFFECTS
    for name in names:
        t0 = time.time()
        if name in MUSIC + ENDINGS:
            piece = importlib.import_module(f"pieces.{name}").build()
            if args.stems:
                stem_report(piece)
            x = engine.render_piece(piece)
            if name in ENDINGS:
                engine.write_ogg(x, args.out / f"{name}.ogg", quality=ENDING_QUALITY)
            else:
                engine.write_ogg(x, args.out / f"{name}.ogg")
            kind = "ogg"
        elif name in EFFECTS:
            x = importlib.import_module("effects").EFFECTS[name]()
            engine.write_wav(x, args.out / f"{name}.wav")
            kind = "wav"
        else:
            raise SystemExit(f"unknown asset {name!r}")
        print(f"{name}.{kind}: {len(x) / engine.SR:6.2f} s in {time.time() - t0:4.1f} s")


if __name__ == "__main__":
    main()
