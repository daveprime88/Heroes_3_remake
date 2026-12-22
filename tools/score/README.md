# The Three Lanterns score

This folder holds the source for every music track and sound effect in `game/assets/audio/`. The music is written as text notation in Python, rendered with FluidSynth and the MIT-licensed MuseScore_General SoundFont, then mixed and mastered in Python. The foley effects are synthesised. All melodies and harmonies are original to this project. No reference soundtrack, melody, recording or game asset was sampled or copied.

## Assets

| File | Length | Character |
| --- | --- | --- |
| `title.ogg` | 107.0 s, loops | "Lanterns over Saltmere". D major, 72 bpm, full orchestra. Mist, the theme on flute, a build as cellos and horns take it over, the full theme for the whole orchestra with trumpets and timpani, a B minor fog section, then a fade back to the start. |
| `map.ogg` | 87.4 s, loops | "Roads in the Starry Fog". G major, 6/8, strings, woodwinds and horns. A walking tune on clarinet, the tune on violins over a cello counter-line, an E minor fog section for oboe, then the tune on violins and clarinet with a flute descant and horns. The arc stays gentle, because this track plays longest. |
| `map_2.ogg` | 94.5 s, loops | "Millwheel and Marsh". C major, 6/8, 84 bpm, led by strings. A wide walking tune on violins over cellos that roll in eighth notes, an answer phrase on both violin sections with a viola counter-line, an A minor marsh section with the tune on cellos and violas, then the walking tune on the violins and violas in octaves with horns. |
| `map_3.ogg` | 96.3 s, loops | "The Tide Road Home". D major, 6/8, 90 bpm, led by strings. Waves of eighth notes that rise and fall over two bars, the tide theme on second violins and violas, then on first violins, a B minor open-water tune on cellos and violas, and the theme on violins in octaves with horns. |
| `town.ogg` | 97.7 s, loops | "Saltmere Hearth". F major, slow 3/4, strings, woodwinds and horns. Horn over a pizzicato waltz, the tune on cellos and violas, a D minor duet for oboe and clarinet that the strings take over, then the tune on violins with a flute descant and a horn counter-line. Mid-register, to leave room for interface sounds. |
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

The town has three tracks, and the day chooses one. `town.ogg` plays on days 1, 4 and 7, `town_2.ogg` on days 2 and 5, and `town_3.ogg` on days 3 and 6. A game lasts about seven days, so each track gets two or three days. All three are in F major and 3/4 and start their tunes with the motif as F C D. The flutter returns as C B C A in `town_2` and as D C B C A over a G/F chord in `town_3`. They are mastered to the same -19 LUFS, so one level trim fits all three. The two new tracks import with `loop=true` and `loop_offset=0.0`, like the other scene tracks.

In both new tracks the strings carry the tune from start to end. The woodwinds and horns double the strings, fill the harmony or answer for one or two beats at the ends of phrases, and the harp only plays one sweep in `town_2` and soft arpeggios and one sweep in `town_3`. The first violins use a solo layer 4 dB quieter than `SECTION_LAYERS` and a low-pass at 5 kHz, which keeps the top soft on a phone speaker. A few held notes in the last bar of each track last past the end of the score. The loop folding then sounds them on into bar 1, which does not start them again, so the level stays even across the loop point.

## The endings

The player chooses one of two endings after the third lantern. Its track plays under the closing conversation, about 30 to 60 seconds, and then under the final painting for as long as the player stays. Each ending has its own six-bar opening, in `pieces/beacon.py` or `pieces/flotilla.py`. Both then play the same 16-bar homecoming reprise from `pieces/homecoming.py`, and only the reprise loops. The reprise is the lantern theme, shared between the flute and the cellos and horns. It builds to a dawn tutti for the whole orchestra, then thins out, and a celesta flutter leads back to its start.

The opening and the loop are mixed separately, and `engine.join_opening` joins them. The loop's reverb tail folds onto bar 7. The opening's last 0.6 s crossfades into a copy of the loop's last 0.6 s. The first pass therefore reaches bar 7 through the same audio as every repeat, so the loop start sounds the same both times. This only works because each opening ends on D major, the chord that also ends the loop.

## The map tracks

Each map track belongs to one part of the map, and the game's music code chooses the track for the area that the hero is in. When the hero crosses into a new area, the two tracks crossfade over 2.5 s at equal power. A map or town track that comes back after a town visit or a battle plays on from where it stopped, so the player does not hear its opening again and again. All three tracks are in 6/8 and use the lantern motif, so they sound like one family. Each is normalised to -18.5 LUFS, so one level trim in `game/autoload/sound.gd` fits all three. Like the other scene tracks, both new tracks loop from `loop_offset=0.0`.

| Track | Where it plays | Character |
| --- | --- | --- |
| `map.ogg` | The first area, around Saltmere and the market road. | G major, 99 bpm. The tune passes between clarinet, violins and oboe. |
| `map_2.ogg` | The mill country and the marsh, in the middle of the adventure. | C major, 84 bpm. Slower and wider, over rolling cellos. The strings carry every tune. |
| `map_3.ogg` | The tide road and the harbour, when the last lantern is near. | D major, the key of the title and the endings, 90 bpm. A slow sea swell. The strings carry every tune. |

In the two new tracks, woodwinds and horns only double the strings or answer for one or two bars. Neither track uses celesta, glockenspiel or pizzicato, and the harp plays only the sweep before the fullest section. The violins, the violas and the cello part that carries tunes have a low-pass filter at 5 to 5.5 kHz, and the solo violin layer under the first violins is 3 dB quieter than in the other tracks. Both changes keep the top of the spectrum soft on a phone speaker.

## The battle tracks

The battle music follows the battlefield, which `game/ui/battle_screen.gd` chooses from the fight. `battle.ogg`, "Storm at the Breakwater", plays on the shore: the breakwater lantern and the squall in the harbour. `battle_2.ogg` plays in the forest glade, where the first and easiest fight happens, and on the meadows: the bridge sentries, the drakes on the mill road, the dusk moths and the mill lantern. `battle_3.ogg` plays in the market square, at the market lantern.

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
| [MuseScore_General.sf2](https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/) version 0.2.0, SHA-256 `ee51d2c4b1525e70f19a45909c4fd7a2e26d91d115fa89dbf5a6bc413d8b9bf3` | MIT (FluidR3 and contributors) | All orchestral instruments. Its licence asks derivative works to keep the notices, so `game/assets/audio/CREDITS.md` repeats them for the game's credits. |
| FluidSynth 2.6.4 (conda-forge) | LGPL-2.1 | A rendering tool only. It is not distributed with the game. |
| Python libraries: NumPy, SciPy, python-soundfile with libsndfile 1.2.2, mido, pyloudnorm 0.2.0 | BSD, MIT, LGPL | Tools only. |

The soundfont and the toolchain stay outside the repository.

The music uses no other soundfont. The larger MuseScore_General_HQ has its own samples for each string section, but the official download folder above does not offer it. The Sonatina Symphonic Orchestra SF2 on the same MuseScore mirror uses the retired Creative Commons Sampling Plus 1.0 licence, which does not clearly allow rendered audio in a game, and it has no expressive presets.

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
| `engine.py` | One MIDI file per part, rendered dry by FluidSynth, with optional extra presets layered on the same notes and an optional detune in cents. Then panning, filters, a synthetic hall reverb, loop folding, loudness normalisation and a look-ahead limiter. |
| `pieces/common.py` | The theme, orchestra seating, the string section layers and accompaniment patterns. |
| `pieces/title.py`, `map.py`, `town.py`, `battle.py` | The first track of each scene. Each docstring gives the form bar by bar. |
| `pieces/map_2.py`, `map_3.py` | The map tracks for the mill and marsh and for the tide road. Each docstring gives the form bar by bar. |
| `pieces/town_2.py`, `town_3.py` | The town's second and third tracks. `town_2.py` also holds the helpers `thirds` and `tie_over`, which `town_3.py` uses. |
| `pieces/battle_2.py`, `battle_3.py` | The other two battle tracks. Each docstring gives the form bar by bar. |
| `pieces/beacon.py`, `flotilla.py`, `homecoming.py` | The two endings: one opening each, and the reprise that both share. |
| `effects.py`, `synth.py` | The effects: orchestral stings and synthesised foley. |
| `analyse.py`, `harmony_report.py`, `test_audio.py` | Measurements, a list of non-chord tones for review, and the tests. |
| `godot/` | The isolated import and the headless playback check. |

## The orchestra

Each track is written for a symphony orchestra in sections, not for a soloist over an accompaniment. Each one follows the same arc: a quiet statement, a build, a tutti statement of its theme and a release that leads into the loop point. The melody passes between sections, woodwinds double the strings, and the horns carry the warm middle. Trumpets, trombones and tuba join the title, the battle and the dawn of the endings. Timpani rolls, suspended-cymbal swells and harp sweeps mark the turns into each climax. The map and the town keep their arcs gentle and use percussion only at those turns.

The string sections use the soundfont's ensemble presets. `orchestra()` in `pieces/common.py` layers a quieter solo preset under each sustained section, so the cellos and basses sound like sections and the violins and violas get their own colour. The fast, slow and tremolo string presets (48, 49 and 44) all play the same 34 samples. Two parts on those samples in unison would comb-filter, because a small time offset between two copies of one recording notches the spectrum. `orchestra()` therefore detunes those parts 5 to 15 cents from each other (`SECTION_DETUNE`, and the third value in `SECTION_LAYERS`), so the notches move and no notch stays in place. The cellos or the bassoon double the bass line an octave above the basses where the harmony depends on it, because a phone speaker reproduces little below about 200 Hz. The accompaniment leaves the tenor register (about 200 to 500 Hz) to a melody that sits there.

Three techniques do most of the work against a mechanical sound. First, the sustained instruments use the soundfont's expressive presets (bank 17), where controller 2 shapes loudness and timbre while a note sounds. Phrase dynamics and a small swell on each long note drive that controller. Second, timing and velocity vary slightly, and the calm tracks slow a little at phrase ends. Third, each loop renders with its tail, and the tail is folded back onto the start, so releases and reverb carry over the loop point.

## Levels

The music is normalised to -18 LUFS (title), -18.5 (map), -19 (town), -17 (battle) and -18.5 (both endings). In each ending, the opening is quieter than the loop: -20.5 and -17.9 LUFS for the beacon, and -22.4 and -17.6 LUFS for the flotilla. Every true peak is at or below -1 dBTP.

The map tracks for the mill and marsh and for the tide road are also normalised to -18.5 LUFS. Their integrated loudness is within 0.1 LUFS of `map.ogg`, and a test keeps it within 0.5 LUFS.

Effects are set by role. The foley that repeats is soft filtered noise with no pitched body and a rounded attack of a few milliseconds: tap -36.3 LUFS, step -36.5, build -32.5 and defend -29.5. Turn is -27.5 LUFS and pickup -20.5. The occasional effects are louder: melee -25.3 LUFS with a -3.7 dBFS peak, and victory -15 LUFS. `finish()` in `effects.py` measures a file shorter than 0.45 s with a gating block of 90% of its length, as `analyse.py` does. In the game, `game/autoload/sound.gd` plays each effect 4.9 dB under its file and each sting 3.9 to 6.4 dB under. It plays step and turn at most four times a second and tap at most eight, and it varies the pitch and level of each repeat. Victory and defeat are WAV stings. The game must lower or stop the battle music while they play, because they are not mixed against it.

The scene tracks use Vorbis quality 0.6, about 160 kbps. The endings use quality 0.5, about 139 kbps, so the pair stays under 3 MiB (2.68 MiB). Quality 0.5 keeps the full band to 20 kHz. Its waveform signal-to-noise ratio against the master is 27 dB, 2 dB below quality 0.6.

## Verification and gaps

The tests check length, loop length against the score, clipping, true peak, loudness, the loop seam, dynamic range, effect start and end, import settings and instrument ranges. For the endings, they also check the seam at the loop start, the first pass into bar 7, each `loop_offset` against the score, and that each opening ends on the loop's last chord. The Godot script checks that each file imports, that music plays across its loop point with sound, that each ending wraps to its loop start, and that effects stop by themselves.

Nobody has listened to these files yet. The composer agents cannot hear audio and judged the result from the score, measurements and spectrograms. Listen on the phones before release, and check in particular:

- the balance of plucked and struck instruments (harp, celesta, pizzicato), set from measured stem loudness;
- the section layers under the strings, and whether the solo violin layer adds edge or harshness;
- the detuned unisons between string sections, and whether 5 to 15 cents sounds like a section or like a slow wobble;
- the piccolo in the battle tutti, which doubles the flute in unison and may add nothing;
- the short bowed strings that drive `battle_2.ogg` and `battle_3.ogg`, which use the same "fast strings" samples on every note and may sound mechanical;
- the brass in the tutti of the title, the battle and the endings' dawn, and whether the map stays easy to hear after many loops;
- the low-mid range where a melody sits in the tenor register: the town's bars 13-20 (cellos and violas) and the title's bars 9-12 (cellos and horns);
- whether `turn.wav` and `step.wav` stay pleasant after many repeats;
- the loudness of effects against music at the game's default volumes (music 0.7, effects 0.8);
- the ending openings on a phone speaker, in particular the beam swell in the beacon's bar 3 and the quiet first bar of the flotilla;
- in `map_2.ogg`, whether the rolling cellos stay clear under the tune or blur, and whether the C major chord that holds over the loop point sounds natural;
- in `map_3.ogg`, whether the waves sound like a sea swell or like busy arpeggios, and whether the cellos in their high register (bars 21-28) sound strained;
- the pizzicato and the short bowed chords together in `town_2`, and whether `town_3`'s 84 bpm feels broad or slow.
