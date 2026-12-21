# The Three Lanterns score

This folder holds the source for every music track and sound effect in `game/assets/audio/`. The music is written as text notation in Python, rendered with FluidSynth and the MIT-licensed MuseScore_General SoundFont, then mixed and mastered in Python. The foley effects are synthesised. All melodies and harmonies are original to this project. No reference soundtrack, melody, recording or game asset was sampled or copied.

## Assets

| File | Length | Character |
| --- | --- | --- |
| `title.ogg` | 107.0 s, loops | "Lanterns over Saltmere". D major, 72 bpm. Mist, the theme on flute, the full theme, a B minor fog section, then a fade back to the start. |
| `map.ogg` | 87.4 s, loops | "Roads in the Starry Fog". G major, 6/8. A walking tune on clarinet, an E minor fog section for oboe, then the tune on violins. |
| `town.ogg` | 97.7 s, loops | "Saltmere Hearth". F major, slow 3/4. Horn over a pizzicato waltz, a D minor duet for oboe and clarinet, then violins and flute. Mid-register, to leave room for interface sounds. |
| `battle.ogg` | 87.3 s, loops | "Storm at the Breakwater". D minor, 132 bpm. A 3+3+2 string ostinato, the motif in the minor on horns and trumpets, a heroic F major turn, a rising build and a full statement. |
| `victory.wav` | 8.0 s | Brass fanfare on the motif, ending on a held D major chord. |
| `defeat.wav` | 8.5 s | The motif falls in D minor on horn and settles on a low D. |
| `level.wav` | 3.6 s | Harp rise, the motif on glockenspiel, warm horn chord. |
| `lantern.wav` | 6.5 s | Ignition breath, the moth flutter on celesta, choir and strings glowing into D major. |
| `spell.wav` | 2.8 s | Harp sweep in D lydian, choir breath, celesta cluster and glints. |
| `pickup.wav` | 1.4 s | Three rising celesta notes and a glint. |
| `turn.wav` | 1.8 s | A rolled harp chord and one celesta note. Quiet, because it repeats often. |
| `build.wav` | 2.0 s | Three mallet knocks on timber, then a plucked F major chord. |
| `melee.wav` | 0.6 s | Crack, ringing steel and a body thump. Starts on the impact. |
| `arrow.wav` | 0.8 s | Bow-string release and the flight. It has no impact sound. |
| `defend.wav` | 0.7 s | Leather rustle, then a wooden shield thunk with an iron boss. |
| `step.wav` | 0.3 s | A soft heel and toe on packed earth. |
| `tap.wav` | 0.2 s | A small wooden tick for buttons. |

Each asset has a Godot `.import` file. The music imports with `loop=true` and `loop_offset=0.0`. The effects import with `edit/loop_mode=1` (loop disabled) and Godot's default QOA compression.

## The lantern motif

One motif ties the score together. In D major it is D A B, a rising fifth and then a sixth ("a light is lit"), followed by A G# A F# E. That second figure flutters through G sharp, the raised fourth of the key. The raised fourth gives the lydian colour that stands for the lantern moths. The full eight-bar theme is `LANTERN_THEME` in `pieces/common.py`.

| Where | How the motif appears |
| --- | --- |
| Title | The full theme on flute, then violins and horns. The flutter returns on celesta between phrases. |
| Map | Recast in 6/8 in G: G D E, then D C# D B. |
| Town | Recast as a waltz in F: F C D, then C B C A. |
| Battle | In D minor: D A B flat, then A G# A F E. Its heroic section plays the original theme in F major. The build section climbs through the motif's first three notes on each chord. |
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

   To audition one asset, render it to another folder: `$PY -B render.py --out /tmp/audition battle step`.

3. Import a copy in a scratch Godot project, check playback and copy the `.import` files back.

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
| `pieces/title.py`, `map.py`, `town.py`, `battle.py` | The four tracks. Each docstring gives the form bar by bar. |
| `effects.py`, `synth.py` | The effects: orchestral stings and synthesised foley. |
| `analyse.py`, `harmony_report.py`, `test_audio.py` | Measurements, a list of non-chord tones for review, and the tests. |
| `godot/` | The isolated import and the headless playback check. |

Three techniques do most of the work against a mechanical sound. First, the sustained instruments use the soundfont's expressive presets (bank 17), where controller 2 shapes loudness and timbre while a note sounds. Phrase dynamics and a small swell on each long note drive that controller. Second, timing and velocity vary slightly, and the calm tracks slow a little at phrase ends. Third, each loop renders with its tail, and the tail is folded back onto the start, so releases and reverb carry over the loop point.

## Levels

The music is normalised to -18 LUFS (title), -18.5 (map), -19 (town) and -17 (battle). Every true peak is at or below -1 dBTP. Effects are set by role: frequent sounds peak low (tap -12 dBFS, step -11, turn -9) and occasional ones higher (melee -3, victory -15 LUFS). Victory and defeat are WAV stings. The game must lower or stop the battle music while they play, because they are not mixed against it.

## Verification and gaps

The tests check length, loop length against the score, clipping, true peak, loudness, the loop seam, dynamic range, effect start and end, import settings and instrument ranges. The Godot script checks that each file imports, that music plays across its loop point with sound, and that effects stop by themselves.

Nobody has listened to these files yet. The composer agent cannot hear audio and judged the result from the score, measurements and spectrograms. Listen on the phones before release, and check in particular:

- the balance of plucked and struck instruments (harp, celesta, pizzicato), set from measured stem loudness;
- whether `turn.wav` and `step.wav` stay pleasant after many repeats;
- the loudness of effects against music at the game's default volumes (music 0.7, effects 0.8).
