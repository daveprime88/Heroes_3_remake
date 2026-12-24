# The Three Lanterns score

This folder holds the source for every music track and sound effect in `game/assets/audio/`. The score uses text notation in Python. sfizz plays the recorded instruments. FluidSynth supplies a level reference, the remaining parts and the stings. The foley effects are synthesised. All melodies and harmonies are original to this project. No reference soundtrack, melody, recording or game asset was sampled or copied.

## Assets

The table describes the written parts. The [recorded ensemble](#recorded-ensemble) uses different instruments for some lines. For example, the flute plays the first violin melody in `map`.

| File | Length | Character |
| --- | --- | --- |
| `title.ogg` | 107.0 s, loops | "Lanterns over Saltmere". D major, 72 bpm, full orchestra. Mist, the theme on flute, a build as cellos and horns take it over, the full theme for the whole orchestra with trumpets and timpani, a B minor fog section, then a fade back to the start. |
| `map.ogg` | 87.4 s, loops | "Roads in the Starry Fog". G major, 6/8, strings, woodwinds and horns. The violin introduces the tune over a plucked bass and harp. Clarinet joins the second phrase. Viola and oboe share the E minor passage. The arc stays gentle, because this track plays longest. |
| `map_2.ogg` | 94.5 s, loops | "Millwheel and Marsh". C major, 6/8, 84 bpm, led by strings. A wide walking tune on violins over cellos that roll in eighth notes, an answer phrase on both violin sections with a viola counter-line, an A minor marsh section with the tune on cellos and violas, then the walking tune on the violins and violas in octaves with horns. |
| `map_3.ogg` | 96.3 s, loops | "The Tide Road Home". D major, 6/8, 90 bpm, led by strings. Waves of eighth notes that rise and fall over two bars, the tide theme on second violins and violas, then on first violins, a B minor open-water tune on cellos and violas, and the theme on violins in octaves with horns. |
| `town.ogg` | 97.7 s, loops | "Saltmere Hearth". F major, slow 3/4, strings, woodwinds and horns. A violin turn over harp, a waltz for violin and cello, a D minor duet for oboe and clarinet and the return of the waltz with a flute descant. Mid-register, to leave room for interface sounds. |
| `town_2.ogg` | 85.9 s, loops | "The Market Wakes". F major, a quicker 3/4 at 126 bpm, strings, woodwinds and horns. Pizzicato and short bowed chords play the waltz together. The market tune on the first violins, then on both violin sections in thirds over a cello counter-line, a broad B flat tune for the cellos and violas in unison that the violins and clarinet then take an octave up, and a full return of the market tune. |
| `town_3.ogg` | 94.5 s, loops | "Every Window Lit". F major, a broad 3/4 at 84 bpm, the full string section with woodwinds and horns. The tune on the cellos and violas in unison, its second phrase on the first violins over a cello counter-line, a build where the motif passes between the low strings and the violins, a climax for both violin sections over violas, cellos, horns and basses, and a plagal close. |
| `battle.ogg` | 87.3 s, loops | "Storm at the Breakwater". D minor, 132 bpm, full orchestra. A 3+3+2 string ostinato, the motif in the minor on horns and trumpets, the violins and woodwinds in octaves, a heroic F major turn, a rising build and a tutti with piccolo, brass, cymbals and snare. |
| `battle_2.ogg` | 89.6 s, loops | "Skirmish in the Glade". D dorian, 150 bpm, strings with light woodwinds, horns and trumpets. Running eighths in the strings, the tune on the first violins, then on cellos and violas, an F major clearing for both violin sections, motif calls passed from the violins down to the cellos, and a tutti on both violin sections. Quick and light. |
| `battle_3.ogg` | 91.0 s, loops | "Lanterns in the Square". D minor, 116 bpm, strings with woodwinds, brass and percussion. A galloping figure in the low strings on a D pedal, sixteenth pairs above it, the tune on cellos, then on violas and second violins, a build of snapped motif figures, and a tutti of all the strings in three octaves. Tense and low until the tutti. |
| `beacon.ogg` | 80.5 s: a 22.0 s opening, then a 58.5 s loop | Ending, "The Beam Home". D major, 66 bpm. Fog on B minor, a swell of choir, tremolo strings, horns and soft trombones onto the lantern chord as the beam opens, ship's bells answering across the water, and the motif on horns and bassoon. Then the homecoming reprise loops. |
| `flotilla.ogg` | 80.5 s: a 22.0 s opening, then a 58.5 s loop | Ending, "A Hundred Little Lights". D major, 66 bpm. An open fifth in the dark, then the moth flutter on celesta, flute, oboe, glockenspiel, harp and tremolo violins, rising and spreading, and a boat's song on clarinet over soft horns. Then the homecoming reprise loops. |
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

Each asset has a Godot `.import` file. The music imports with `loop=true`. The title track and the nine map, town and battle tracks loop from `loop_offset=0.0`. The two endings loop from `loop_offset=21.977347`, the start of bar 7, so their openings play once. The effects import with `edit/loop_mode=1` (loop disabled) and Godot's default QOA compression.

## The town tracks

Each town visit picks a different track from the last visit. All three are in F major and 3/4 and start their tunes with the motif as F C D. The flutter returns as C B C A in `town_2` and as D C B C A over a G/F chord in `town_3`. They are mastered to the same -19 LUFS, so one level trim fits all three.

In `town_2`, plucked chords lead the dance. In `town_3`, the cello leads over harp arpeggios. A few held notes in the last bar of each track last past the end of the score. The loop folding then sounds them on into bar 1, which does not start them again, so the level stays even across the loop point.

## The endings

The player chooses one of two endings after the third lantern. Its track plays under the closing conversation, about 30 to 60 seconds, and then under the final painting for as long as the player stays. Each ending has its own six-bar opening, in `pieces/beacon.py` or `pieces/flotilla.py`. Both then play the same 16-bar homecoming reprise from `pieces/homecoming.py`, and only the reprise loops. The reprise is the lantern theme, shared between the flute and the cellos and horns. It builds to a dawn tutti for the whole orchestra, then thins out, and a celesta flutter leads back to its start.

The opening and the loop are mixed separately, and `engine.join_opening` joins them. The loop's reverb tail folds onto bar 7. The opening's last 0.6 s crossfades into a copy of the loop's last 0.6 s. The first pass therefore reaches bar 7 through the same audio as every repeat, so the loop start sounds the same both times. This only works because each opening ends on D major, the chord that also ends the loop.

## The map tracks

The game shuffles all three tracks. When the hero crosses into a new area, the two tracks crossfade over 2.5 s at equal power. A map or town track that comes back after a town visit or a battle plays on from where it stopped, so the player does not hear its opening again and again. All three tracks are in 6/8 and use the lantern motif, so they sound like one family. Each is normalised to -18.5 LUFS, so one level trim in `game/autoload/sound.gd` fits all three.

| Track | Setting that inspired the track | Character |
| --- | --- | --- |
| `map.ogg` | The first area, around Saltmere and the market road. | G major, 99 bpm. The tune passes between clarinet, violins and oboe. |
| `map_2.ogg` | The mill country and the marsh, in the middle of the adventure. | C major, 84 bpm. Slower and wider, over rolling cellos. The strings carry every tune. |
| `map_3.ogg` | The tide road and the harbour, when the last lantern is near. | D major, the key of the title and the endings, 90 bpm. A slow sea swell. The strings carry every tune. |

In `map_2` and `map_3`, the clarinet supports the low melody. Both tracks reserve the harp for the sweep before the fullest section.

## The battle tracks

Ordinary battles shuffle the three tracks. `Sound.LANTERN_BATTLE_TRACKS` fixes `battle_3` at the market and mill lanterns and `battle` at the breakwater.

The three tracks share the battle key and metre: D minor, or D dorian for the glade, in 4/4. Each one plays the lantern motif. The glade uses the motif as first written, D A B, so its major sixth sounds alert and not grim. The square uses the minor form, D A B flat, in a dotted rhythm, and adds E flat over a D pedal for tension. Each track is mastered to -17 LUFS, like the storm, so one level trim in `sound.gd` fits all three.

In both new tracks the string sections carry the tune in every section. Woodwinds double the strings under the tune or play a one-beat flutter, and the horns hold chords under the strings. Neither track uses harp, celesta or glockenspiel. The kit is low-passed at 6 kHz, which keeps the snare and cymbals soft on a phone speaker.

## The lantern motif

One motif ties the score together. In D major it is D A B, a rising fifth and then a sixth ("a light is lit"), followed by A G# A F# E. That second figure flutters through G sharp, the raised fourth of the key. The raised fourth gives the lydian colour that stands for the lantern moths. The full eight-bar theme is `LANTERN_THEME` in `pieces/common.py`.

| Where | How the motif appears |
| --- | --- |
| Title | The first half of the theme on flute, the second half on cellos and horns, then the full theme on violins, flute and oboe, with horns and trumpets on the motif. The flutter returns on celesta between phrases. |
| Map | Recast in 6/8 in G: G D E, then D C# D B. |
| Map, mill and marsh | In C as a walking tune: C G A, then G F# G E. The marsh section is in A minor: A E F, then E D# E C. |
| Map, tide road | In D in long notes: D A B, then A G# A F#. The horns call the rise D A B at the start and the end. |
| Town | Recast as a waltz in F: F C D, then C B C A. |
| Battle | In D minor: D A B flat, then A G# A F E. Its heroic section plays the original theme in F major. The build section climbs through the motif's first three notes on each chord. |
| Battle 2 and 3 | The glade plays D A B over D minor (D dorian), then A G# A F E, and its F major clearing flutters through B natural, the raised fourth of F. Its build calls the motif head on each rising chord. The square plays D A B flat in a dotted rhythm, then answers a fourth higher with G D E flat. |
| Endings | The beacon's bells ring D and then A, the motif's rising fifth, and its horns and bassoon play D A B. The flotilla's moths are the flutter, A G# A F# and D C# D B. The shared reprise plays the full theme in D, the first half on flute and the second half on cellos and horns, and its dawn tutti plays the motif in long notes. |
| Effects | The victory fanfare rises through it, defeat sinks through it in the minor, and level, lantern, spell and pickup quote fragments. |

The `E/D`, `A/G` and `G/F` chords (a major chord one step above the bass) carry the same lydian colour in the harmony.

## Sources and licences

| Source | Licence | Use |
| --- | --- | --- |
| [MuseScore_General.sf2](https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/) version 0.2.0, SHA-256 `ee51d2c4b1525e70f19a45909c4fd7a2e26d91d115fa89dbf5a6bc413d8b9bf3` | MIT (FluidR3 and contributors) | Stings, percussion, bells, choir, piccolo and reference levels. See `game/assets/audio/CREDITS.md` for the notices. |
| [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE/tree/6dd651d55dde97fd4028699be9d4481f26917891) by Versilian Studios | [CC0 1.0](https://github.com/sgossner/VSCO-2-CE/blob/6dd651d55dde97fd4028699be9d4481f26917891/LICENSE) | Bowed and plucked strings, orchestral harp, woodwinds and brass. |
| [Versilian Community Sample Library](https://github.com/sgossner/VCSL/tree/dfcf4a4918771eee884b96ad4493de82ef84daf6) | [CC0 1.0](https://github.com/sgossner/VCSL/blob/dfcf4a4918771eee884b96ad4493de82ef84daf6/README.md) | Folk harp and Kawai grand piano. |
| [sfizz 1.2.3](https://github.com/sfztools/sfizz/releases/tag/1.2.3) | BSD-2-Clause | Offline SFZ player. |
| FluidSynth 2.6.4 (conda-forge) | LGPL-2.1 | A rendering tool only. It is not distributed with the game. |
| Python libraries: NumPy, SciPy, python-soundfile with libsndfile 1.2.2, mido, pyloudnorm 0.2.0 | BSD, MIT, LGPL | Tools only. |

The libraries and tools stay outside the repository. The game ships only the mixed recordings and the credits.

## Reproduce the audio

On macOS the setup script downloads the Intel build of `sfizz_render` 1.2.3. Apple Silicon needs Rosetta for that executable. On other systems, put `sfizz_render` 1.2.3 on `PATH`. On any system, export `SFIZZ_RENDER` with an absolute executable path to use another installation.

1. Build the private toolchain. It installs nothing system-wide.

   ```sh
   tools/score/setup_toolchain.sh
   ```

   Setup checks the macOS archive and the Git blob IDs of the 23 SFZ patches and 937 WAV files. It keeps them in `$LANTERN_AUDIO_TOOLCHAIN/chamber` alongside the two licence sources. The first run needs about 1.4 GB for these libraries. The paths default to `~/.local/share/three-lanterns-toolchain/audio`.

2. Render every asset into the game.

   ```sh
   PY=~/.local/share/three-lanterns-toolchain/audio/env/bin/python
   (cd tools/score && $PY -B render.py --out ../../game/assets/audio)
   ```

   To update the music and leave every effect and sting untouched, use this selection from the repository root.

   ```sh
   "$PY" -B tools/score/render.py --out game/assets/audio map map_2 map_3 town town_2 town_3 battle battle_2 battle_3 title beacon flotilla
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

Use `python -B`, because this folder has no `.gitignore` entry for `__pycache__`. The renderer requires two matching WAV files from sfizz for each part. If three attempts give three different files, it stops and names the part. The Ogg files still differ byte for byte between renders, because the encoder picks a random stream serial number.

## How the code fits together

| File | Purpose |
| --- | --- |
| `notation.py` | Melody text such as `D4:1.5 A4:.5 B4:2`, chord symbols and voice leading. It checks bar lengths. |
| `engine.py` | One MIDI file per part, rendered dry by FluidSynth, with optional extra presets layered on the same notes and an optional detune in cents. Then panning, filters, a synthetic hall reverb, loop folding, loudness normalisation and a look-ahead limiter. |
| `fetch_samples.py` | Pinned library revisions, downloads, integrity checks and alternating takes. |
| `chamber.py` | Instrument assignments, sfizz playback and level matching against the original dry parts. |
| `acoustic.py` | Music faders, solo and section balance, attack and release envelopes and room decay. |
| `pieces/common.py` | The theme, orchestra seating, the string section layers and accompaniment patterns. |
| `pieces/title.py`, `map.py`, `town.py`, `battle.py` | The first track of each scene. Each docstring gives the form bar by bar. |
| `pieces/map_2.py`, `map_3.py` | The map tracks for the mill and marsh and for the tide road. Each docstring gives the form bar by bar. |
| `pieces/town_2.py`, `town_3.py` | The town's second and third tracks. `town_2.py` also holds the helpers `thirds` and `tie_over`, which `town_3.py` uses. |
| `pieces/battle_2.py`, `battle_3.py` | The other two battle tracks. Each docstring gives the form bar by bar. |
| `pieces/beacon.py`, `flotilla.py`, `homecoming.py` | The two endings: one opening each, and the reprise that both share. |
| `effects.py`, `synth.py` | The effects: orchestral stings and synthesised foley. |
| `analyse.py`, `harmony_report.py`, `test_audio.py` | Measurements, a list of non-chord tones for review, and the tests. |
| `godot/` | The isolated import and the headless playback check. |

## Recorded ensemble

Each SFZ instrument plays the existing part with its original pitches, velocities and tempo changes. The names in `pieces/` identify the written parts. `chamber.DEFAULTS` selects the usual instrument and `chamber.INSTRUMENTS` overrides it for each track.

| Track | What plays |
| --- | --- |
| `map` | Flute on the tune, solo violin on the high replies, piano, folk harp and plucked cello and bass. |
| `map_2` | Solo violin over rolling folk harp, piano and plucked bass. |
| `map_3` | Folk harp on the waves, with viola, piano and flute. |
| `town` | Solo violin and folk harp over plucked viola and bass. |
| `town_2` | Flute and solo violin over plucked viola and orchestral harp. |
| `town_3` | Cello over piano and folk harp. |
| `battle` | Short cello and viola strokes, horn, bassoon and a larger string section at the climax. |
| `battle_2` | Flute over quick viola strokes and plucked violins. |
| `battle_3` | Short cello strokes on the gallop, with bowed viola, reeds and brass. |
| `title` | Piano, folk harp and orchestral harp behind the flute, with brass at the climax. |
| `beacon`, `flotilla` | Folk harp and piano under the winds and strings. The openings retain their bells and celesta. |

`engine.render_part()` measures the original dry part, including its string layers. `chamber.substitute()` matches the standard deviation of the replacement recording to that reference and applies the instrument trim in dB. Only the replacement reaches the mix. Parts without an assignment retain the original audio. The stings bypass the entire substitution.

The bass, viola and violin pizzicato patches each have two takes. Setup keeps the downloaded files intact and writes sibling `.alternate.sfz` patches that play the takes in sequence. This keeps repeated attacks distinct without choosing a different performance at random on each build.

`acoustic.TRIMS` sets each track's offsets in dB. `RIDES` sets gain at specific bars and interpolates the amplitude between them. Bar numbers start at 1. The maps and waltzes use three quarter notes per bar. All other tracks use four. The ending faders use the full score, so bar 7 starts the repeat.

`acoustic.phrase()` tapers the recorded sound before the next bow stroke or breath. Simultaneous notes share a gain curve. Short strokes on the low and middle strings decay faster. The room decay lasts 56% of the score's hall time, about 1.0 to 1.5 seconds. Loop folding carries the tail across the join.

The folk harp keeps its recorded decay. `LOOP_BALANCE` adjusts the level over the bars around the repeat, before the last releases fold onto the first downbeat.

## Levels

The music is normalised to -18 LUFS (title), -18.5 (map), -19 (town), -17 (battle) and -18.5 (both endings). The beacon opening measures -21.0 LUFS and its loop measures -17.8 LUFS. The flotilla opening measures -22.8 LUFS and its loop measures -17.7 LUFS. Every true peak is at or below -1 dBTP.

The map tracks for the mill and marsh and for the tide road are also normalised to -18.5 LUFS. Their integrated loudness is within 0.1 LUFS of `map.ogg`, and a test keeps it within 0.5 LUFS.

Effects are set by role. The foley that repeats is soft filtered noise with no pitched body and a rounded attack of a few milliseconds: tap -36.3 LUFS, step -36.5, build -32.5 and defend -29.5. Turn is -27.5 LUFS and pickup -20.5. The occasional effects are louder: melee -25.3 LUFS with a -3.7 dBFS peak, and victory -15 LUFS. `finish()` in `effects.py` measures a file shorter than 0.45 s with a gating block of 90% of its length, as `analyse.py` does. In the game, `game/autoload/sound.gd` plays each effect 4.9 dB under its file and each sting 3.9 to 6.4 dB under. It plays step and turn at most four times a second and tap at most eight, and it varies the pitch and level of each repeat. Victory and defeat are WAV stings. The game must lower or stop the battle music while they play, because they are not mixed against it.

The scene tracks use Vorbis quality 0.6. The endings use quality 0.5 to keep the pair under 3 MiB. Together the two endings take about 2.94 MiB.

## Verification and gaps

The tests check length, loop length against the score, clipping, true peak, loudness, the loop seam, dynamic range, effect start and end, import settings and instrument ranges. For the endings, they also check the seam at the loop start, the first pass into bar 7, each `loop_offset` against the score, and that each opening ends on the loop's last chord. The Godot script checks that each file imports, that music plays across its loop point with sound, that each ending wraps to its loop start, and that effects stop by themselves.

For a phone check, listen for the harp under the flute on the road and the rolling harp under the clarinet in the marsh. Check the short bow strokes in the glade and the first few seconds of each town visit. In the endings, compare the entry into bar 7 with the next repeat. `analyse.py` uses the Godot loop offset when available and the score for an ending before import.
