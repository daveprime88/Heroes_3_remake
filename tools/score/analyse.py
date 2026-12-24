"""Measure rendered audio: length, peaks, loudness and loop seams.

Usage:

    python -B analyse.py ../../game/assets/audio                 # print a table
    python -B analyse.py ../../game/assets/audio --png /tmp/plots  # also draw spectrograms

The seam figures compare the end of a music file with the start of its
loop. The two endings skip the opening on repeat. ``seam_jump`` is the step
at the join divided by the 99.9th percentile of steps between neighbouring
samples in the whole file. A value near or below 1 means the seam is no
larger than an ordinary step in the music. ``seam_db`` is the loudness
change across the seam, measured on 0.4 s each side.
"""

from __future__ import annotations

import argparse
import configparser
import json
import math
import sys
from pathlib import Path

import numpy as np
import pyloudnorm
import soundfile as sf
from scipy import signal


def db(x: float) -> float:
    return 20 * math.log10(max(x, 1e-12))


def loop_frame(path: Path, sr: int) -> int:
    """Use the Godot repeat point, or the score for an export before import."""
    settings = configparser.ConfigParser(interpolation=None, strict=False)
    if settings.read(f"{path}.import"):
        return round(settings.getfloat("params", "loop_offset") * sr)
    from render import ENDINGS, loop_offset
    return round(loop_offset(path.stem) * sr) if path.stem in ENDINGS else 0


def measure(path: Path) -> dict:
    x, sr = sf.read(path, dtype="float64", always_2d=True)
    up = signal.resample_poly(x, 4, 1, axis=0)
    info = {
        "file": path.name,
        "seconds": round(len(x) / sr, 3),
        "frames": len(x),
        "rate": sr,
        "channels": x.shape[1],
        "peak_dbfs": round(db(np.abs(x).max()), 2),
        "true_peak_dbtp": round(db(np.abs(up).max()), 2),
        "clipped_samples": int((np.abs(x) >= 0.999).sum()),
    }
    meter = pyloudnorm.Meter(sr, block_size=min(0.4, len(x) / sr * 0.9))
    info["lufs"] = round(meter.integrated_loudness(x), 1)
    if path.suffix == ".ogg":
        start = loop_frame(path, sr)
        info["loop_frame"] = start
        steps = np.abs(np.diff(x, axis=0)).max(axis=1)
        ref = np.percentile(steps, 99.9)
        info["seam_jump"] = round(float(np.abs(x[start] - x[-1]).max() / ref), 3)
        w = int(0.4 * sr)
        info["seam_db"] = round(db(np.sqrt((x[start:start + w] ** 2).mean())) - db(np.sqrt((x[-w:] ** 2).mean())), 2)
        # Short-term loudness range shows whether the track has real dynamics.
        st = short_term(x, sr)
        info["short_term_lufs_min_max"] = [round(float(np.percentile(st, 5)), 1),
                                           round(float(np.percentile(st, 95)), 1)]
    return info


def short_term(x: np.ndarray, sr: int) -> np.ndarray:
    """Short-term loudness every 0.5 s over 3 s windows (BS.1770 K-weighting)."""
    meter = pyloudnorm.Meter(sr, block_size=0.4)
    out = []
    for start in range(0, max(1, len(x) - 3 * sr), sr // 2):
        seg = x[start:start + 3 * sr]
        try:
            out.append(meter.integrated_loudness(seg))
        except ValueError:
            pass
    return np.array([v for v in out if np.isfinite(v)] or [-70.0])


def plot(path: Path, out_dir: Path) -> None:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    x, sr = sf.read(path, dtype="float64", always_2d=True)
    mono = x.mean(axis=1)
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(14, 6), sharex=True,
                                 gridspec_kw={"height_ratios": [3, 1]})
    f, t, s = signal.spectrogram(mono, sr, nperseg=4096, noverlap=3072)
    a1.pcolormesh(t, f, 10 * np.log10(s + 1e-12), shading="auto", vmin=-120, vmax=-30, cmap="magma")
    a1.set_yscale("symlog", linthresh=200)
    a1.set_ylim(30, 16000)
    a1.set_title(path.name)
    env = np.sqrt(np.convolve(mono ** 2, np.ones(sr // 10) / (sr // 10), mode="same"))
    a2.plot(np.arange(len(mono)) / sr, 20 * np.log10(env + 1e-9), lw=0.6)
    a2.set_ylim(-60, 0)
    a2.set_ylabel("RMS dB")
    fig.tight_layout()
    out_dir.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_dir / f"{path.stem}.png", dpi=80)
    plt.close(fig)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", type=Path)
    ap.add_argument("--png", type=Path)
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()
    rows = [measure(p) for p in sorted(args.folder.glob("*")) if p.suffix in (".ogg", ".wav")]
    if args.json:
        json.dump(rows, sys.stdout, indent=1)
        return
    for r in rows:
        extra = ""
        if "seam_jump" in r:
            extra = (f" seam_jump {r['seam_jump']:5.2f} seam_db {r['seam_db']:+5.1f}"
                     f" short-term {r['short_term_lufs_min_max']}")
        print(f"{r['file']:12s} {r['seconds']:7.2f}s {r['channels']}ch peak {r['peak_dbfs']:6.1f}"
              f" tp {r['true_peak_dbtp']:6.1f} {r['lufs']:6.1f} LUFS clip {r['clipped_samples']}{extra}")
    if args.png:
        for p in sorted(args.folder.glob("*")):
            if p.suffix in (".ogg", ".wav"):
                plot(p, args.png)


if __name__ == "__main__":
    main()
