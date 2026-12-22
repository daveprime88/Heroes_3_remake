"""Small sound-design building blocks for the effects, all synthesised.

Every function returns a mono float array at ``engine.SR``. Struck objects
use modal synthesis (a sum of decaying sine partials), and air, cloth and
grit use filtered noise. Each function takes a NumPy random generator, so a
fixed seed gives the same sound every time.
"""

from __future__ import annotations

import math

import numpy as np
from scipy import signal

from engine import SR


def n_samples(seconds: float) -> int:
    return int(round(seconds * SR))


def env(dur: float, attack: float, decay: float, curve: float = 1.0) -> np.ndarray:
    """Attack ramp, then exponential decay. ``decay`` is the time to fall 60 dB."""
    t = np.arange(n_samples(dur)) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1) ** curve
    d = np.exp(-6.91 * np.maximum(t - attack, 0) / decay)
    return a * d


def band(x: np.ndarray, lo: float | None, hi: float | None, order: int = 2) -> np.ndarray:
    if lo and hi:
        sos = signal.butter(order, (lo, hi), btype="bandpass", fs=SR, output="sos")
    elif lo:
        sos = signal.butter(order, lo, btype="highpass", fs=SR, output="sos")
    else:
        sos = signal.butter(order, hi, btype="lowpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def modal(freqs, t60s, amps, dur: float, rng: np.random.Generator, attack: float = 0.0005) -> np.ndarray:
    """Sum of decaying partials, as from a struck bar, plate or plank."""
    t = np.arange(n_samples(dur)) / SR
    out = np.zeros_like(t)
    for f, t60, a in zip(freqs, t60s, amps):
        out += a * np.sin(2 * math.pi * f * t + rng.uniform(0, 2 * math.pi)) * np.exp(-6.91 * t / t60)
    return out * np.clip(t / attack, 0, 1)


def soft_hit(dur: float, lo: float | None, hi: float | None, attack: float, decay: float,
             rng: np.random.Generator) -> np.ndarray:
    """Band-limited noise with a rounded attack: felt, cloth, leather or a foot on earth.

    It has no partials, so it never rings at a pitch the way ``modal`` does.
    """
    return band(rng.standard_normal(n_samples(dur)), lo, hi) * env(dur, attack, decay, curve=2.0)


def grains(dur: float, rng: np.random.Generator, count: int, lo: float, hi: float,
           decay: float = 0.004) -> np.ndarray:
    """A few tiny noise grains scattered over ``dur``: soil, fibre or paper crackle."""
    out = np.zeros(n_samples(dur))
    for _ in range(count):
        grain = band(rng.standard_normal(n_samples(decay * 3)), lo, hi) * env(decay * 3, 0.0005, decay)
        place(out, grain * rng.uniform(0.3, 1.0), dur * rng.random() ** 1.5)
    return out


def sweep_band(x: np.ndarray, f_start: float, f_end: float, q: float = 1.2) -> np.ndarray:
    """Band-pass filter whose centre glides from ``f_start`` to ``f_end`` (log scale).

    A state-variable filter runs sample by sample so the centre can move
    smoothly. The inputs here are under a second long, so a Python loop is fast enough.
    """
    n = len(x)
    fc = f_start * (f_end / f_start) ** (np.arange(n) / max(1, n - 1))
    g = np.tan(np.pi * fc / SR)
    k = 1.0 / q
    out = np.empty(n)
    ic1 = ic2 = 0.0
    for i in range(n):
        gi = g[i]
        a1 = 1.0 / (1.0 + gi * (gi + k))
        v3 = x[i] - ic2
        v1 = a1 * ic1 + gi * a1 * v3
        v2 = ic2 + gi * v1
        ic1, ic2 = 2 * v1 - ic1, 2 * v2 - ic2
        out[i] = v1
    return out


def karplus(freq: float, dur: float, rng: np.random.Generator, damping: float = 0.996,
            brightness: float = 0.5) -> np.ndarray:
    """Plucked string by the Karplus-Strong method, used for the bow string."""
    period = int(round(SR / freq))
    buf = band(rng.uniform(-1, 1, period), None, 1500 + 6000 * brightness)
    out = np.empty(n_samples(dur))
    for i in range(len(out)):
        j = i % period
        nxt = buf[(j + 1) % period]
        out[i] = buf[j]
        buf[j] = damping * 0.5 * (buf[j] + nxt)
    return out


def sparkles(dur: float, rng: np.random.Generator, count: int = 40, lo: float = 2500,
             hi: float = 9000, density_curve: float = 1.0) -> np.ndarray:
    """Tiny bell-like glints scattered over time, the light of the moths."""
    out = np.zeros(n_samples(dur))
    for _ in range(count):
        start = dur * rng.random() ** density_curve
        f = math.exp(rng.uniform(math.log(lo), math.log(hi)))
        glint = modal([f, f * 2.76], [rng.uniform(0.08, 0.35), 0.06], [1.0, 0.25],
                      0.4, rng, attack=0.002)
        i = n_samples(start)
        k = min(len(glint), len(out) - i)
        out[i:i + k] += glint[:k] * rng.uniform(0.3, 1.0)
    return out


def place(dst: np.ndarray, src: np.ndarray, at: float, gain: float = 1.0) -> np.ndarray:
    """Add ``src`` into ``dst`` starting at ``at`` seconds. Mono or stereo."""
    i = n_samples(at)
    k = min(len(src), len(dst) - i)
    if k > 0:
        dst[i:i + k] += gain * src[:k]
    return dst


def stereo(x: np.ndarray, pan: float = 0.0, width_ms: float = 0.0) -> np.ndarray:
    """Pan a mono sound (equal power). ``width_ms`` delays one side slightly."""
    left = x * math.cos((pan + 1) * math.pi / 4)
    right = x * math.sin((pan + 1) * math.pi / 4)
    if width_ms:
        d = n_samples(width_ms / 1000)
        right = np.concatenate([np.zeros(d), right[:-d]])
    return np.stack([left, right], axis=1)
