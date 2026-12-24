"""Render scored parts to audio with FluidSynth, then mix and master them.

Each part becomes its own MIDI file, and FluidSynth renders it dry with its
own reverb and chorus off. Python then pans, filters, mixes, adds a
synthetic concert-hall reverb and masters the result. Rendering each part
dry keeps every mixing decision in this file, where it can be reviewed.

The toolchain lives outside the repository. ``TOOLCHAIN`` defaults to
``~/.local/share/three-lanterns-toolchain/audio`` and holds ``env/`` (Python,
FluidSynth) and ``soundfont/MuseScore_General.sf2``. See ``README.md``.
"""

from __future__ import annotations

import concurrent.futures as futures
import hashlib
import math
import os
import random
import subprocess
import tempfile
from dataclasses import dataclass, field, replace
from pathlib import Path

import mido
import numpy as np
import pyloudnorm
import soundfile as sf
from scipy import ndimage, signal

import acoustic
from notation import Note

SR = 44100
TOOLCHAIN = Path(os.environ.get("LANTERN_AUDIO_TOOLCHAIN",
                                Path.home() / ".local/share/three-lanterns-toolchain/audio"))
SOUNDFONT = TOOLCHAIN / "soundfont" / "MuseScore_General.sf2"
FLUIDSYNTH = TOOLCHAIN / "env" / "bin" / "fluidsynth"
CACHE = TOOLCHAIN / "cache"

# MuseScore_General puts "expressive" variants of sustained bank 0 presets on
# bank 17. Their loudness and timbre follow CC2 while a note is held, which
# gives real crescendos. Note velocity then only shapes the attack.
EXPRESSIVE_BANK = 17


@dataclass
class Part:
    """One instrument line, rendered on its own MIDI channel."""
    name: str
    program: int
    bank: int = 0
    drum: bool = False
    pan: float = 0.0              # -1 is hard left, 1 is hard right
    gain_db: float = 0.0
    reverb: float = 0.3           # send level into the hall reverb
    expressive: bool = False      # use the bank 17 preset and drive CC2
    legato: float = 0.0           # beats of overlap into the following note
    swell: float = 0.0            # depth of the breath on each long note
    humanize: float = 0.006       # timing jitter, standard deviation in seconds
    vel: tuple[int, int] = (40, 110)  # velocity at dynamic level 0 and 1
    hp: float | None = None       # high-pass corner in Hz
    lp: float | None = None       # low-pass corner in Hz
    width: float = 1.0            # stereo width of the dry signal
    detune: float = 0.0           # cents, sent as a pitch-wheel offset at the start
    # Extra presets that play the same notes, as (program, gain in dB) or
    # (program, gain in dB, detune in cents). A solo cello preset under the
    # string-ensemble preset sounds like a section.
    layers: list[tuple] = field(default_factory=list)
    notes: list[Note] = field(default_factory=list)
    dyn: list[tuple[float, float]] = field(default_factory=lambda: [(0.0, 0.6)])

    def add(self, notes: list[Note]) -> "Part":
        self.notes.extend(notes)
        return self

    def level(self, t: float) -> float:
        """Dynamic level (0 silent to 1 loudest) at beat ``t``, linear between points."""
        pts = sorted(self.dyn)
        if t <= pts[0][0]:
            return pts[0][1]
        for (t0, l0), (t1, l1) in zip(pts, pts[1:]):
            if t0 <= t <= t1:
                return l0 if t1 == t0 else l0 + (l1 - l0) * (t - t0) / (t1 - t0)
        return pts[-1][1]


@dataclass
class Piece:
    name: str
    bpm: float
    beats: float                  # length of the musical content in beats
    parts: list[Part]
    loop: bool = True
    loop_start: float = 0.0       # beat where each repeat starts; the bars before it play once
    tail: float = 6.0             # seconds rendered after the end for releases and reverb
    rt60: float = 2.4             # reverb decay time in seconds
    wet: float = 0.32             # reverb return level
    lufs: float = -18.0           # integrated loudness target
    ceiling_db: float = -1.5      # sample-peak ceiling before the true-peak check
    seed: int = 7
    tempo: list[tuple[float, float]] | None = None  # optional (beat, bpm) changes
    chords: list = field(default_factory=list)       # the harmony, for the tests

    def tempo_map(self) -> list[tuple[float, float]]:
        return sorted(self.tempo or [(0.0, self.bpm)])

    def seconds(self, beat: float) -> float:
        """Convert a beat position to seconds with the tempo map."""
        secs, prev_b, prev_bpm = 0.0, 0.0, self.tempo_map()[0][1]
        for b, bpm in self.tempo_map()[1:]:
            if b >= beat:
                break
            secs += (b - prev_b) * 60.0 / prev_bpm
            prev_b, prev_bpm = b, bpm
        return secs + (beat - prev_b) * 60.0 / prev_bpm


# --- MIDI -------------------------------------------------------------------

TPB = 960


def _humanized(part: Part, piece: Piece) -> list[tuple[float, float, int, int]]:
    """Return (start, end, pitch, velocity) in beats after phrasing and jitter."""
    rng = random.Random(f"{piece.name}/{part.name}/{piece.seed}")
    beat_s = 60.0 / piece.bpm
    notes = sorted(part.notes, key=lambda n: (n.t, n.p))
    out = []
    for i, n in enumerate(notes):
        lvl = part.level(n.t)
        lo, hi = part.vel
        # Note.v scales the part's dynamic level: 80 is neutral.
        v = (lo + (hi - lo) * lvl) * n.v / 80 + (14 if n.accent else 0) - (14 if n.soft else 0)
        v += rng.gauss(0, 3)
        jitter = rng.gauss(0, part.humanize) / beat_s if part.humanize else 0.0
        start = max(0.0, n.t + jitter) if n.t > 0 else 0.0
        end = n.t + n.d
        # Legato: run into the next note of a single line so the samples overlap.
        if part.legato or n.tie:
            nxt = [m for m in notes[i + 1:i + 6] if abs(m.t - end) < 1e-6 and m.p != n.p]
            if nxt:
                end += max(part.legato, 0.06 if n.tie else 0.0)
        out.append([start, end, n.p, int(max(1, min(127, round(v))))])
    # A repeated pitch must release before it sounds again, or the synth cuts it.
    by_pitch: dict[int, list] = {}
    for ev in out:
        by_pitch.setdefault(ev[2], []).append(ev)
    for evs in by_pitch.values():
        evs.sort()
        for a, b in zip(evs, evs[1:]):
            if a[1] > b[0] - 0.01:
                a[1] = max(a[0] + 0.02, b[0] - 0.01)
    return [tuple(e) for e in out]


def _cc_curve(part: Part, piece: Piece, events, end_beat: float) -> list[tuple[float, int]]:
    """Sample the dynamic curve into controller values every sixteenth note."""
    long_notes = [(s, e) for s, e, _, _ in events if e - s >= 1.5] if part.swell else []
    pts = []
    t = 0.0
    while t <= end_beat:
        lvl = part.level(t)
        for s, e in long_notes:
            if s <= t < e:
                phase = (t - s) / (e - s)
                lvl *= 1.0 + part.swell * math.sin(math.pi * min(1.0, phase * 1.15))
                break
        pts.append((t, int(max(1, min(127, round(1 + 126 * min(1.0, lvl)))))))
        t += 0.25
    out, last = [], None
    for t, v in pts:
        if v != last:
            out.append((t, v))
            last = v
    return out


def write_midi(part: Part, piece: Piece, path: Path) -> None:
    mid = mido.MidiFile(ticks_per_beat=TPB)
    tr = mido.MidiTrack()
    mid.tracks.append(tr)
    ch = 9 if part.drum else 0
    evs: list[tuple[int, int, mido.Message]] = []

    def at(beat: float, order: int, msg) -> None:
        evs.append((int(round(beat * TPB)), order, msg))

    for b, bpm in piece.tempo_map():
        at(b, 0, mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm)))
    bank = EXPRESSIVE_BANK if part.expressive else part.bank
    if not part.drum:
        at(0, 1, mido.Message("control_change", channel=ch, control=0, value=bank))
    at(0, 2, mido.Message("program_change", channel=ch, program=part.program))
    at(0, 3, mido.Message("control_change", channel=ch, control=7, value=100))
    at(0, 3, mido.Message("control_change", channel=ch, control=10,
                          value=int(round(64 + 63 * max(-1.0, min(1.0, part.pan))))))
    if part.detune:
        # FluidSynth bends 2 semitones (200 cents) at full pitch-wheel travel.
        bend = int(round(part.detune / 200.0 * 8192))
        at(0, 3, mido.Message("pitchwheel", channel=ch, pitch=max(-8192, min(8191, bend))))
    notes = _humanized(part, piece)
    end_beat = max((e for _, e, _, _ in notes), default=0.0)
    cc_num = 2 if part.expressive else 11
    for b, v in _cc_curve(part, piece, notes, end_beat + 1):
        at(b, 4, mido.Message("control_change", channel=ch, control=cc_num, value=v))
    for s, e, p, v in notes:
        at(s, 6, mido.Message("note_on", channel=ch, note=p, velocity=v))
        at(e, 5, mido.Message("note_off", channel=ch, note=p, velocity=0))
    # An inert controller after the tail keeps FluidSynth rendering the releases.
    tail_beats = piece.tail * piece.tempo_map()[-1][1] / 60.0
    at(piece.beats + tail_beats, 7, mido.Message("control_change", channel=ch, control=110, value=0))
    evs.sort(key=lambda e: (e[0], e[1]))
    now = 0
    for tick, _, msg in evs:
        tr.append(msg.copy(time=tick - now))
        now = tick
    mid.save(path)


def render_part(part: Part, piece: Piece) -> np.ndarray:
    """Render one part dry to a stereo float array, with its layers mixed in."""
    audio = _render_preset(part, piece)
    for program, gain_db, *cents in part.layers:
        layer = replace(part, program=program, layers=[], detune=cents[0] if cents else 0.0)
        layer = _render_preset(layer, piece) * db(gain_db)
        n = max(len(audio), len(layer))
        audio = np.pad(audio, ((0, n - len(audio)), (0, 0))) + np.pad(layer, ((0, n - len(layer)), (0, 0)))
    return audio


def _render_preset(part: Part, piece: Piece) -> np.ndarray:
    """Render one preset of a part dry, with an on-disk cache."""
    CACHE.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        mid = Path(tmp) / "part.mid"
        write_midi(part, piece, mid)
        key = hashlib.sha256(mid.read_bytes() + str(SR).encode()).hexdigest()[:24]
        out = CACHE / f"{key}.wav"
        if not out.exists():
            subprocess.run([str(FLUIDSYNTH), "-ni", "-q", "-R", "0", "-C", "0",
                            "-r", str(SR), "-g", "0.5", "-O", "float", "-T", "wav",
                            "-o", "synth.polyphony=1024", "-F", str(out),
                            str(SOUNDFONT), str(mid)], check=True,
                           stdout=subprocess.DEVNULL)
    audio, sr = sf.read(out, dtype="float64", always_2d=True)
    assert sr == SR
    return audio


# --- Mixing -----------------------------------------------------------------

def db(x: float) -> float:
    return 10 ** (x / 20.0)


def filt(x: np.ndarray, kind: str, freq: float, order: int = 2) -> np.ndarray:
    sos = signal.butter(order, freq, btype=kind, fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def hall_ir(rt60: float, seed: int = 3, predelay: float = 0.018) -> np.ndarray:
    """Build a hall impulse response from decaying noise bands.

    The four columns are independent responses for left to left, right to
    right, right to left and left to right, which keeps the tail wide.

    Low bands decay slower than high bands, as in a wooden hall. Sparse early
    reflections in the first 80 ms give the sense of a room before the tail.
    """
    rng = np.random.default_rng(seed)
    n = int(SR * rt60 * 1.4)
    t = np.arange(n) / SR
    ir = np.zeros((n, 4))
    bands = [("lowpass", 300, 1.25), ("bandpass", (300, 1500), 1.0),
             ("bandpass", (1500, 5000), 0.75), ("highpass", 5000, 0.45)]
    for kind, f, k in bands:
        noise = rng.standard_normal((n, 4))
        sos = signal.butter(2, f, btype=kind, fs=SR, output="sos")
        band = signal.sosfilt(sos, noise, axis=0)
        ir += band * np.exp(-6.91 * t / (rt60 * k))[:, None]
    ir *= np.clip(t / 0.06, 0, 1)[:, None] ** 1.5      # late tail builds up
    for _ in range(18):                                 # early reflections
        d = rng.uniform(0.006, 0.08)
        for ch in range(4):
            i = int((d + rng.uniform(0.0, 0.007)) * SR)
            ir[i, ch] += rng.uniform(0.3, 1.0) * (1 - d * 8) * 6
    ir = filt(ir, "lowpass", 9000)
    ir = np.concatenate([np.zeros((int(predelay * SR), 4)), ir])
    return ir / np.sqrt((ir ** 2).sum(axis=0, keepdims=True))


def stereo_reverb(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    left = signal.oaconvolve(x[:, 0], ir[:, 0]) + 0.35 * signal.oaconvolve(x[:, 1], ir[:, 2])
    right = signal.oaconvolve(x[:, 1], ir[:, 1]) + 0.35 * signal.oaconvolve(x[:, 0], ir[:, 3])
    return np.stack([left, right], axis=1)[: len(x)] / 1.35


def mix(piece: Piece, workers: int = 6) -> tuple[np.ndarray, dict[str, np.ndarray]]:
    """Render every part, mix them and return (stereo mix, dry stems)."""
    piece = acoustic.balance(piece)
    with futures.ThreadPoolExecutor(workers) as pool:
        stems = list(pool.map(lambda p: render_part(p, piece), piece.parts))
    n = max(len(s) for s in stems)
    dry = np.zeros((n, 2))
    send = np.zeros((n, 2))
    named = {}
    for part, x in zip(piece.parts, stems):
        x = np.pad(x, ((0, n - len(x)), (0, 0)))
        if part.hp:
            x = filt(x, "highpass", part.hp)
        if part.lp:
            x = filt(x, "lowpass", part.lp)
        if part.width != 1.0:
            mid, side = (x[:, 0] + x[:, 1]) / 2, (x[:, 0] - x[:, 1]) / 2 * part.width
            x = np.stack([mid + side, mid - side], axis=1)
        x *= db(part.gain_db)
        acoustic.phrase(x, piece, part, SR)
        named[part.name] = x
        dry += x
        send += x * part.reverb
    wet = stereo_reverb(send, hall_ir(piece.rt60, seed=piece.seed))
    return dry + piece.wet * wet, named


# --- Mastering --------------------------------------------------------------

def fold_loop(x: np.ndarray, loop_len: int, loop_start: int = 0) -> np.ndarray:
    """Add everything past the loop end back onto the loop start.

    Releases and reverb from the last bar then sound under the first bar of
    the repeat, so the loop repeats without a gap or a cut-off tail. The
    samples before ``loop_start`` play once and receive nothing.
    """
    out = x[:loop_len].copy()
    period = loop_len - loop_start
    rest = x[loop_len:]
    while len(rest):
        k = min(len(rest), period)
        out[loop_start:loop_start + k] += rest[:k]
        rest = rest[k:]
    return out


def limit(x: np.ndarray, ceiling_db: float, wrap: bool, window_s: float = 0.03) -> np.ndarray:
    """Look-ahead peak limiter. With ``wrap`` the gain curve treats the file as a loop."""
    ceiling = db(ceiling_db)
    peak = np.abs(x).max(axis=1)
    need = np.minimum(1.0, ceiling / np.maximum(peak, 1e-9))
    if need.min() >= 1.0:
        return x
    w = max(3, int(window_s * SR))
    mode = "wrap" if wrap else "nearest"
    g = ndimage.minimum_filter1d(need, size=2 * w + 1, mode=mode)
    g = ndimage.uniform_filter1d(g, size=w, mode=mode)
    return x * np.minimum(g, need)[:, None]


def true_peak_db(x: np.ndarray) -> float:
    up = signal.resample_poly(x, 4, 1, axis=0)
    return 20 * math.log10(max(np.abs(up).max(), 1e-12))


def loudness(x: np.ndarray) -> float:
    return pyloudnorm.Meter(SR).integrated_loudness(x)


def master(x: np.ndarray, lufs: float, ceiling_db: float, wrap: bool) -> np.ndarray:
    """Normalise loudness, limit peaks and keep the true peak at or below -1 dBTP."""
    x = x * db(lufs - loudness(x))
    x = limit(x, ceiling_db, wrap)
    tp = true_peak_db(x)
    if tp > -1.0:
        x *= db(-1.0 - tp - 0.05)
    return x


def loop_start_frame(piece: Piece) -> int:
    """The sample where a looping player jumps back to. Godot calls it ``loop_offset``."""
    return int(round(piece.seconds(piece.loop_start) * SR))


def join_opening(piece: Piece, xfade_s: float = 0.6) -> np.ndarray:
    """Render a piece whose opening plays once before a loop.

    A looping player reaches the loop start from two places: from the end
    of the opening on the first pass, and from the loop end on every repeat.
    Both pass through the same samples, so the notes before the loop start
    and the notes from it on are mixed separately. The loop gets its own
    tail folded onto its start. The opening's last ``xfade_s`` seconds
    crossfade into a copy of the loop's last ``xfade_s`` seconds, so the
    first pass arrives at the loop start exactly as a repeat does. The
    opening's own tail is dropped, and the loop's folded tail stands in for
    it, so the opening must end on the same chord as the loop.
    """
    def only(keep) -> np.ndarray:
        parts = [replace(p, notes=[n for n in p.notes if keep(n.t)]) for p in piece.parts]
        return mix(replace(piece, parts=parts))[0]

    start = loop_start_frame(piece)
    end = int(round(piece.seconds(piece.beats) * SR))
    opening = only(lambda t: t < piece.loop_start)
    loop = only(lambda t: t >= piece.loop_start)
    out = fold_loop(loop, end, start)
    out[:start] += opening[:start]
    w = int(xfade_s * SR)
    r = np.linspace(0.0, 1.0, w)[:, None] * (math.pi / 2)
    out[start - w:start] += opening[start - w:start] * (np.cos(r) - 1) + out[end - w:end] * np.sin(r)
    return out


def render_piece(piece: Piece) -> np.ndarray:
    if piece.loop and piece.loop_start:
        return master(join_opening(piece), piece.lufs, piece.ceiling_db, wrap=False)
    full, _ = mix(piece)
    if piece.loop:
        loop_len = int(round(piece.seconds(piece.beats) * SR))
        full = fold_loop(full, loop_len)
    else:
        nz = np.nonzero(np.abs(full).max(axis=1) > db(-75))[0]
        full = full[: (nz[-1] + 1 if len(nz) else len(full))]
        fade = min(len(full), int(0.05 * SR))
        full[-fade:] *= np.linspace(1, 0, fade)[:, None]
    return master(full, piece.lufs, piece.ceiling_db, wrap=piece.loop)


def write_ogg(x: np.ndarray, path: Path, quality: float = 0.6) -> None:
    # libsndfile maps compression 0..1 onto Vorbis quality 1..0. It crashed
    # when given a whole track in one call, so write it in small blocks.
    y = np.ascontiguousarray(x, dtype=np.float32)
    with sf.SoundFile(path, "w", SR, y.shape[1], format="OGG", subtype="VORBIS",
                      compression_level=1.0 - quality) as f:
        for i in range(0, len(y), 4096):
            f.write(y[i:i + 4096])


def write_wav(x: np.ndarray, path: Path, seed: int = 0) -> None:
    """Write 16-bit PCM with triangular dither."""
    rng = np.random.default_rng(seed)
    d = (rng.random(x.shape) - rng.random(x.shape)) / 32768.0
    y = np.clip(x + d, -1.0, 32767 / 32768)
    sf.write(path, y, SR, subtype="PCM_16")
