"""Render the music and effects for The Three Lanterns.

Usage, with the private toolchain's Python (see README.md):

    python -B render.py --out ../../game/assets/audio            # everything
    python -B render.py --out /tmp/audition title battle step      # a selection
    python -B render.py --out /tmp/audition --stems title          # also print stem levels

Music tracks are written as loopable Ogg Vorbis files and effects as 16-bit
WAV files. Rendering is deterministic: the same source gives the same audio.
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


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--stems", action="store_true")
    ap.add_argument("names", nargs="*")
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    names = args.names or MUSIC + EFFECTS
    for name in names:
        t0 = time.time()
        if name in MUSIC:
            piece = importlib.import_module(f"pieces.{name}").build()
            if args.stems:
                stem_report(piece)
            x = engine.render_piece(piece)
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
