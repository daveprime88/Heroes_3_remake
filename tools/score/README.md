# The Three Lanterns score

This folder holds the source for every music track and sound effect in `game/assets/audio/`. The music is written as text notation in Python, rendered with FluidSynth and the MIT-licensed MuseScore_General SoundFont, then mixed and mastered in Python. The foley effects are synthesised. All melodies and harmonies are original to this project. No reference soundtrack, melody, recording or game asset was sampled or copied.

## Assets

| File | Length | Character |
| --- | --- | --- |
| `title.ogg` | 107.0 s, loops | "Lanterns over Saltmere". D major, 72 bpm. Mist, the theme on flute, the full theme, a B minor fog section, then a fade back to the start. |
| `map.ogg` | 87.4 s, loops | "Roads in the Starry Fog". G major, 6/8. A walking tune on clarinet, an E minor fog section for oboe, then the tune on violins. |
| `town.ogg` | 97.7 s, loops | "Saltmere Hearth". F major, slow 3/4. Horn over a pizzicato waltz, a D minor duet for oboe and clarinet, then violins and flute. Mid-register, to leave room for interface sounds. |
| `battle.ogg` | 87.3 s, loops | "Storm at the Breakwater". D minor, 132 bpm. A 3+3+2 string ostinato, the motif in the minor on horns and trumpets, a heroic F major turn, a rising build and a full statement. |
| `beacon.ogg` | 80.5 s: a 22.0 s opening, then a 58.5 s loop | Ending, "The Beam Home". D major, 66 bpm. Fog on B minor, a choir and string swell onto the lantern chord as the beam opens, ship's bells answering across the water, and the motif on horn. Then the homecoming reprise loops. |
| `flotilla.ogg` | 80.5 s: a 22.0 s opening, then a 58.5 s loop | Ending, "A Hundred Little Lights". D major, 66 bpm. An open fifth in the dark, then the moth flutter on celesta, flute, glockenspiel and harp, rising and spreading, and a boat's song on clarinet. Then the homecoming reprise loops. |
| `victory.wav` | 8.0 s | Brass fanfare on the motif, ending on a held D major chord. |
| `defeat.wav` | 8.5 s | The motif falls in D minor on horn and settles on a low D. |
| `level.wav` | 3.6 s | Harp rise, the motif on glockenspiel, warm horn chord. |
| `lantern.wav` | 6.5 s | Ignition breath, the moth flutter on celesta, choir and strings glowing into D major. |
| `spell.wav` | 2.8 s | Harp sweep in D lydian, choir breath, celesta cluster and glints. |
| `pickup.wav` | 1.4 s | Three rising notes on a soft, mid-register celesta over a harp fifth. |
| `turn.wav` | 1.4 s | A rolled harp chord and one low celesta note. Quiet, because it repeats often. |
| `build.wav` | 2.0 s | Three soft knocks of a felt mallet on timber, then a plucked F major chord with harp. |
| `melee.wav` | 0.6 s | Crack, ringing steel and a dull body blow. Starts on the impact. |
| `arrow.wav` | 0.8 s | Bow-string release and the flight. It has no impact sound. |
| `defend.wav` | 0.5 s | A leather creak, then the padded shield settles against the arm. |
| `step.wav` | 0.3 s | One soft footfall on earth, with a brush of soil. |
| `tap.wav` | 0.2 s | A fingertip on felt, for buttons. Dull and short, with no ring. |

Each asset has a Godot `.import` file. The music imports with `loop=true`. The four scene tracks loop from `loop_offset=0.0`. The two endings loop from `loop_offset=21.977347`, the start of bar 7, so their openings play once. The effects import with `edit/loop_mode=1` (loop disabled) and Godot's default QOA compression.

## The endings

The player chooses one of two endings after the third lantern. Its track plays under the closing conversation, about 30 to 60 seconds, and then under the final painting for as long as the player stays. Each ending has its own six-bar opening, in `pieces/beacon.py` or `pieces/flotilla.py`. Both then play the same 16-bar homecoming reprise from `pieces/homecoming.py`, and only the reprise loops. The reprise is the lantern theme, shared between flute and cellos, with a dawn climax on violins and a celesta flutter that leads back to its start.

The opening and the loop are mixed separately, and `engine.join_opening` joins them. The loop's reverb tail folds onto bar 7. The opening's last 0.6 s crossfades into a copy of the loop's last 0.6 s. The first pass therefore reaches bar 7 through the same audio as every repeat, so the loop start sounds the same both times. This only works because each opening ends on D major, the chord that also ends the loop.

## The lantern motif

One motif ties the score together. In D major it is D A B, a rising fifth and then a sixth ("a light is lit"), followed by A G# A F# E. That second figure flutters through G sharp, the raised fourth of the key. The raised fourth gives the lydian colour that stands for the lantern moths. The full eight-bar theme is `LANTERN_THEME` in `pieces/common.py`.

| Where | How the motif appears |
| --- | --- |
| Title | The full theme on flute, then violins and horns. The flutter returns on celesta between phrases. |
| Map | Recast in 6/8 in G: G D E, then D C# D B. |
| Town | Recast as a waltz in F: F C D, then C B C A. |
| Battle | In D minor: D A B flat, then A G# A F E. Its heroic section plays the original theme in F major. The build section climbs through the motif's first three notes on each chord. |
| Endings | The beacon's bells ring D and then A, the motif's rising fifth, and its horn plays D A B. The flotilla's moths are the flutter, A G# A F# and D C# D B. The shared reprise plays the full theme in D, the first half on flute and the second half on cellos. |
| Effects | The victory fanfare rises through it, defeat sinks through it in the minor, and level, lantern, spell and pickup quote fragments. |

The `E/D`, `A/G` and `G/F` chords (a major chord one step above the bass) carry the same lydian colour in the harmony.

## Sources and licences

| Source | Licence | Use |
| --- | --- | --- |
| [MuseScore_General.sf2](https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/) version 0.2.0, SHA-256 `ee51d2c4b1525e70f19a45909c4fd7a2e26d91d115fa89dbf5a6bc413d8b9bf3` | MIT (FluidR3 and contributors) | All orchestral instruments. Its licence asks derivative works to keep the notices, so `game/assets/audio/CREDITS.md` repeats them for the game's credits. |
| FluidSynth 2.6.4 (conda-forge) | LGPL-2.1 | A rendering tool only. It is not distributed with the game. |
| Python libraries: NumPy, SciPy, python-soundfile with libsndfile 1.2.2, mido, pyloudnorm 0.2.0 | BSD, MIT, LGPL | Tools only. |

The soundfont and the toolchain stay outside the repository.

## Reproduce the audio

1. Build the private toolchain. It installs nothing system-wide.

   ```sh
   tools/score/setup_toolchain.sh
   ```

2. Render every asset into the game.

   ```sh
   PY=~/.local/share/three-lanterns-toolchain/audio/env/bin/python
   (cd tools/score && $PY -B render.py --out ../../game/assets/audio)
   ```

   To audition one asset, render it to another folder: `$PY -B render.py --out /tmp/audition battle step`. To print each music file's loop start in seconds, run `$PY -B render.py --loop-offsets`.

3. Import a copy in a scratch Godot project, check playback and copy the `.import` files back. The script reads each ending's `loop_offset` from `render.py --loop-offsets`. Set `PY` if the toolchain's Python is not at its default path.

   ```sh
   tools/score/godot/import_and_check.sh
   ```

4. Run the tests and print the measurements.

   ```sh
   (cd tools/score && $PY -B -m unittest discover -s . -p 'test_*.py')
   (cd tools/score && $PY -B analyse.py ../../game/assets/audio)
   ```

Use `python -B`, because this folder has no `.gitignore` entry for `__pycache__`. A render gives the same samples every time. The Ogg files still differ byte for byte between renders, because the encoder picks a random stream serial number.

## How the code fits together

| File | Purpose |
| --- | --- |
| `notation.py` | Melody text such as `D4:1.5 A4:.5 B4:2`, chord symbols and voice leading. It checks bar lengths. |
| `engine.py` | One MIDI file per part, rendered dry by FluidSynth. Then panning, filters, a synthetic hall reverb, loop folding, loudness normalisation and a look-ahead limiter. |
| `pieces/common.py` | The theme, orchestra seating and accompaniment patterns. |
| `pieces/title.py`, `map.py`, `town.py`, `battle.py` | The four scene tracks. Each docstring gives the form bar by bar. |
| `pieces/beacon.py`, `flotilla.py`, `homecoming.py` | The two endings: one opening each, and the reprise that both share. |
| `effects.py`, `synth.py` | The effects: orchestral stings and synthesised foley. |
| `analyse.py`, `harmony_report.py`, `test_audio.py` | Measurements, a list of non-chord tones for review, and the tests. |
| `godot/` | The isolated import and the headless playback check. |

Three techniques do most of the work against a mechanical sound. First, the sustained instruments use the soundfont's expressive presets (bank 17), where controller 2 shapes loudness and timbre while a note sounds. Phrase dynamics and a small swell on each long note drive that controller. Second, timing and velocity vary slightly, and the calm tracks slow a little at phrase ends. Third, each loop renders with its tail, and the tail is folded back onto the start, so releases and reverb carry over the loop point.

## Levels

The music is normalised to -18 LUFS (title), -18.5 (map), -19 (town), -17 (battle) and -18.5 (both endings). In each ending, the opening is quieter than the loop: -19.7 and -18.1 LUFS for the beacon, and -21.2 and -17.8 LUFS for the flotilla. Every true peak is at or below -1 dBTP.

Effects are set by role. The foley that repeats is soft filtered noise with no pitched body and a rounded attack of a few milliseconds: tap -36.3 LUFS, step -36.5, build -32.5 and defend -29.5. Turn is -27.5 LUFS and pickup -20.5. The occasional effects are louder: melee -25.3 LUFS with a -3.7 dBFS peak, and victory -15 LUFS. `finish()` in `effects.py` measures a file shorter than 0.45 s with a gating block of 90% of its length, as `analyse.py` does. In the game, `game/autoload/sound.gd` plays each effect 4.9 dB under its file and each sting 3.9 to 6.4 dB under. It plays step and turn at most four times a second and tap at most eight, and it varies the pitch and level of each repeat. Victory and defeat are WAV stings. The game must lower or stop the battle music while they play, because they are not mixed against it.

The scene tracks use Vorbis quality 0.6, about 160 kbps. The endings use quality 0.5, about 139 kbps, so the pair stays under 3 MiB (2.66 MiB). Quality 0.5 keeps the full band to 20 kHz. Its waveform signal-to-noise ratio against the master is 27 dB, 2 dB below quality 0.6.

## Verification and gaps

The tests check length, loop length against the score, clipping, true peak, loudness, the loop seam, dynamic range, effect start and end, import settings and instrument ranges. For the endings, they also check the seam at the loop start, the first pass into bar 7, each `loop_offset` against the score, and that each opening ends on the loop's last chord. The Godot script checks that each file imports, that music plays across its loop point with sound, that each ending wraps to its loop start, and that effects stop by themselves.

Nobody has listened to these files yet. The composer agent cannot hear audio and judged the result from the score, measurements and spectrograms. Listen on the phones before release, and check in particular:

- the balance of plucked and struck instruments (harp, celesta, pizzicato), set from measured stem loudness;
- whether `turn.wav` and `step.wav` stay pleasant after many repeats;
- the loudness of effects against music at the game's default volumes (music 0.7, effects 0.8);
- the ending openings on a phone speaker, in particular the beam swell in the beacon's bar 3 and the quiet first bar of the flotilla.
