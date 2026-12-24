"""Checks for the rendered audio, its Godot import settings and the score source.

Run with the toolchain's Python from the repository root:

    ~/.local/share/three-lanterns-toolchain/audio/env/bin/python -B -m unittest \
        discover -s tools/score -p 'test_*.py'

The audio tests read the files in game/assets/audio. They do not render
anything, so run render.py first after changing the score.
"""

from __future__ import annotations

import configparser
import importlib
import math
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np
import pyloudnorm
import soundfile as sf
from scipy import signal

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import acoustic  # noqa: E402
import analyse  # noqa: E402
import chamber  # noqa: E402
import engine  # noqa: E402
from notation import Chord, chord, chord_at, pitch, seq, voice  # noqa: E402
from render import EFFECTS, ENDINGS, MUSIC  # noqa: E402

AUDIO = HERE.parent.parent / "game" / "assets" / "audio"

# Playable ranges (lowest, highest) for each part name, as MIDI numbers. A
# note outside its range would sound strained or fake on the real instrument.
RANGES = {
    "violins": ("G3", "E7"), "violins2": ("G3", "C7"), "violas": ("C3", "E6"),
    "cellos": ("C2", "A5"), "basses": ("C1", "G3"), "low_strings": ("C1", "C4"),
    "waltz": ("C3", "C6"), "tremolo": ("G3", "E7"), "flute": ("C4", "C7"),
    "oboe": ("Bb3", "G6"), "clarinet": ("D3", "C7"), "bassoon": ("Bb1", "E5"),
    "horns": ("B1", "F5"), "trumpets": ("F#3", "D6"), "trombones": ("E2", "F5"),
    "harp": ("C1", "G7"), "celesta": ("C4", "C8"), "glock": ("G5", "C8"),
    "pizz": ("C1", "C7"), "timpani": ("D2", "A3"), "choir": ("E3", "A5"),
    "bells": ("C4", "F5"), "bells_far": ("C4", "F5"), "piccolo": ("D5", "C8"), "tuba": ("D1", "F4"),
}
# Short bowed notes for the upper strings, from the violas' low C to the violins.
RANGES["spiccato"] = ("C3", "C7")
# Unpitched parts that play on a melodic channel, so ``Part.drum`` is false.
UNPITCHED = {"bass_drum"}

# Every looping track: the ten scene tracks and the two endings.
LOOPS = MUSIC + ENDINGS

# The extra tracks of each mode. They share one level trim in
# game/autoload/sound.gd with the mode's first track.
FAMILIES = {
    "map": ["map_2", "map_3"],
    "town": ["town_2", "town_3"],
    "battle": ["battle_2", "battle_3"],
}


def read(name: str) -> tuple[np.ndarray, int]:
    x, sr = sf.read(AUDIO / name, dtype="float64", always_2d=True)
    return x, sr


def build(name: str) -> engine.Piece:
    return importlib.import_module(f"pieces.{name}").build()


def rms_db(y: np.ndarray) -> float:
    return 20 * math.log10(math.sqrt(float((y ** 2).mean())))


class AcousticMix(unittest.TestCase):

    def test_review_measures_the_repeat_even_before_godot_imports_an_ending(self):
        """Both exports and game files skip the opening so the review checks the join players hear."""
        with tempfile.TemporaryDirectory() as tmp:
            for name in ENDINGS:
                expected = engine.loop_start_frame(build(name))
                for folder in (Path(tmp), AUDIO):
                    self.assertEqual(analyse.loop_frame(folder / f"{name}.ogg", engine.SR), expected)

    def test_mix_uses_only_scored_parts_and_keeps_the_source_balance(self):
        """Every fader has a recorded part and mixing twice cannot accumulate level changes."""
        self.assertEqual(set(acoustic.TRIMS), set(LOOPS))
        for name in LOOPS:
            with self.subTest(name):
                piece = build(name)
                names = {p.name for p in piece.parts}
                self.assertLessEqual(set(acoustic.TRIMS[name]), names)
                self.assertLessEqual(set(acoustic.RIDES.get(name, {})), names)
                mixed = acoustic.balance(piece)
                self.assertEqual(piece, build(name))
                self.assertEqual(mixed, acoustic.balance(piece))

    def test_recorded_instruments_cover_the_score(self):
        """Each pitch has a recorded region so switching players cannot silently drop a note."""
        self.assertEqual(set(chamber.INSTRUMENTS), set(LOOPS))
        self.assertEqual(set(chamber.TRIMS), set(LOOPS))
        root = engine.TOOLCHAIN / "chamber"
        for name in LOOPS:
            piece = build(name)
            parts = {p.name for p in piece.parts}
            self.assertLessEqual(set(chamber.INSTRUMENTS[name]), parts)
            self.assertLessEqual(set(chamber.TRIMS[name]), parts)
            for part in piece.parts:
                instrument = chamber.instrument(name, part.name)
                if instrument:
                    with self.subTest(track=name, part=part.name, patch=instrument):
                        sfz = chamber.playback_path(root, instrument).read_text()
                        self.assertNotIn("lorand=", sfz)
                        # The Kawai patch comments out some regions and
                        # maps release noise separately from key strikes.
                        attacks = re.sub(r"//.*", "", sfz).split("trigger=release")[0]
                        keys = set()
                        for region in attacks.split("<region>")[1:]:
                            lo = int(re.search(r"^lokey=(\d+)", region, re.M)[1])
                            hi = int(re.search(r"^hikey=(\d+)", region, re.M)[1])
                            keys.update(range(lo, hi + 1))
                        self.assertLessEqual({n.p for n in part.notes}, keys)

    def test_sfizz_must_repeat_a_take_before_it_reaches_the_mix(self):
        """A one-off playback error cannot change a loop on the next build."""
        piece = build("map")
        part = next(p for p in piece.parts if p.name == "violins")
        reference = np.array([-1.0, 1.0])
        for sequence in ((1, 1), (1, 2, 1), (1, 2, 2), (1, 2, 3)):
            takes = iter(sequence)

            def player(command, **kwargs):
                output = Path(command[command.index("--wav") + 1])
                take = next(takes)
                sf.write(output, np.array([[take, -1]], dtype=np.int16), engine.SR)
                return subprocess.CompletedProcess(command, 0)

            with self.subTest(sequence=sequence), patch("chamber.subprocess.run", side_effect=player):
                if len(set(sequence)) == 3:
                    with self.assertRaisesRegex(RuntimeError, "map/violins"):
                        chamber.substitute(part, piece, reference)
                else:
                    result = chamber.substitute(part, piece, reference)
                    self.assertAlmostEqual(np.std(result), 1.0)
                self.assertEqual(list(takes), [])

    def test_stings_bypass_the_music_mix(self):
        """A sting can share the music's instruments without changing its level or release."""
        part = next(p for p in build("map").parts if p.name == "violins")
        sting = engine.Piece("sting", bpm=100, beats=4, parts=[part], loop=False)
        self.assertIsNone(chamber.instrument(sting.name, part.name))
        self.assertIs(acoustic.balance(sting), sting)
        samples = np.ones((engine.SR, 2))
        acoustic.phrase(samples, sting, part, engine.SR)
        np.testing.assert_array_equal(samples, 1.0)


class MusicFiles(unittest.TestCase):

    def test_each_track_lasts_at_least_a_minute_and_matches_its_score(self):
        """Each track lasts 60 s or more, and the decoded length equals the score's loop length.

        A Vorbis file that decodes to a different length than the score would
        shift the loop point and click or stutter on every repeat.
        """
        for name in LOOPS:
            with self.subTest(name):
                x, sr = read(f"{name}.ogg")
                piece = build(name)
                expected = int(round(piece.seconds(piece.beats) * engine.SR))
                self.assertEqual(sr, engine.SR)
                self.assertEqual(x.shape[1], 2)
                self.assertEqual(len(x), expected)
                self.assertGreaterEqual(len(x) / sr, 60.0)

    def test_tracks_keep_headroom_and_a_shared_loudness(self):
        """No track clips, every true peak is at or below -1 dBTP, and loudness is -20 to -16 LUFS.

        The shared loudness lets the game crossfade between tracks without a
        jump in level, and it leaves room for the effects on top.
        """
        for name in LOOPS:
            with self.subTest(name):
                x, _ = read(f"{name}.ogg")
                self.assertEqual(int((np.abs(x) >= 0.999).sum()), 0)
                self.assertLessEqual(engine.true_peak_db(x), -1.0)
                self.assertTrue(-20.0 <= engine.loudness(x) <= -16.0)

    def test_each_extra_track_matches_the_loudness_of_its_mode(self):
        """Each extra track of a mode is within 0.5 LUFS of the mode's first track.

        The game plays all tracks of a mode with one level trim, so a change
        of area or of lanterns must not change the music's level.
        """
        for first, extras in FAMILIES.items():
            x, _ = read(f"{first}.ogg")
            target = engine.loudness(x)
            for name in extras:
                with self.subTest(name):
                    y, _ = read(f"{name}.ogg")
                    self.assertLessEqual(abs(engine.loudness(y) - target), 0.5)

    def test_loop_seam_is_no_larger_than_an_ordinary_step(self):
        """The jump from the last sample to the loop start is smaller than a normal step in the music.

        The loop start is the first sample for the scene tracks, and the
        start of bar 7 for the endings. The test also requires the level
        0.4 s either side of the seam to match within 3 dB, so the loop
        point does not stand out.
        """
        for name in LOOPS:
            with self.subTest(name):
                x, sr = read(f"{name}.ogg")
                start = engine.loop_start_frame(build(name))
                steps = np.abs(np.diff(x, axis=0)).max(axis=1)
                jump = np.abs(x[start] - x[-1]).max()
                self.assertLess(jump, np.percentile(steps, 99.9))
                w = int(0.4 * sr)
                self.assertLess(abs(rms_db(x[start:start + w]) - rms_db(x[-w:])), 3.0)

    def test_ending_reaches_its_loop_start_as_a_repeat_does(self):
        """On the first pass, each ending arrives at its loop start through the same sound as a repeat.

        ``engine.join_opening`` crossfades the end of the opening into a copy
        of the loop's last 0.6 s, so the 10 ms before the loop start must
        match the file's last 10 ms. The difference must be at least 12 dB
        below the signal. Vorbis noise alone sits near -27 dB, and unrelated
        music gives a difference near 0 dB or above. The level 0.4 s before
        the loop start must also be within 3 dB of the level after it.
        """
        for name in ENDINGS:
            with self.subTest(name):
                x, sr = read(f"{name}.ogg")
                start = engine.loop_start_frame(build(name))
                n = int(0.01 * sr)
                self.assertLess(rms_db(x[start - n:start] - x[-n:]) - rms_db(x[-n:]), -12.0)
                w = int(0.4 * sr)
                self.assertLess(abs(rms_db(x[start - w:start]) - rms_db(x[start:start + w])), 3.0)

    def test_tracks_have_audible_dynamics(self):
        """Short-term loudness varies by at least 6 dB across each track, so no track is a flat drone."""
        for name in LOOPS:
            with self.subTest(name):
                x, sr = read(f"{name}.ogg")
                hop = 3 * sr
                levels = [engine.loudness(x[i:i + hop]) for i in range(0, len(x) - hop, hop)]
                self.assertGreaterEqual(max(levels) - min(levels), 6.0)


class EffectFiles(unittest.TestCase):

    LIMITS = {"tap": 0.2, "step": 0.3, "melee": 1.0, "arrow": 1.0, "defend": 0.6,
              "pickup": 1.5, "turn": 1.5, "build": 2.5, "spell": 3.0, "level": 4.0,
              "lantern": 7.0, "victory": 9.0, "defeat": 9.0}
    # The foley that repeats, and the seconds of each file that hold it. The
    # rest of build.wav is its plucked chord.
    FOLEY = {"tap": None, "step": None, "defend": None, "build": 0.55}

    def test_effects_are_short_16_bit_files_with_headroom(self):
        """Each effect is 16-bit PCM at 44.1 kHz, shorter than its limit, and peaks at or below -1 dBTP."""
        for name in EFFECTS:
            with self.subTest(name):
                info = sf.info(AUDIO / f"{name}.wav")
                self.assertEqual(info.subtype, "PCM_16")
                self.assertEqual(info.samplerate, engine.SR)
                self.assertLessEqual(info.duration, self.LIMITS[name])
                x, _ = read(f"{name}.wav")
                self.assertLessEqual(engine.true_peak_db(x), -1.0)

    def test_effects_start_at_once(self):
        """Each effect reaches -30 dB below its peak within 40 ms, so it lines up with the action on screen."""
        for name in EFFECTS:
            with self.subTest(name):
                x, sr = read(f"{name}.wav")
                level = np.abs(x).max(axis=1)
                first = int(np.argmax(level > level.max() * 10 ** (-30 / 20)))
                self.assertLess(first / sr, 0.04)

    def test_effects_end_in_silence(self):
        """The last 5 ms of each effect is quieter than -50 dBFS, so no effect ends with a click."""
        for name in EFFECTS:
            with self.subTest(name):
                x, sr = read(f"{name}.wav")
                self.assertLess(np.abs(x[-int(0.005 * sr):]).max(), 10 ** (-50 / 20))


    def foley(self, name: str) -> tuple[np.ndarray, int]:
        x, sr = read(f"{name}.wav")
        upto = self.FOLEY[name]
        return (x if upto is None else x[:int(upto * sr)]), sr

    def test_repeated_foley_has_no_pitched_ring(self):
        """In the foley that repeats, no partial from 60 Hz to 2.5 kHz stands 14 dB above its octave.

        A strong partial is the pitched "donk" of a struck block, which makes
        a sound that repeats all game long tiring. Felt, cloth, leather and
        earth have no such partial. The spectrum averages 1024-sample
        windows over the first 0.3 s, so the noise in a short sound does not
        read as a partial.
        """
        for name in self.FOLEY:
            with self.subTest(name):
                x, sr = self.foley(name)
                mono = x.mean(axis=1)[:int(0.3 * sr)]
                f, p = signal.welch(mono, sr, nperseg=1024)
                keep = (f > 60) & (f < 2500)
                f, p = f[keep], p[keep]
                i = int(p.argmax())
                octave = (f > f[i] / 2) & (f < f[i] * 2)
                self.assertLess(10 * math.log10(p[i] / np.median(p[octave])), 14.0)

    def test_frequent_foley_starts_softly_and_ends_soon(self):
        """Tap, step and build's knocks take 2 ms or more to rise from -40 to -6 dB below their peak.

        Tap and step also fall 40 dB below their peak within 150 ms, so a
        quick run of them never blurs into a roll.
        """
        for name in ("tap", "step", "build"):
            with self.subTest(name):
                x, sr = self.foley(name)
                level = np.abs(x).max(axis=1)
                top = level.max()
                rise = int(np.argmax(level > top * 10 ** (-6 / 20))) - \
                    int(np.argmax(level > top * 10 ** (-40 / 20)))
                self.assertGreaterEqual(rise / sr, 0.002)
        for name in ("tap", "step"):
            with self.subTest(name):
                x, sr = read(f"{name}.wav")
                w = int(0.005 * sr)
                power = np.convolve((x ** 2).mean(axis=1), np.ones(w) / w, mode="same")
                loud = np.nonzero(power > power.max() * 10 ** (-40 / 10))[0]
                self.assertLessEqual((loud[-1] - loud[0]) / sr, 0.15)

    def test_frequent_effects_stay_quiet(self):
        """Tap and step stay at or below -35 LUFS, and turn at or below -26 LUFS, as analyse.py measures them."""
        for name, most in (("tap", -35.0), ("step", -35.0), ("turn", -26.0)):
            with self.subTest(name):
                x, sr = read(f"{name}.wav")
                meter = pyloudnorm.Meter(sr, block_size=min(0.4, len(x) / sr * 0.9))
                self.assertLessEqual(meter.integrated_loudness(x), most)


class ImportSettings(unittest.TestCase):

    def parse(self, path: Path) -> configparser.ConfigParser:
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        cp.read(path)
        return cp

    def test_music_imports_loop_and_effects_do_not(self):
        """Every asset has a Godot .import file. Music loops from its loop start, and effects never loop.

        The scene tracks loop from 0 s. Each ending loops from the start of
        bar 7, and its ``loop_offset`` must match the score to 1 µs, or the
        repeat lands off the beat. The .import files come from
        tools/score/godot/import_and_check.sh, which imports a copy at the
        same res://assets/audio/ path.
        """
        for name in LOOPS:
            with self.subTest(name):
                cp = self.parse(AUDIO / f"{name}.ogg.import")
                self.assertEqual(cp["remap"]["importer"], '"oggvorbisstr"')
                self.assertEqual(cp["deps"]["source_file"], f'"res://assets/audio/{name}.ogg"')
                self.assertEqual(cp["params"]["loop"], "true")
                offset = engine.loop_start_frame(build(name)) / engine.SR
                self.assertAlmostEqual(float(cp["params"]["loop_offset"]), offset, delta=1e-6)
        for name in EFFECTS:
            with self.subTest(name):
                cp = self.parse(AUDIO / f"{name}.wav.import")
                self.assertEqual(cp["remap"]["importer"], '"wav"')
                self.assertEqual(cp["deps"]["source_file"], f'"res://assets/audio/{name}.wav"')
                self.assertEqual(cp["params"]["edit/loop_mode"], "1")


class Score(unittest.TestCase):

    def test_melody_text_checks_bar_lengths(self):
        """A bar that does not add up to the metre raises ValueError, which catches typing mistakes."""
        self.assertEqual(len(seq("D4:1 E4:1 F#4:2 |", bar=4)), 3)
        with self.assertRaises(ValueError):
            seq("D4:1 E4:1 F#4:1 |", bar=4)

    def test_pitch_names_use_c4_as_middle_c(self):
        """C4 is MIDI 60, and sharps and flats move by one semitone."""
        self.assertEqual(pitch("C4"), 60)
        self.assertEqual(pitch("F#4"), 66)
        self.assertEqual(pitch("Bb2"), 46)

    def test_voicing_uses_only_chord_tones(self):
        """A voiced chord contains only chord tones, inside the range, and includes the third."""
        c: Chord = chord("Gmaj7")
        v = voice(c, pitch("G3"), pitch("D5"), 3)
        self.assertTrue(all(p % 12 in c.pcs for p in v))
        self.assertTrue(all(pitch("G3") <= p <= pitch("D5") for p in v))
        self.assertIn(pitch("B0") % 12, {p % 12 for p in v})

    def test_every_part_stays_in_its_instrument_range(self):
        """Every note of every pitched music part lies in the playable range of its instrument.

        A pitched part without an entry in RANGES fails, so a new instrument
        cannot skip the check.
        """
        for name in LOOPS:
            piece = build(name)
            for part in piece.parts:
                if part.drum or part.name in UNPITCHED:
                    continue
                self.assertIn(part.name, RANGES, f"{name} has no range for {part.name}")
                lo, hi = (pitch(n) for n in RANGES[part.name])
                for n in part.notes:
                    with self.subTest(piece=name, part=part.name, beat=n.t):
                        self.assertTrue(lo <= n.p <= hi, f"MIDI {n.p} outside {RANGES[part.name]}")

    def test_each_ending_opens_once_then_loops_from_bar_7(self):
        """Each ending loops from bar 7, and its opening ends on the chord that ends the loop.

        ``engine.join_opening`` drops the opening's own reverb tail and lets
        the loop's folded tail ring under bar 7 instead. That tail is the
        loop's last chord, so it only fits if the opening ends on the same
        chord.
        """
        for name in ENDINGS:
            with self.subTest(name):
                piece = build(name)
                self.assertEqual(piece.loop_start, 6 * 4)
                last_of_opening = chord_at(piece.chords, piece.loop_start - 0.5)
                last_of_loop = chord_at(piece.chords, piece.beats - 0.5)
                self.assertEqual((last_of_opening.pcs, last_of_opening.bass),
                                 (last_of_loop.pcs, last_of_loop.bass))


if __name__ == "__main__":
    unittest.main()
