"""The one-shot effects. Musical stings use the orchestra; foley is synthesised.

``EFFECTS`` maps each file name to a function that returns the finished
audio. Levels follow each sound's job: frequent sounds (tap, step) peak
well below the occasional ones (melee, victory), so a busy turn does not
tire the ear. Each musical sting quotes the lantern motif.
"""

from __future__ import annotations

import numpy as np
import pyloudnorm

import engine
from engine import Note, Part, Piece
from notation import pitch, seq
from pieces.common import (FLUTTER, celesta, cellos, choir, glock, gliss, harp, horns, kit,
                           pizz, roll, timpani, trombones, trumpets, violas, violins, violins2,
                           basses, clarinet, flute)
from synth import (band, env, grains, karplus, modal, n_samples, place, soft_hit, sparkles,
                   stereo, sweep_band)


def music(bpm: float, beats: float, parts: list[Part], rt60: float = 1.8, wet: float = 0.3,
          tail: float = 3.0) -> np.ndarray:
    """Mix a short orchestral layer without mastering it."""
    piece = Piece("sting", bpm=bpm, beats=beats, parts=parts, loop=False, tail=tail,
                  rt60=rt60, wet=wet)
    x, _ = engine.mix(piece)
    return x


def loudness(x: np.ndarray) -> float:
    """Integrated loudness in LUFS, as analyse.py measures it.

    A sound shorter than 0.45 s gets a gating block of 90% of its length,
    because the standard 0.4 s block does not fit.
    """
    return pyloudnorm.Meter(engine.SR, block_size=min(0.4, len(x) / engine.SR * 0.9)) \
        .integrated_loudness(x)


def room(x: np.ndarray, rt60: float = 0.5, wet: float = 0.18, seed: int = 11) -> np.ndarray:
    """A small, soft room around a dry stereo sound."""
    if x.ndim == 1:
        x = stereo(x)
    pad = np.zeros((n_samples(rt60 * 1.2), 2))
    x = np.concatenate([x, pad])
    return x + wet * engine.stereo_reverb(x, engine.hall_ir(rt60, seed=seed, predelay=0.006))


def finish(x: np.ndarray, *, lufs: float | None = None, peak_db: float | None = None,
           max_s: float | None = None) -> np.ndarray:
    """Trim silence, set the level and keep the true peak at or below -1 dBTP.

    ``max_s`` shortens a long ring-out: the last 40% of the kept length
    fades out on a curve, so the end sounds like a natural decay.
    """
    level = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    top = level.max()
    loud = np.nonzero(level > top * 10 ** (-66 / 20))[0]
    start = max(0, loud[0] - n_samples(0.002))
    x = x[start:loud[-1] + 1].copy()
    fade = min(len(x) // 4, n_samples(0.03))
    if max_s is not None and len(x) > n_samples(max_s):
        x = x[:n_samples(max_s)]
        fade = int(len(x) * 0.4)
    ramp = np.linspace(1, 0, fade) ** 2
    x[-fade:] *= ramp[:, None] if x.ndim == 2 else ramp
    if lufs is not None:
        x2 = x if x.ndim == 2 else x[:, None]
        x = x * engine.db(lufs - loudness(x2))
    if peak_db is not None:
        x = x * engine.db(peak_db) / np.abs(x).max()
    x2 = x if x.ndim == 2 else x[:, None]
    x2 = engine.limit(x2, -1.5, wrap=False, window_s=0.005)
    tp = engine.true_peak_db(x2)
    if tp > -1.0:
        x2 = x2 * engine.db(-1.05 - tp)
    return x2 if x.ndim == 2 else x2[:, 0]


# --- Foley ------------------------------------------------------------------
#
# The sounds that repeat (tap, step, build's knocks, defend) are soft foley:
# filtered noise with a rounded attack of a few milliseconds and no pitched
# body, so they never "donk" like a stock interface sound. They sit well
# under the occasional effects and give way to the music.

def step() -> np.ndarray:
    """One soft footfall on earth: a muffled press, a brush of soil and a little grit."""
    rng = np.random.default_rng(101)
    dur = 0.2
    press = soft_hit(dur, 90, 450, 0.006, 0.075, rng)
    brush = band(rng.standard_normal(n_samples(0.07)), 450, 1900) * np.hanning(n_samples(0.07)) ** 2
    soil = grains(0.06, rng, count=7, lo=1200, hi=3200, decay=0.003)
    out = np.zeros(n_samples(dur))
    place(out, press, 0.0)
    place(out, 0.08 * brush, 0.004)
    place(out, 0.06 * soil, 0.01)
    return finish(room(band(out, 90, 3500), rt60=0.25, wet=0.05), lufs=-36.5)


def tap() -> np.ndarray:
    """A fingertip on felt over wood, for buttons: a short, dull touch with no ring."""
    rng = np.random.default_rng(102)
    dur = 0.09
    pad = soft_hit(dur, 300, 1500, 0.004, 0.035, rng)
    touch = soft_hit(dur, 1100, 2800, 0.003, 0.012, rng)
    x = band(pad + 0.3 * touch, None, 3500)
    return finish(room(x, rt60=0.2, wet=0.04), lufs=-36.3)


def melee() -> np.ndarray:
    """A sword meeting a blade or shield: crack, ringing steel and a dull body blow."""
    rng = np.random.default_rng(103)
    dur = 0.9
    crack = band(rng.standard_normal(n_samples(dur)), 900, 7000) * env(dur, 0.0005, 0.025)
    freqs = [612, 615, 1431, 2213, 2218, 3172, 4381]
    ring = modal(freqs, [0.55, 0.5, 0.42, 0.33, 0.3, 0.22, 0.16],
                 [0.5, 0.5, 0.55, 0.4, 0.3, 0.25, 0.15], dur, rng)
    blow = soft_hit(dur, 60, 300, 0.004, 0.06, rng)
    x = 0.9 * crack + 0.32 * ring + 1.1 * blow
    x = band(x, 45, 8500)
    return finish(room(stereo(x, 0.0, width_ms=0.4), rt60=0.6, wet=0.22), lufs=-25.3)


def arrow() -> np.ndarray:
    """A bow string's release and the arrow's flight away from the archer."""
    rng = np.random.default_rng(104)
    dur = 0.55
    twang = karplus(104, dur, rng, damping=0.993, brightness=0.35) * env(dur, 0.001, 0.25)
    knock = modal([680, 1500], [0.03, 0.02], [0.5, 0.2], dur, rng)
    air = rng.standard_normal(n_samples(0.42))
    swish = sweep_band(air, 2300, 650, q=1.6) * np.hanning(len(air)) ** 1.5
    out = np.zeros(n_samples(dur))
    place(out, 0.9 * twang + knock, 0.0)
    place(out, 1.1 * swish, 0.04)
    return finish(room(stereo(band(out, 70, 9000), -0.1, width_ms=0.3), rt60=0.5, wet=0.15),
                  peak_db=-5.0)


def defend() -> np.ndarray:
    """Raising a shield: a leather creak, then the padded shield settles against the arm."""
    rng = np.random.default_rng(105)
    dur = 0.45
    creak = sweep_band(rng.standard_normal(n_samples(0.18)), 600, 1500, q=1.4)
    creak *= np.hanning(n_samples(0.18))
    settle = soft_hit(0.3, 90, 700, 0.005, 0.09, rng)
    strap = soft_hit(0.3, 700, 2000, 0.003, 0.02, rng)
    out = np.zeros(n_samples(dur))
    place(out, 0.3 * creak, 0.0)
    place(out, settle + 0.15 * strap, 0.12)
    return finish(room(band(out, 70, 4000), rt60=0.4, wet=0.1), lufs=-29.5)


def knock(rng: np.random.Generator, bright: float = 1.0) -> np.ndarray:
    """A felt-wrapped mallet on a beam: a dull knock with no ring."""
    thud = soft_hit(0.2, 120, 800, 0.005, 0.06, rng)
    wood = soft_hit(0.2, 600 * bright, 1600 * bright, 0.004, 0.02, rng)
    return band(thud + 0.35 * wood, None, 3000)


# --- Musical stings -----------------------------------------------------------

def victory() -> np.ndarray:
    """Fanfare: the motif rises to the top D and the full orchestra holds D major."""
    b = 4
    tpt = trumpets(dyn=[(0, .7), (7, .8), (11, .6)], gain_db=2)
    tpt.add(seq("A4:1/3 A4:1/3 A4:1/3 D5:1.5 A5:.5 B5:2 | A5:.5 G#5:.5 A5:.5 F#5:.5 A5:4", bar=None))
    hn = horns(dyn=[(0, .7), (7, .8), (11, .6)])
    hn.add(seq("A3:1/3 A3:1/3 A3:1/3 F#4:1.5 F#4:.5 G4:2 F#4:2 D4+F#4+A4:4"))
    tbn = trombones(dyn=[(0, .55), (7, .65)], gain_db=-3)
    tbn.add(seq("A2:1 D3+A3:2 D3+B3:2 D3+A3:2 D3+F#3+A3:4"))
    vln = violins(dyn=[(0, .6), (7, .75), (11, .6)])
    vln.add(seq("r:1 D5+F#5:2 D5+G5:2 D5+F#5:1.75 F#5+A5:.25 A5+D6:4"))
    vla = violas(dyn=[(0, .55)])
    vla.add(seq("r:1 A3+D4:2 B3+D4:2 A3+D4:2 A3+D4+F#4:4"))
    vc = cellos(dyn=[(0, .6)])
    vc.add(seq("A2:1 D3:2 G3:2 D3:2 D3:4"))
    cb = basses(dyn=[(0, .6)])
    cb.add(seq("A1:1 D2:6 D2:4"))
    hp = harp(dyn=[(0, .6)])
    hp.add(gliss(6.0, 1.0, pitch("D3"), pitch("D6"), {2, 4, 6, 7, 9, 11, 1}))
    hp.add(seq("r:7 D3+A3+D4+F#4:4"))
    gl = glock(dyn=[(0, .6)])
    gl.add(seq("r:7 D6:.5 F#6:.5 A6:.5 D7:2.5"))
    tp = timpani(dyn=[(0, .65)], gain_db=5)
    tp.add(seq("A2:1/3 A2:1/3 A2:1/3 D2:1 r:3 A2:.5 A2:.5 r:1"))
    tp.add(roll(7, 3.5, pitch("D2"), v0=50, v1=90))
    tp.add(seq("r:10.5 D2:1"))
    kt = kit(dyn=[(0, .6)])
    kt.add([Note(7, 3.0, 57, v=100), Note(1, 1.0, 57, v=55)])
    x = music(112, 11, [tpt, hn, tbn, vln, vla, vc, cb, hp, gl, tp, kt], rt60=2.2, wet=0.32,
              tail=2.5)
    return finish(x, lufs=-15.0, max_s=8.0)


def defeat() -> np.ndarray:
    """A quiet, sad turn: the motif falls in D minor and settles on a low D."""
    hn = horns(dyn=[(0, .45), (4, .4), (8, .3)])
    hn.add(seq("D4:1 A4:1 Bb4:1.5 A4:.5 G4:.5 F4:.5 E4:1 D4:3"))
    vla = violas(dyn=[(0, .3), (6, .25), (9, .15)])
    vla.add(seq("F3+A3:2 G3+Bb3:2 G3+Bb3:1 G3+C#4:1 F3+A3:3"))
    vln = violins2(dyn=[(0, .25), (6, .22), (9, .12)])
    vln.add(seq("A4:2 D5:2 D5:1 E5:1 D5:3"))
    vc = cellos(dyn=[(0, .4), (6, .35), (9, .2)])
    vc.add(seq("D3:2 Bb2:2 G2:1 A2:1 D2:3"))
    cb = basses(dyn=[(0, .35), (9, .2)])
    cb.add(seq("D2:2 Bb1:2 G1:1 A1:1 D1:3"))
    hp = harp(dyn=[(0, .5)])
    hp.add(seq("r:6 D2+A2+D3+F3:3"))
    cl = clarinet(dyn=[(0, .3)])
    cl.add(seq("r:6.5 A4:.25 G#4:.25 A4:.5 F4:1.5", vel=60))
    tp = timpani(dyn=[(0, .4)])
    tp.add(roll(6, 2, pitch("D2"), v0=20, v1=40))
    x = music(76, 9, [hn, vla, vln, vc, cb, hp, cl, tp], rt60=2.4, wet=0.34, tail=3.0)
    return finish(x, lufs=-18.0, max_s=8.5)


def level() -> np.ndarray:
    """A bright rise: harp up to the top, the motif on glockenspiel, a warm horn chord."""
    hp = harp(dyn=[(0, .6)])
    hp.add(seq("D4:.25 F#4:.25 A4:.25 D5:.25 F#5:.25 A5:.25 D6:1.5", vel=80))
    gl = glock(dyn=[(0, .65)])
    gl.add(seq("r:1.5 D6:.5 A6:.5 B6:1 A6:2"))
    hn = horns(dyn=[(0, .35), (1.5, .55), (3, .5), (5, .3)])
    hn.add(seq("r:1 D4+F#4:1 D4+G4+B4:1 D4+F#4+A4:2.5"))
    vln = violins(dyn=[(0, .3), (2, .5), (5, .3)])
    vln.add(seq("r:1 A5:1 B5:1 A5:2.5"))
    cel = celesta(dyn=[(0, .5)])
    cel.add(seq(FLUTTER + " D6:1", start=3, transpose=12, vel=70))
    x = music(120, 5.5, [hp, gl, hn, vln, cel], rt60=1.8, wet=0.3, tail=2.0)
    return finish(x, lufs=-17.0, max_s=3.6)


def lantern() -> np.ndarray:
    """A lantern catches: a soft ignition, the moth flutter, then a glowing D major."""
    rng = np.random.default_rng(106)
    cel = celesta(dyn=[(0, .55)])
    cel.add(seq("r:1 " + FLUTTER + " E5:1 r:.5 D6:.75 A6:.25 B6:1 A6:2"))
    gl = glock(dyn=[(0, .45)])
    gl.add(seq("r:2.5 D6:.75 A6:.25 B6:1 A6:2", vel=60))
    hp = harp(dyn=[(0, .5)])
    hp.add(gliss(0.0, 1.0, pitch("D3"), pitch("A5"), {2, 4, 6, 8, 9, 11, 1}))
    ch = choir(program=52, dyn=[(0, .15), (1.5, .45), (3, .5), (6, .25)])
    ch.add(seq("E4+G#4+B4:2 F#4+A4+D5:1 G4+B4+D5:1 F#4+A4+D5:2.5"))
    vln = violins(dyn=[(0, .15), (2, .4), (6, .2)])
    vln.add(seq("B5:2 A5:4.5"))
    cb = basses(dyn=[(0, .3), (6, .2)])
    cb.add(seq("D2:6.5"))
    x = music(66, 6.5, [cel, gl, hp, ch, vln, cb], rt60=2.6, wet=0.4, tail=3.0)
    # The ignition: a breath of air that opens up, and light glinting.
    whoomph = sweep_band(rng.standard_normal(n_samples(0.7)), 180, 1600, q=0.9)
    whoomph *= env(0.7, 0.18, 0.5)
    glints = band(sparkles(3.0, rng, count=55, density_curve=1.6), 2000, None)
    place(x, stereo(0.5 * whoomph, 0.0, width_ms=0.6), 0.0)
    place(x, stereo(0.05 * glints, 0.2, width_ms=0.9), 0.15)
    return finish(x, lufs=-17.5, max_s=6.5)


def spell() -> np.ndarray:
    """Casting: a harp sweep, a choir breath and a cluster of glints."""
    rng = np.random.default_rng(107)
    hp = harp(dyn=[(0, .6)])
    hp.add(gliss(0.0, 0.75, pitch("D4"), pitch("E6"), {2, 4, 6, 8, 9, 11, 1}))
    cel = celesta(dyn=[(0, .6)])
    cel.add(seq("r:.75 E6+G#6+B6:1.5"))
    ch = choir(program=52, dyn=[(0, .2), (0.75, .5), (2.5, .2)])
    ch.add(seq("E4+G#4+B4+D5:2.5"))
    fl = flute(dyn=[(0, .4)])
    fl.add(seq(FLUTTER + " A5:1", start=0.75, transpose=12, vel=60))
    x = music(120, 2.75, [hp, cel, ch, fl], rt60=2.0, wet=0.38, tail=2.0)
    air = sweep_band(rng.standard_normal(n_samples(0.6)), 500, 4500, q=1.3) * env(0.6, 0.35, 0.3)
    glints = sparkles(1.4, rng, count=30, lo=3000, hi=9000, density_curve=0.7)
    place(x, stereo(0.4 * air, -0.1, width_ms=0.5), 0.0)
    place(x, stereo(0.06 * glints, 0.15, width_ms=0.9), 0.35)
    return finish(x, lufs=-18.0, max_s=2.8)


def pickup() -> np.ndarray:
    """A small reward: three rising notes of D major on a soft celesta over a harp fifth."""
    cel = celesta(dyn=[(0, .5)])
    cel.add(seq("A4:.25 D5:.25 F#5:.25 A5:1", vel=62))
    hp = harp(dyn=[(0, .5)])
    hp.add(seq("D4+A4:1.5", vel=65))
    x = music(150, 1.75, [cel, hp], rt60=1.4, wet=0.3, tail=1.2)
    return finish(x, lufs=-20.5, max_s=1.4)


def turn() -> np.ndarray:
    """A new turn: a gently rolled harp chord and one low celesta note, quiet and warm."""
    hp = harp(dyn=[(0, .45)])
    hp.add([Note(0.06 * i, 2.0, p) for i, p in
            enumerate([pitch(n) for n in ("D3", "A3", "D4", "F#4", "A4")])])
    cel = celesta(dyn=[(0, .35)])
    cel.add(seq("r:.25 D5:1.5", vel=55))
    x = music(100, 2.0, [hp, cel], rt60=1.6, wet=0.3, tail=1.5)
    return finish(x, lufs=-27.5, max_s=1.4)


def build() -> np.ndarray:
    """Construction: three soft mallet knocks on timber, then a plucked F major chord."""
    rng = np.random.default_rng(109)
    pz = pizz(dyn=[(0, .6)])
    pz.add(seq("F3+C4+A4:1", vel=80))
    hp = harp(dyn=[(0, .45)])
    hp.add(seq("r:.25 C5:.5 F5:1", vel=60))
    x = np.zeros((n_samples(2.4), 2))
    tune = music(110, 1.5, [pz, hp], rt60=1.4, wet=0.25, tail=1.2)
    place(x, tune, 0.6, gain=2.0)
    for i, (at, bright) in enumerate(((0.0, 1.0), (0.2, 1.05), (0.4, 0.95))):
        k = room(knock(rng, bright), rt60=0.35, wet=0.1, seed=20 + i)
        place(x, 2.2 * k, at)
    return finish(x, lufs=-32.5, max_s=2.0)


EFFECTS = {
    "step": step, "pickup": pickup, "turn": turn, "build": build, "lantern": lantern,
    "melee": melee, "arrow": arrow, "spell": spell, "defend": defend, "victory": victory,
    "defeat": defeat, "level": level, "tap": tap,
}
