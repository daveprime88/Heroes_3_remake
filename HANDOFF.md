# The Three Lanterns | Campaign handoff

The Three Lanterns is an original, offline fantasy adventure for Christmas 2026. Restore Saltmere with one hero and a companion. The first release targets Android phones in landscape. Finish this story before adding more maps.

## Resume here

**23 December 2026, Brisbane.** Version 0.4.0 (Android version code 5) is on `agent/three-lanterns-build`. The release files were built from `aae224f`. The backup branch `backup/11-version-0.4.0` preserves that game with this handoff. `backup/08-orchestral-score-and-fixes` preserves version 0.3.1. Claude took over coordination from Codex on 22 December. Version 0.4.0 answers David's feedback of 22 December: pictures in the town, a change of day, unit thumbnails, a reach outline on the map, a three-page opening and nine music tracks where there were three. The next milestone is David's playtest of 0.4.0 on a real phone and his verdict on the six new tracks.

**23 December, second round.** David saw 0.4.0 and gave new decisions, listed under "Decisions from David". Work on version 0.5.0 started from `5c8c350` and is listed under "Work in progress". The build branch and all backup branches are pushed to `origin`.

**24 December.** Version 0.5.0 (Android version code 6) is finished on the build branch. The game's last commit is `6879354`, and `backup/12-version-0.5.0` preserves it with this handoff. Version 0.5.0 answers David's decisions of 23 December and the 18 changes that Astra 6.3 ranked. Two emulator playtests followed: the first gave 22 findings, of which 18 are fixed, and the retest said "Yes, I would give version 0.5.0 to a beginner tomorrow." `game/tests/run.sh` passed 578 tests at `6879354`. The signed APK from that commit passed all 14 checks, and its SHA-256 starts `aebd2198`. `build/release/` holds `The-Three-Lanterns-0.5.0.apk`, the install guide and a ZIP of both. See "Version 0.5.0" in [the playtest record](docs/PLAYTEST.md). The next milestone is David's playtest of 0.5.0 on a real phone, and his verdict on the reworked tracks in `build/feedback/Music-0.5.html`. No agent is running.

**24 December, second round.** David played 0.5.0 on a real phone, the first run on a real phone. He likes it and asked for the changes listed under "Decisions from David" with the date 24 December. Work on version 0.6.0 started from `248a7cd` and is listed under "Work in progress". Version 0.5.0 stays the release until 0.6.0 passes its tests and a playtest.

**24 December, third round.** Version 0.6.0 (Android version code 7) is finished on the build branch. The game's last commit is `604c570`, and `backup/13-version-0.6.0` preserves it with this handoff. Version 0.6.0 answers David's two messages of 24 December: three materials with guarded sites and nine finds, full-screen Buildings, Troops and Hero tabs and a full-screen spellbook with only the Steward tab at half screen, a garrison strip on every tab, lower power use, the recorded-ensemble music, and one level sting per level-up. `game/tests/run.sh` passed 735 tests at `604c570`. The signed APK from that commit passed all 14 checks, and its SHA-256 starts `1afc2d04`. An emulator playtest of an interim package gave eight findings. Six are fixed. The black screen after a return from Home got a safeguard that did not remove it on the emulator, and the damaged 0.5.0 save is not a task. A retest of the final package said "Yes, I would give this package to a beginner tomorrow." `build/release/` holds `The-Three-Lanterns-0.6.0.apk`, the install guide and a ZIP of both. See "Version 0.6.0" in [the playtest record](docs/PLAYTEST.md). The next milestone is David's playtest of 0.6.0 on the Galaxy A55, with the checks listed under "For David on the Galaxy A55" below. No agent is running.

**24 December, fourth round.** David accepted the game: "This is excellent. I can't fault you. This has gone really well." He is happy with the music, and he said: "It's been running on my phone for about 15-20 minutes with no problems." He did not name the version or the phone. The coordinator reads this as version 0.6.0 on the Galaxy A55, because he wrote it in answer to the 0.6.0 install files. He asked for documentation and for a log of how the game was made, as a guide for future games. [README.md](README.md) introduces the game and its section "How this was made" links this handoff. [The journey](docs/JOURNEY.md) is the log and the guide: David's taste decisions with quotations, how each was built, the lessons, and what a second game can reuse. The game code has not changed since `604c570`. No agent is running, and no work is owed. The next step is David's choice: the open questions below, or a new game.

1. Run `git status -sb` and `git log -6 --oneline --decorate`. Preserve anyone else's uncommitted work.
2. Check which work below still has an active owner before editing.
3. Run the available game tests and play the last working build before adding features.
4. Update this section with the last verified build, open defects and next action after each milestone.

### Plan and progress

| Stage | Status | Evidence or next step |
| --- | --- | --- |
| 1. Reference review | Complete | The [offline comparison viewer](tools/reference.html) passed checks for 16 images and 19 video bookmarks. See the capture index below. |
| 2. Campaign design | Agreed direction | David confirmed the device, story, controls and rules below. The title, character names and encounters are working designs. |
| 3. Game rules | Playable | All 735 tests passed at `604c570`, version 0.6.0. At `6879354`, version 0.5.0, 578 tests passed. At `aae224f`, version 0.4.0, 427 tests passed. Run `game/tests/run.sh` from the repository root. Four reviewers read the first round of 0.4.0 work and three more read the second round. Each confirmed defect is fixed with a test. |
| 4. Android packaging | Verified on emulator | `tools/android-build.sh --ref HEAD` built `build/android/three-lanterns-7.apk` (version 0.6.0) from `604c570` and all 14 checks passed. Its SHA-256 starts `1afc2d04`. It installed over the interim 0.6.0 package on the emulator, opened the save with Continue and passed the retest. David then ran the game on his phone for about 15 to 20 minutes with no problems. The sentences that follow describe earlier packages. `tools/android-build.sh --ref HEAD` built `build/android/three-lanterns-6.apk` (version 0.5.0) from `6879354` and all 14 checks passed. Its SHA-256 starts `aebd2198`. An interim 0.5.0 build from `29140eb` installed over 0.4.0 on the emulator and was played to both endings. A build from `3152307` was played from day 1 to the beacon ending. The final APK installed over it, opened the save with Continue and passed a short check of its two last fixes. The paragraphs that follow describe the 0.4.0 package, `three-lanterns-5.apk` from `aae224f`, whose SHA-256 starts `1cd2b5b9`. It installed on the emulator, drew the title and gave control of the hero after three story pages. An earlier 0.4.0 build installed over 0.3.1 and opened the 0.3.1 save with Continue. The emulator needs `-no-window -gpu swangle`. David played 0.5.0 on a real phone on 24 December and reported no crash. The phone was the Galaxy A55. See [Android builds](tools/android-README.md). |
| 5. Art and controls | Playable | Both landscape directions keep every control clear of a simulated hole or tall cutout. No image generator was available for 0.4.0, so the 12 building pictures are crops and compositions of the existing paintings. See [the art notes](docs/ART.md). |
| 6. First adventure | Played to both endings on the emulator | Wren with Bram reached the beacon ending on version 0.2.0 in 8 days and 7 battles. Thea with Odile reached the flotilla ending on version 0.3.0 in 6 days and 4 battles with no defeat. Thea with Bram reached the beacon ending on version 0.4.0 in 8 days and 6 battles. On interim builds of 0.5.0, Thea with Bram reached the beacon ending on day 8, Wren with Odile reached the flotilla ending on day 6, and Wren reached the beacon ending on day 9. On an interim build of 0.6.0, Wren with Bram reached the flotilla ending on day 12 with all three sites claimed. See [the playtest record](docs/PLAYTEST.md). |
| 7. Desktop | Packages verified | `tools/desktop-build.sh --ref HEAD` built the 0.6.0 archives in `build/desktop/` from `604c570` and all 17 checks passed. The Mac app passed its start-up check on Apple Silicon and under Rosetta. Nobody has run the Windows build. See [Desktop builds](tools/desktop-README.md). |
| 8. Sound | Recorded ensemble in 0.6.0 | David accepted Astra's recorded-ensemble tracks on 24 December ("I'm really happy with the new music Astra provided"), and 0.6.0 holds them. All 12 tracks use recorded flute, folk harp, piano, plucked bass and solo strings from two CC0 libraries. The level sting plays once for each level-up (`63e137d`), which is the one change that David approved to the frozen effects. Every other effect, sting and level stays frozen. After he ran the game on his phone he said again: "I'm happy with the music." Do not rework the music again unless David asks. |
| 9. Phone install | Accepted by David | `build/release/` holds `The-Three-Lanterns-0.6.0.apk` (about 77 MB), `How to install on Android.txt` with the SHA-256 of that file, and a ZIP of both. The files of 0.5.0, 0.4.0 and 0.3.1 are in `build/release/old-0.5.0/`, `old-0.4.0/` and `old-0.3.1/`. `scratchpad/release-0.6.sh` in the session folder made them, and the steps are: copy the APK, replace the version, the size and the SHA-256 in the guide, and zip both. David wants to install without a USB connection. David installed 0.5.0 on the Galaxy A55 and played it. On 24 December, after he received the 0.6.0 files, he reported that the game ran on his phone for about 15 to 20 minutes with no problems. |

### Work in progress

**Version 0.6.0, started 24 December from `248a7cd` and finished the same day at `604c570`.** Every agent in the table below is done and every branch is merged. David's priorities are: first, more resource types and guarded resource sites, second, performance and power use. The coordinator started these agents:

| Agent | Branch or output | Work |
| --- | --- | --- |
| Astra 6.3, design consult | Done. `build/review/astra-design/consult.md` | A second opinion on the resource design, the new finds and the garrison strip. The coordinator accepted it. |
| Astra 6.3, art | Done. `agent/astra-art` at `2b4525f`, `build/review/astra-art/contact.png` | Painted `game/assets/art/resources.png`: sawmill, quarry, bell foundry, a lamplighter's desk, and icons for timber, stone, bell bronze and a log page. Added `Art.find(key)`. Not merged yet. The resources agent merges it. |
| Astra 6.3, art 2 | `agent/astra-art-2`, from `2b4525f` | Paints a mill battlefield, market stalls in a closed and an open state, and a picture for the Anchor Forge. It adds loader entries only. An Opus agent must wire them into `battle_screen.gd` and `MapView._draw_market`. Done at `9c8298e`. The stalls (`Art.stall(i, lit)`, about 48 px wide, anchored at the bottom centre) and the forge are accepted. The mill field was repainted once. Its windmill stands inside the playing field at the right, where enemy stacks stand after the screen crops the sides, so check a real fight before release. |
| Opus at xhigh, then an Opus reviewer | `agent/resources`, then `agent/resources-fix`. Workflow `wf_50e93074-f9f` | Builds the resource system below, with a balance run. Tables go to `build/review/resources/tables.md`. |
| Astra 6.3, score | Done. `agent/astra-acoustic` at `47b48ee`, `build/review/astra-acoustic/assessment.md`, `build/feedback/Music-0.6.html` | All 12 tracks now use a small ensemble of recorded instruments: flute, folk harp, grand piano, plucked bass and solo strings, with the larger orchestral climaxes kept. The recordings come from VSCO 2 Community Edition and the Versilian Community Sample Library, both CC0 1.0, rendered with sfizz. The tunes, keys and loops are unchanged, and each track is within 0.11 LU of its loudness in 0.5.0. The 13 effects, the import files and `sound.gd` are byte for byte those of `248a7cd` (the coordinator checked this with `git diff`). Astra first made a remix of the old SoundFont (`36198cf`) and judged the ensemble less synthetic in a three-way comparison. Astra listened in mono and not on a phone. Not merged yet. The music adds 1.73 MiB to the package. |
| Astra 6.3, effects notes | In `assessment.md`, for David | Astra would soften the last note of `pickup.wav`, give `melee.wav` more body, and soften the brass of `victory.wav` and the chimes of `level.wav`. Nothing changed, because the effects are frozen. |
| Astra 6.3, review | Done. `build/review/astra-0.5-review/report.md` | Played Thea with Odile to the flotilla ending on day 7 and said "I would give this build to a beginner." It ranked 22 changes. The emulator is free again. |
| Opus, then an Opus reviewer | `agent/perf`, then `agent/perf-fix` | Measures and cuts the redraw work. The coordinator's leads, not yet measured: a drag of the map redraws at about 30 frames a second (`MapView._process`), the whole map redraws about 30 times a second at rest for the ambient animation, and no frame cap exists for a 120 Hz phone. |
| Opus, then an Opus reviewer | `agent/town-full`, then `agent/town-full-fix` | Full-screen Buildings, Troops and Hero tabs, and a garrison strip on every tab that shows `state.town.garrison`. |
| Opus, then an Opus reviewer | `agent/open-points`, then `agent/open-points-fix` | Closes the open points of the 0.5.0 playtests (F08, F10, F20, F21, F22, the journey save key and small points) and adds a section to `docs/PLAYTEST.md`. |

**Merged on 24 December, later.** The build branch holds every branch of version 0.6.0 as a signed merge: `agent/astra-acoustic`, `agent/astra-art-2` (which contains `agent/astra-art`), `agent/town-full-fix`, `agent/open-points-fix`, `agent/perf-fix`, `agent/r2-integrate` (which contains `agent/resources-fix`), `agent/r2-balance-fix`, `agent/r2-battle-fix`, `agent/r2-town-fix`, `agent/r2-book-fix` and `agent/r2-map-fix`. `63e137d` plays the level sting once for each level-up. `game/tests/run.sh` passed 710 tests at `28f0f9c`: run_tests 157, adventure 167, battle_screen 68, output 3, sound 47, story 123, town_screen 145. Under heavy machine load the sound suite sometimes ends with "ObjectDB instances were leaked at exit", and a second run passes. `7579706` marks the build as version 0.6.0 with Android version code 7. An interim package from `7579706` passed all 14 checks: `build/android/three-lanterns-7.apk`, SHA-256 `6355248c`.

**What 0.6.0 holds.**

- Materials: timber, stone and bell bronze, in `game/rules/materials.gd`. A new game and an old save start with 4 timber, 4 stone and 1 bell bronze. Buildings cost gold and materials. A Hillrunner costs 160 gold and 1 bell bronze, and a Bell Warden 420 gold and 2. The Bell Tower costs 1,400 gold, 3 stone and 1 bell bronze and needs only the Hill Stables. The Hill Stables cost 1,400 gold, 1 timber and 1 stone. The complete table is in `build/review/r2-balance/tables.md` and is pinned by `test_the_material_numbers`.
- Sites: a sawmill at (2,7), a quarry at (5,15) and a bell foundry at (21,14), each behind its own camp. A claim gives 2 units at once. The sawmill and the quarry then give 2 each morning and the foundry 1. Nine finds lie beside the roads. Three are pages of a lamplighter's log that give 20 experience and a clue.
- The steward: Hester skips a building that lacks a material and never trades. The morning report says what she waits for and where it comes from. The Growth and Magic plans build the Briar Range and the Hill Stables early. The open market sells timber and stone for 200 gold and bell bronze for 350.
- The town: the Buildings, Troops and Hero tabs cover the painting, and only the Steward tab shows it. A garrison strip 136 units high runs along the bottom of every tab. On the Troops tab the strip holds Keep in town, the Send button and Auto-send, and the recruits come first. The spellbook covers the whole screen in the town, from the hero sheet and in a battle.
- Power: `run/max_fps=60`, ambient motion at 30 frames a second on the map and in a battle (`game/ui/calm.gd`), no drawing a minute after the last touch, no map under the town screen, no painting under a full page, and a baked map ground that is kept between map screens. A drag moves five map layers with the finger on every frame.
- From the Astra review: the painted mill field and market stalls, forecast pills that avoid faces, level-up cards with one line for each spell, a defeat panel that names the help, a guard against repeated taps after a dialogue, a detour hint with a number, the homecoming boat on every route, a gold mark on a new spell, and experience finds that count to the next level.

**What the balance run shows.** Every style of 0.5.0 keeps its ending rate and its defeats. Players who claim the bell foundry bring Hillrunners hired in town into the last battle in at least 91 of 96 runs. Three points stay open. Timber and stone rarely limit a player who claims the sawmill and the quarry, because gold runs out first in a campaign of 7 to 12 days. Such players end with about 15 of each unused. A beginner who leaves everything to Hester on the Defence plan gets the Bell Warden one day too late for the last battle. Hillrunners hired in town rarely live to the ending. The coordinator recommends leaving these for an expansion with a longer campaign.

**The emulator playtest of 0.6.0 (24 December).** An Opus agent played `three-lanterns-7.apk` from `7579706` for about 77 minutes: Continue on a 0.5.0 save, then Wren with Bram to the flotilla ending on day 12 with all three sites claimed, then a Thea game with Auto-build until Hester waited for a material. Its verdict: "Yes, I would give version 0.6.0 to a beginner tomorrow." The game did not crash, and the log has no error from the game. The report is `build/review/playtest-0.6.0/report.json` with screenshots in `shots/`, and the record is the 0.6.0 section of [the playtest record](docs/PLAYTEST.md). Device checks that passed: the first tap after 72 seconds of rest works, the game draws 0 frames 70 seconds after the last touch on the map and in the town (108 and 114 frames in the 10 seconds after a touch), objects stay on their ground during a drag, and the tap guard after a dialogue works. Not checked: the 60 fps cap and the 30 fps rest rate (the emulator draws about 11 frames a second), sound, heat, the defeat panel, and the Defence and Magic plans. Eight findings: F01 (Android Back on the gold and materials panel opened the menu or closed the town) is fixed by `agent/r3-fixes-fix`. F08 (Continue said the latest save was damaged and loaded the save before it) matches the damage from an earlier `adb emu kill` and is not a task. F02 to F07 are in work.

**Merged after the playtest.** `agent/r3-fixes-fix` (twelve fixes from the reviews, among them `keep_screen_on=false`, the reserve question on a market purchase and a stone keep on the Defence plan) and `agent/playtest-0.6`. `game/tests/run.sh` passed 724 tests at `051ddce`.

**The playtest fixes, merged.** `604c570` merges `agent/r4-playtest-fix` (workflow `wf_6911b34e-f74`, an implementer and a reviewer, both Opus). `game/tests/run.sh` passed 735 tests at `604c570`: run_tests 163, adventure 176, battle_screen 69, output 3, sound 47, story 126, town_screen 149. The fixes: a tap on the top of a candle or another tall object reaches the object (`MapView.tap_cell`), the game draws every frame for 3 seconds after a return from Home (`Calm.woke`), the news line ends with a whole item or "and more" (`Journey.fit_news`), the claim toast waits for the map and for a level-up page and lasts 6 seconds, the Steward card names the building and the material of the morning report (`Town.steward_waits`), and the hint line returns to its idle words when a route goes, also after End day. The reviewer found and fixed two defects in the first fixes: the low-processor mode could stay off after a return in a slow frame, and the route words stayed after End day. Headless pictures are in `build/review/r4-playtest-fix/`. Two points stay open. Nobody could reproduce the original F02 miss, whose taps fell inside the candle's own tile, so the cause may lie elsewhere. A stop and Continue while a level-up page is open loses the claim toast, as before the fix.

**The final packages of 0.6.0.** `tools/android-build.sh --ref HEAD` built `build/android/three-lanterns-7.apk` from `604c570` and all 14 checks passed. Its SHA-256 is `1afc2d045516104c58da922b8fa78f0f7d1c82225bc330292883a9f5b843e734`. It replaces the interim package of the same version code from `7579706`. `tools/desktop-build.sh --ref HEAD` built the 0.6.0 archives for Mac and Windows in `build/desktop/` and all 17 checks passed. `build/release/` holds `The-Three-Lanterns-0.6.0.apk`, `How to install on Android.txt` and a ZIP of both, and the 0.5.0 files are in `build/release/old-0.5.0/`.

**The retest of the final package (24 December).** An Opus agent (workflow `wf_1bc8cbb6-cdf`) installed the final package over the interim one on the emulator and played for about 21 minutes. Its verdict: "Yes, I would give this package to a beginner tomorrow." The game did not crash, and the log has no error from the game. Passed on the emulator: Android Back on the gold and materials panel (map, town and market), a tap on the top of a candle, a signal post and Mote, the claim toast (readable from about 1.5 to 5 seconds after the map shows), the Steward card against the morning report, the hint line after a cleared route, 0 drawn frames from 72 to 82 seconds after a return from Home, no keep-screen-on flag on the game window, the reserve question at the Moonlit Market and Back on it, and a smoke run through the opening, a battle, the four town tabs and the spellbook. The record is the retest subsection of "Version 0.6.0" in [the playtest record](docs/PLAYTEST.md), and the screenshots, recordings and logs are in `build/review/retest-0.6.0/`. `agent/retest-0.6` is merged.

**Open after the retest.**

- The screen is black for about 2 seconds after a return from Home on the emulator (1.2 to 3.6 seconds after the return, before the game's first frame). After that first frame no frame is black. The cause is not settled between the emulator's rotation from an upright home screen and the game. A real phone must decide it.
- Nobody reproduced the tap on the Quill candle that did nothing in the first playtest. Its taps fell inside the candle's own tile. The larger tap area above tall objects (`MapView.tap_cell`) works, but the cause of that miss may lie elsewhere.
- The news line under a detour hint (F04) was not seen on a device. Its headless tests pass at 1280, 1560 and 1600 units wide.
- The reserve question at the market holds its buttons for the wait of a story choice (`StockPanel._hold`), so a fast double tap cannot answer it. The retest agent still bought bell bronze from the reserve with a slow second tap that it sent without reading the screen. The reserve question in the town (`TownScreen._confirm`) has no such wait, as in 0.5.0, so a tap can answer it at once when its button lies under the finger.
- The Steward card's line names only the first missing material ("1 more timber needed") when a building lacks two. Its price badge shows both in red.
- A stop and Continue while a level-up page is open loses the claim toast of a site.

**For David on the Galaxy A55.** David ran the game on his phone for about 15 to 20 minutes "with no problems", and he is happy with the music. On 25 December he answered the question about heat: "No, it didn't get warm this time." The heat check is closed. He did not say whether he tried the other checks below, so ask before you call them passed. The checks that only the phone can give: a long drag of the map for a regular hitch (the game caps at 60 frames a second on a 120 Hz screen), a black screen after a return from Home, whether the screen sleeps after the phone's normal timeout, and the new music on the phone speaker.

**Questions that wait for David.** Does David want the screen to stay on during play (it now sleeps, `window/energy_saving/keep_screen_on=false`)? Does David want a solid background behind the full town pages, where a thin edge of the painting still shows? Does David accept the Bell Tower at 1,400 gold, 3 stone and 1 bell bronze with only the Hill Stables before it? Three points concern frozen sound: the third lantern has no lantern cue, the result page can fall silent after the 8-second victory sting, and Astra's four notes on the effects are in `build/review/astra-acoustic/assessment.md`.

**History of the 0.6.0 work.** The paragraphs below describe the work as it ran and are kept for the record.

The performance, town and open-points branches run as workflow `wf_d11d79e4-f57`. Still to start: a merge of all branches, a build and an emulator playtest that a second agent records in `docs/PLAYTEST.md`, and a second round that acts on the Astra review.

**The Astra review and the second round.** Of the 22 ranked changes, the running agents cover items 1, 3, 4, 6, 7, 12 and 16, and part of 2. Use the review's wording for these as acceptance checks at the merge. The second round starts after the merge, because its items touch the same files: 2 (show current counts in both troop rows and put the preview on the send action), 5 (a find shows the experience gained and what is left to the next level), 9 (the homecoming boat is hidden when the north shore is unexplored), 10 (a damage forecast covers faces and counts), 11 (mark a newly learned spell until the player looks at it), 13 (replace the 3-second dead zone after a scene with a guard against repeated taps at the same spot), 14 (say how much longer a way round is), 15 (hide the goal line during a conversation that reveals the goal), 17 and 18 (wire the new art), 19 (level-up card and families page legibility) and 22 (show what help offers on the defeat panel). Items 8, 20 and 21 concern frozen sound and wait for David: the level-up sting plays twice (on the page and on the choice), the third lantern has no lantern cue, and the result page can fall silent after the 8-second victory sting. Astra's route reached the breakwater with 542 XP, so the new 194 XP can take a player past level 6 at 720. The balance run must include that route.

**The resource design that the coordinator accepted from Astra.** Three new resources, original to this world: timber, stone and bell bronze (`timber`, `stone`, `bronze`). Lamp oil waits for an expansion. The start stock is 3 timber, 3 stone and 1 bell bronze. A sawmill gives 2 timber each morning, a quarry 2 stone and a bell foundry 1 bell bronze. A claim gives 2 units at once. Each site has its own enemy camp, and each fight is optional. Buildings cost gold and materials. A Hillrunner costs 160 gold and 1 bell bronze, and a Bell Warden 420 gold and 2. The Bell Tower drops from 2,800 to 1,400 gold, costs 3 stone and 1 bell bronze, and needs only the Hill Stables, because none of the 1,440 archived simulator runs built it. About nine finds lie beside the roads, among them three pages of a lamplighter's log that give experience. No dead end: every material has an unguarded source, the open market sells timber or stone for 200 gold and bell bronze for 350, the steward skips what lacks materials and never trades, and no spell or story action costs a material. Astra's numbers are estimates, so the simulator decides the final numbers.

**Version 0.5.0.** Version 0.5.0 (Android version code 6) is on the build branch since 24 December. The final commit of the game is `6879354`. `game/tests/run.sh` passed 578 tests there: run_tests 113, adventure 142, battle_screen 55, output 3, sound 47, story 102, town_screen 116. The Android package and the desktop archives were built from `6879354`. The first playtest used an interim APK from `29140eb`, and the retest used one from `3152307`.

Merged into the build branch for 0.5.0, each after a second agent reviewed it and fixed what it confirmed:

| Branch | Work |
| --- | --- |
| `agent/astra-score` | Astra 6.3 reworked `map` and `town` so that the strings lead, and raised the quiet openings of `battle_3` and `town_2`. Its assessment of all 12 tracks is `build/review/astra-score/assessment.md`. |
| `agent/no-reach-fix` | The green reach outline and the red guard-zone patch are gone. `game/ui/reach.gd` is deleted. The route preview stays: green arrows for today, a moon at the camp, red arrows for later days and a day label at the goal. |
| `agent/music-shuffle-fix`, then `cd23d38` | Each town visit and each ordinary battle picks a track other than the one before. A crossing of the river or the cliffs crossfades to one of the other two map tracks. Lantern battles keep one track: `battle_3` at the market and the mill, `battle` at the breakwater (`Sound.LANTERN_BATTLE_TRACKS`). The shuffle has its own random source and no save key. |
| `agent/tab-steward-fix`, `agent/tab-troops-fix`, `agent/tab-hero-fix`, `agent/town-polish-fix` | The Steward, Troops and Hero tabs of the town are picture cards, with 18 review points closed. The figures on the level-up cards and the Hero tab use a font in which 1 does not read as a capital I. |
| `agent/astra-story-fix` | Astra's items 2, 4, 16, 17 and the help text of 18. |
| `agent/astra-battle-fix` | Astra's items 3, 6, 10 and 15: a turn prompt that offers Wait, the Lantern Moths marked with a gold shield and advice that fits the hero, the cost of Quick combat, and the damage range when an attack kills nobody. |
| `agent/astra-autosend-fix` | Astra's item 1: with Auto-send on, troops join when the hero passes a signal post or Saltmere (`Game.send_in_passing`). Item 12: travel messages. The balance tables are `build/review/astra-autosend/tables.md`. |
| `agent/astra-map-guide-fix` | Astra's items 7, 8, 13 and the Town mark of 18. |
| `agent/astra-map-look-fix` | Astra's items 5, 9 and 11, and one page for the four families at the ending. |
| `agent/last-polish-fix` (merge `9f15662`) | Twelve small points that the reviewers left open. A paid home shows firelight, a brighter window and a lit doorstep. The Auto-send notes say that troops join near Saltmere or a signal post. A find on the map uses the words of its equipment card (`Game.interact` returns `@find:<key>`). A reviewer ran 540 tests on this code. |

**The emulator playtest of 0.5.0 (24 December).** An Opus agent played `three-lanterns-6.apk` for about 60 minutes: Thea with Bram to the beacon ending with the three switches on, and Wren with Odile to the flotilla ending with the switches off. The game did not crash and lost no progress. Its verdict is "Yes, with a few small fixes first". The 22 findings are in `build/review/playtest-0.5.0/report.json`, with 369 screenshots in `shots/`.

Three branches fixed the findings, each from `9f15662`, and a reviewer checked each and added fixes on `<branch>-fix`. All three `-fix` branches are merged:

- `agent/play-story-fix`: F01, F03, F04, F06, F09, F13 and F19. Story choices sit above the story box (`Main.SCENE_LIFT`), so a late tap on the box chooses nothing. The level-up page on the map is lifted in the same way. Every candle on the map turns gold on the ending page that says so (`gold_candles` page key in `world.gd`, `ui/gold_candle.gd`). For 3 seconds after a scene, the part of the map under the old story box takes no tap (`Main.AFTER_SCENE_BOX_MS`). "Begin as …" reads "Setting out…" while the map builds. The goal line moves on only after the answer at the first candle. A level-up card says "+N mana now".
- `agent/play-map-fix`: F07, F08, F14, F15, F16 and F17. The morning report shows again after Home and once more after a stop of the app. The save key `report_day` holds the day while a report is open, and a save without the key has no report waiting. With Auto-send on, troops that wait where the hero camped join after the report. "Rest anyway" disarms on any other press, on Android Back and on Escape. Map toasts sit on a parchment plate, and a troop call shows its "+N" at the hero. Goal into the fog frames the hero and the visible part of the way.
- `agent/play-town-fix`: F05, F10, F11, F12 and F18. Build and every Hire button arm on the first tap ("Tap again · cost") and disarm after 8 seconds (`TownScreen.ARM_MS`), on a scroll, a tab change, Back or a tap elsewhere. The list keeps its place after a purchase. A send shows "Joined the army: …" and "+N" badges. The disabled send card says where the hero must stand. A spell picture in the Star Library opens the spellbook at that spell. A troop card states its ability once.

`3152307` then set the level-up backdrop on the map to 0.96 and makes the gold candle at the start of the ending.

Small points that the reviewers left open, none of which blocks the release: a building that the last build unlocked stays under "Needs another building first" until the Buildings tab opens again. For 3 seconds after any scene, a tap on the lower middle of the map does nothing. The candle row in the sidebar keeps unseen candles grey at the ending. "Hester lit N hearths" shows at the top of the map and not at the houses. On Continue, a saved level-up drops the replayed morning report. One full test run on `agent/play-map` ended with "ERROR: 8 resources still in use at exit" after all 47 sound tests passed, and seven later runs did not repeat it.

Findings that nobody is fixing: F02, F20, F21 and F22. F02: the first Continue after the install over 0.4.0 said "Your latest save was damaged" and loaded the save before it. The damaged `save.json` was 0 bytes and dated 23 December 22:33, when the earlier playtest stopped the emulator with `adb emu kill`. The coordinator infers that the kill cut power before Android wrote the file, which a phone does only when its battery dies. `Game._write` already writes to a temporary file, reads it back and renames it, and the load took the backup as designed. F20: Quick combat lost both Hillrunners in Wren's first fight. F21: stacks overlap when enemies swarm the moths. F22: the mill battle uses the glade background.

**The emulator retest (24 December).** An Opus agent replayed the 18 fixed findings on the APK from `3152307` and played a new Wren adventure to the beacon ending on day 9. It found 16 fixed and 2 partly fixed (F08 and F10), no error from the game in the log, and six new points (`build/review/retest-0.5.0/report.json`). `6879354` fixes two of them. Goal starts each day unarmed, so a Goal tap on the morning after a preview shows the way and does not walk. An armed Build or Hire button waits 8 seconds, not 4. The coordinator checked both on the emulator with the final APK. Still open from the retest: after a stop of the app during the report of a "Camp and walk on" night or a night that brought only gold, Continue shows no report. The Troops tab shows a "+N" badge on the hero's row while the send is disabled. A level-up that waits at the ending is marked only by the gold dot on View hero. The hero's first tile does not count as Saltmere's gate, so troops hired on day 1 with Auto-send off need a walk of 6 moves.

When the emulator has run the game, close the game with Home and wait 10 seconds before `adb -s emulator-5580 emu kill`. A kill just after a save left an empty save file once.

`game/tests/run.sh` gives each suite 40,000 frames. The adventure suite needed more than the earlier 4,500, and the script then reported a failure with no failed test. One town test waits 8 seconds on the clock, and a headless run draws many frames in that time.

Before this round, every `agent/*` branch was merged or cherry-picked onto the build branch.

Open defects and limits:

- The game closes when the Android font size or a display cutout overlay changes while it runs. Continue restores the progress. Godot cannot survive the activity restart, and the export template's manifest omits `fontScale` from `configChanges`. A fix needs a Gradle build or a patched manifest, so it waits until after Christmas.
- A planned journey on the map is forgotten when the app restarts. The hero and the goal are kept. A fix needs a new save key.
- Android Back does nothing on the defeat panel. The panel's own buttons work. This follows the rule that Back never makes or skips a decision.
- On the emulator, the map appears 4 to 6 seconds after Continue on a battle result. The button reads "Returning to the map…" at once. The emulator renders in software, so time this on a phone before changing code.
- Tap and footstep now sit about 21 dB under the music in a capture from the emulator. They may be inaudible on a phone speaker while the music is loud. The Effects slider raises them.
- A battle saved mid-fight by version 0.3.0 replays under the older Glimmer rule in 0.3.1. Version 0.3.0 ran only on the emulator.
- Several building pictures are crops that no longer match the place in the town panorama. The forge picture is the shipyard with a glow, because no painting shows an anvil.
- The goal line names the market while the first lantern moment still plays. Lantern Moths have no ally frame in battle. The third lantern has no lantern sound.
- A player who never visits the town and declines help after each defeat can stall at the mill or the breakwater. Of 96 such simulated runs, 18 gave up. Every simulated style that hires, uses the steward or accepts help reached the ending.

Decisions that David has not seen yet:

- Every purchase in the town takes two taps. Build and Hire arm on the first tap and buy on the second. Before, Build and Hire all spent the gold on one tap.
- Story choices sit above the story box, so the answers show above the question. A tap where "Tap to continue" was chooses nothing.
- At the ending every candle on the map turns gold, also a candle whose memory the player never saw.
- With Auto-send on, troops that wait at the station where the hero camped join in the morning. The balance did not change: 360 simulated runs gave the same output before and after.

- Auto-send delivers on the road. In 1,440 simulated runs before and 1,440 after, no play style reached the ending less often or lost more battles. The beginner styles lose far fewer battles: 4 in 48 Guardian runs where they lost 20, and 6 in 48 Spellcaster runs where they lost 16. Styles that walked to a post before each lantern now skip that trip and reach the last battle with a smaller army, with no defeat before or after.
- A step into a guard's zone beside a signal post delivers no troops before the fight. Astra asked for delivery on a safe step only. The harbour post is the one place where this matters.
- The Town button shows a full gold dot when something can be bought and the reserve stays whole, and a gold ring when every purchase would use the reserve. One affordable recruit is enough for the full dot.
- In the fullest sidebar (seven army groups, a level-up waiting and the action panel open) the army pictures are 58 px high where they were 70, so that the lantern and candle row can take taps over 56 px.
- The ending shows the four families on one page with a candle mark and a hearth mark for each. After the last choice the view glides to the lighthouse, so that the boats are in view.
- The morning report labels its troop columns "Ready to hire" and "Hired in town".

- Meeting either traveller at the market opens one panel with a picture card for Bram and one for Odile. `pending_story` of `bram` or `odile` with no companion means that this panel is open. No save key was added.
- Continue during a lantern scene replays the scene and then asks Fight or Not yet. It no longer starts the battle directly. A return to a lantern after Not yet in the same session skips the scene.
- The ending has no "Choose upgrade" button. A saved level-up waits in the hero sheet that View hero opens, and a gold dot on View hero marks it.
- Wren has no line of her own in the market scene now, because her line repeated Mote's count of the lanterns. Thea keeps her line about the trimmed wick.
- The help text is `Main.HELP` in `game/ui/main.gd`. It names Auto-build, Auto-hire and Auto-send. Change it if a town tab renames a switch.
- A workflow worktree can start at the commit of `origin`, not at the local tip. Tell each agent to create its branch at a named commit.

- A new dwelling now gives its first week of recruits at once (`agent/town-rules`). Before, a new dwelling was empty until the next week began. In 1,440 simulated runs before and 1,440 after, no play style reached the ending less often or lost more battles. Styles that use the town bring a larger army to the last battle. Wins of the last battle without a loss fell from 38 to 7 of 672. The beginner styles did not change, because the Growth plan still builds income first. `build/review/town-rules/tables.md` holds the tables. David can reverse this rule.
- Battles do not all shuffle. David asked for a shuffle, and Astra advised the heaviest track for the lantern battles, so the three lantern battles keep a fixed track and the others shuffle.
- The opening is three pages. The removed lines moved into later scenes, and one-time hints on the map replace the rest.
- After a walk, the map shows a hint that names the nearest unseen candle. The hint is skipped after a walk that used the town or a signal post.

- A counter-strike no longer uses up the Glimmer mark (`f018bf4`). This matches the spell text.
- A lantern scene now ends on Fight or Not yet (`4b146cf`). Both buttons wait 0.6 s before they take a tap (`b2c1ac5`).
- A second tap on Goal walks to the goal while the view still shows it (`e3c50a3`, `b8b48cd`).
- Story choices ignore taps for 0.6 s after they appear, so a double tap on "Tap to continue" cannot pick one (`dfbc125`).

### Local recovery

The build branch `agent/three-lanterns-build` and the branches `backup/01` to `backup/13` are on `origin`. The remote `origin` is `git@github-personal:daveprime88/Heroes_3_remake.git`, a public repository on David's personal account. The alias `github-personal` in `~/.ssh/config` selects David's personal key, `~/.ssh/id_ed25519_personal`. Push with `git push origin agent/three-lanterns-build 'refs/heads/backup/*:refs/heads/backup/*'`. Do not push the `agent/*` work branches.

If a push answers "Permission denied (publickey)", the SSH agent has lost the personal key, whose fingerprint starts `SHA256:vNqQ1nwl`. Check with `ssh-add -l`. David loads the key with `ssh-add --apple-use-keychain ~/.ssh/id_ed25519_personal`. Do not ask for the passphrase. The plain host `github.com` signs in as the work account, which has no write access. The commits carry the agent address `david.prime+llm@o8t.com`. Keep signed commits and a backup branch for each milestone. Keep working on the development branch.

The toolchain lives outside the repository under `~/.local/share/three-lanterns-toolchain/`. The Godot executable is `Godot.app/Contents/MacOS/Godot` there. David accepted Google's Android SDK terms and authorised local SDK and emulator setup. The dedicated Android 36 test device is `LanternPixel6a` on `emulator-5580`. Preserve the existing release key and password folder at `~/.local/share/three-lanterns-signing/`. Never commit that folder.

## Decisions from David

- Make the world self-contained. Leave personal dedications and references to the couple out of the story.
- Keep the adventure map familiar. David usually gives the army to one hero and levels that hero to unlock stronger spells. Let her keep that army together.
- Put the largest changes into town automation and combat. Keep exploration, roleplay and levelling under the player's control.
- Favour a casual pace and understandable consequences. Borrow selected ideas from D&D 5.5e. Retain tactical battles between groups of creatures.
- Design for landscape on her Google Pixel 6a first and his Samsung Galaxy A55 5G second. Use the Mac for development. Preserve a route to Windows.
- Start every adventure with manual construction, hiring and troop transfers. David changed this preference after the first build. Let the player enable each task separately. Automatic purchases respect the gold reserve.
- In the first adventure, only melee attacks can trigger retaliation. Moving past or away from an enemy is safe. This decision supersedes the movement reactions suggested in the recordings.
- Sound effects, stings and levels are frozen since 22 December 2026. Change none of them until David asks. Later that day David reopened the music: he asked for two or three tracks for each mode and for music with a similar theme when the hero enters a new area. He called the sounds "pretty good". The six earlier tracks are unchanged, and nobody has asked David whether to rework them. His earlier notes: the quieter effects are much better, most of all the map footsteps. The music is a little better but still feels "too 8-bit game", and he would fix that with "even more strings" and more variety. The little "dun" on entering a town is annoying, and a few jingly sounds should be muted down. The "dunking noises" were mostly the map effects and the town sounds.
- The repository belongs to David's personal GitHub account, `daveprime88`. Never use the work account `davidprime-dev` or the `gh` CLI for it.
- David pushes to a public repository and accepts that (23 December).
- Prefer pictures to text. David wants a thumbnail for each unit in the town and in the hero's army, a picture for each building, and more weight on what each building does.
- The opening gives at most three pages of story before the player controls the hero. Teach the rest with small hints during play.
- Mark the end of each day with a transition. David is "really happy" with the one in 0.4.0.
- No reach outline on the map. David asked for a thin green dotted outline on 22 December, saw it in 0.4.0 and asked on 23 December to remove it: "I think it just adds clutter", and "it's always going to be blocky" on a square-tile map. "People will figure out what their limitations are." Do not add overlay lines to the map.
- Rebuild "most or all tabs" of the town in the style of the Buildings tab, "with pictures and shorter descriptions". David likes the building picture cards. He wants unit thumbnails organised the same way. The journal may stay text.
- Shuffle the music: "shuffled each time you enter a town or go into an area, and it will just play a different song". David heard the six new tracks and is "pretty happy" with them: similar in style to the earlier tracks is "the right balance".
- Rework the earlier `map` and `town` tracks "to be a little more orchestral", together with Astra 6.3.
- "Astra" always means an Astra 6.3 sub-agent. David wants Astra 6.3 to assess the music and the gameplay and to help make the game more fun and more polished. The coordinator may use its own judgment or defer to Astra's.
- Update this handoff after every prompt from David, not only at a milestone.
- David likes the level-up cards and the ending recap of 0.4.0.
- David likes the lanterns and calls the combat excellent. Do not rework either without a reason.
- 24 December, after playing 0.5.0 on a phone. Top priority: more resource types, "especially for higher-tier units", with "more enemy camps guarding resource points", "like a lumber mill and stone quarry". He sees this as the base for expansions. Keep the game original: design the resources for this world and do not copy another game's set.
- 24 December. Second priority: "reducing power consumption and graphics requirements". "My phone gets quite warm playing this, even after about 10 or 15 minutes." The scroll across the map is "a bit framey".
- 24 December. Make the Buildings, Troops and Hero tabs of the town full screen, "covering the building view". The Steward tab keeps the town view. Add a garrison strip on every tab: "a horizontal strip, about 20% of the vertical height, page-wide", with "Garrison" plus the unit stacks and their numbers, "similar to how we show the army". In the Steward tab it sits along the bottom of the town view.
- 24 December. Add "a few more experience gains or things to pick up while you're walking around", with playtesting and balancing.
- 24 December. Music: "less synthwave and more acoustic (rather than that 8-bit feel)", done by Astra. Ask Astra for feedback on the sound and the graphics and for general improvements, listen to it, and let Astra or Opus agents build and retest.
- 24 December. He likes the combat, the story, Thea, the town panes, the shorter start, and that several buildings can be built on one day. He wants "1-2 sub-agents to work on PLAYTEST.md".
- 24 December, later. The phone that got warm is the Galaxy A55, which has a 120 Hz screen.
- 24 December, later. He heard the recorded-ensemble score: "I'm really happy with the new music Astra provided, so please merge it." It is merged.
- 24 December, later. Fix the level-up sting that plays twice. This is the one approved change to the frozen sound. The other effects, the stings and the levels stay frozen.
- 24 December, later. "Only the Steward tab should be half screen. Everything else should be full screen, overwriting the background of the city/town buildings when active." This includes the spellbook.
- 24 December, last message of the day. The game is accepted: "I'm really happy with it." David wants the taste decisions and the way they were built written down as a guide for a new game or for more games in this series.
- Play each working version. Record which choices were fun, what slowed play, and what changed after a replay. David wants the team to act on useful improvements and maintain an ideas list.

## Adventure outline

**The mystery.** The harbour lanterns have gone dark, yet every morning someone leaves a lit candle on the steps of a different empty house. The town suspects the ferryman. He refuses to leave his boat. The first candle burns with a cold blue flame that the hero can carry.

1. **The market.** Follow wax prints through the starry fog. Find a lost moth that feeds on memories. Its glow reveals the old market road. Choose gold to repair the inn or experience to learn a spell sooner. Both routes reopen the market.
2. **The mill.** Recruit a millwright or a marsh guide. The millwright can mend a bridge. The guide knows a path past the sentries. Both paths lead to the second lantern. Its light reveals a passenger list. The missing families left after the flood. Their names match the houses with candles.
3. **The harbour.** The ferryman keeps a candle for each family due home tonight. The moths took the lantern flames out to sea to guide the boats through the fog. Protect the moths from storm spirits at the breakwater. Light the last lantern and choose a permanent beacon or a travelling flotilla of lights. Show the boats returning and how the companion helped.

Let the player solve part of the mystery by using a spell outside battle. For example, casting **Glimmer** on a candle reveals a memory. In battle it marks an enemy so the next allied shot can pierce armour. Keep story uses free so spending mana cannot block progress.

Aim for a 15–25 minute first playthrough with breaks at each lantern. This is a design target. Nobody has timed a playthrough yet. Save the ending, hero, spell choices and companion bond for a later chapter.

## Priorities and tradeoffs

| Order | Feature | What the player experiences |
| --- | --- | --- |
| 1 | One persistent hero | Choose a guardian or a spellcaster. Both can cast early. A hero keeps level, equipment and a spellbook across chapters. Companions travel with the army and need no separate turns. |
| 2 | Legible growth | At each level, offer two useful upgrades and show what each would change in the next encounter. Let the player retrain in town. Avoid skills with no use on this map. |
| 3 | Town steward | Start with manual building and recruitment. Keep each automatic task optional. Show the next building, benefit, cost and reason. Offer plans the player can change at any time. Protect the reserve across both purchases. Keep story choices manual. |
| 4 | Reinforcements | Recruit into the garrison. Let the hero call for surplus troops from a safe waypoint in one action. Show who stays to defend the town. Test whether delivery makes defending a road worthwhile. |
| 5 | Tactical combat | Show reachable hexes, blocked paths, turn order, predicted losses, retaliation and spell targets before confirmation. Give the player time to reconsider. |
| 6 | Pacing | A tap during enemy movement finishes the animation up to the next decision. Keep the event log, morale, luck and casualties. Never let that tap issue the next order. |
| 7 | World feedback | Each lantern changes a landmark, the town panorama and a layer of the score. Reuse a short original melody across exploration, town and victory. |

### Balance experiments

- Start with a guard, a shooter and a fast flanker. Teach one counter at a time. Use obstacles to create two useful routes.
- Preserve speed-based turns, waiting, defending, melee retaliation, ranged attacks and a hero spell per round. A stack is a group of identical creatures that acts as one unit.
- Allow a surviving stack to retaliate once per round against a melee attacker. Retaliation cannot trigger another retaliation. Test that movement, ranged shots and spells never draw a counterattack.
- Let morale and luck produce visible, explained events. Test a cap of one bonus action per stack per round. Keep the opening battle winnable without a lucky roll.
- Give a fresh player a checkpoint before every fight. On defeat, offer a retry and one specific hint. Preserve the option to change spells or formation.
- Test the strongest spell build against the strongest troop build. If one always wins, vary terrain and enemy roles before raising health totals.

### Later ideas

A companion can recall a clue after a long break. Let players pin a desired spell and ask the steward to build toward it. Give each restored building a small scene with a resident. Add an optional underground route, more factions and linked chapter saves after the first ending works.

### Art, movement and sound

Use the uploads to guide composition and timing. Draw original scenery, portraits and units. Compose original music. Keep the contrast between a lush, detailed map and a quiet battlefield where players can read stack counts.

Give each attack a readable wind-up, contact and recovery. A guard plants a spear before a reaction. A shot follows a visible arc. Play the hit sound at impact and update the count once. Fast-forward can shorten recovery without hiding damage. Offer reduced motion and independent music and effect levels.

## Evidence from the archive

The local source is `~/Downloads/Heroes_3_screen_captures.zip`. Its SHA-256 is `82b18ffd435898e8de37340e83d6fa77c9b8370d7537aecabb7e38ea29bfd5af`. Keep the archive, extracted media, speech transcripts and signing keys outside Git.

All 16 JPEGs and four MP4s are 1920 × 1080. The videos total 826.28 seconds. We reviewed all screenshots, sampled video frames and checked the narration against the audio. The first automatic transcript looped during the battle. Use the recording to settle disputed wording.

Times below are approximate minutes and seconds from the start of each file. The recording ID is the end of the filename before `.mp4`. A single scenario shows the reference mechanics. It does not establish a campaign plot or typical play time.

| Recording | What appears on screen | What David values or wants changed |
| --- | --- | --- |
| 23-02-22 · 0:51 | Single scenario, difficulty and advanced settings | At 0:23–0:43 hero and faction matter more than the random bonus. |
| 23-03-28 · 1:29 | All for One, victory and defeat conditions, starry fog, Octavia's equipment and formations | At 0:34–1:18 give spells and powers more prominence. Keep skills, troop groups, morale and luck visible. |
| 23-05-21 · 4:37 | Styx, income, tavern, seven troop tiers, garrison, map rewards and Mage Guild | At 0:29–1:48 keep the tier progression, improve animation and automate town plans and recruitment. At 2:05–3:35 keep inspection and short stories, clarify skills, speed up travel and hint at objectives through fog. At 4:18–4:30 flag towns able to build. |
| 23-11-29 · 6:50 | Hex battle, victory, mine capture, next day, level up and construction | At 0:14–0:50 and 2:46 speed through enemy actions. At 1:00 and 2:05–2:40 consider opportunity attacks and a dodge-like defence. At 1:15–1:50 preserve effects, the combat log, morale and luck. At 4:42–6:12 keep ambient music, recommend a building and show benefits at a glance. |

**Screenshot index.** Each number completes the pattern `20261221HHMMSS_1.jpg`.

| Suffixes | Reference |
| --- | --- |
| 231049, 231059, 231103, 231109 | Map framing, path markers, approaching a scholar and learning Logistics |
| 231823, 231828, 231832 | Volcanic skyline, Mage Guild shelves and the Curse description |
| 231909, 231920, 231942 | Explored coast, underground map and garrison |
| 231949, 231953 | Remaining movement warning and day transition |
| 232001, 232004, 232021, 232033 | Kingdom overview, hero equipment, pendant effect and Fire Magic |

### Factions and combat rules

The [original manual](https://heroes3wog.net/download/%5BHeroes%203%5D%20Restoration%20of%20Erathia%20Manual.pdf) describes eight town types, a martial and magical hero type per town, and speed-based troop actions. Its Troop Actions section gives Defend a 20% defence bonus for the rest of the round. Most surviving defenders counter the first melee attack each round. Movement reactions would be a deliberate addition.

The [creature table](https://heroes3.evergamer.com/creatures) lists seven tiers and one upgrade per tier. Conflux belongs to an expansion. The examples below identify reference roles. The last column proposes original units. Start with one playable town and one opposing force. This postpones the faction choice David values, so make it the first expansion decision.

| Reference town | Example unit | Proposed role and creature |
| --- | --- | --- |
| Castle | Halberdier | A Quay Guard holds a crossing. |
| Rampart | Wood Elf | A Briar Scout shoots from cover. |
| Tower | Stone Golem | A Bell Warden absorbs a spell. |
| Inferno | Gog | A Coal Sprite throws embers. |
| Necropolis | Vampire | A Dusk Moth recovers strength on a hit. |
| Dungeon | Harpy | A Cave Swift strikes and withdraws. |
| Stronghold | Wolf Rider | A Hillrunner flanks a shooter. |
| Fortress | Basilisk | A Reed Drake slows pursuers. |

## Build and playtest plan

Use Godot 4 with GDScript and a 2D landscape layout. Test label size and thumb reach on both phones. Use tap to inspect and preview, then tap again to commit. Give every hover detail a visible touch equivalent. Keep the minimap and resources accessible without shrinking the original desktop sidebar onto a phone.

| Landscape test | Full panel in pixels | Logical canvas at 720 units high, before safe insets |
| --- | --- | --- |
| [Google Pixel 6a](https://support.google.com/pixelphone/answer/7158570?hl=en) | 2400 × 1080 | 1600 × 720 |
| [Samsung Galaxy A55 5G](https://www.samsung.com/au/business/smartphones/galaxy-a/galaxy-a55-5g-awesome-navy-128gb-sm-a556ezkbats/) | 2340 × 1080 | 1560 × 720 |

The logical width is the physical width multiplied by 720 / 1080. Read the actual safe area at runtime. Check both landscape directions so a cutout on either side cannot block movement, spell selection or ending a turn. A resolution match alone does not verify touch or performance on a physical phone.

The Mac lacked Godot, a Java runtime and Android SDK tools on the initial path. Check the [Android export instructions](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html) and [Windows export instructions](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html). Pin the engine and matching export templates. Verify a signed test APK early. Keep the keystore outside the repository. Distribution to a store is outside the current brief.

Separate combat and town rules from animation. Given a saved random seed and the same commands, the rules should emit identical events at every playback speed. Autosave after decisions and on app suspension. Restore a stable state if Android stops the process mid-animation.

### Compare each milestone

1. Extract the archive outside the checkout. Open [the reference viewer](tools/reference.html) in Chrome.
2. Select all 20 files. Choose a bookmark or thumbnail, then load a local capture of the build.
3. Align both videos manually before playing them together. Compare timing, legibility and feedback at the same decision.
4. Record the build commit, device, seed, route, time waiting, mis-taps and a concrete improvement. Replay after the change.

| Check | Reproducible reference or proposed pass condition |
| --- | --- |
| Exploration | In 23-05-21 at 2:50 the chest offers 1,000 gold or 500 experience. Give both options an immediate, visible use. Show the next objective through fog without revealing a hidden enemy. |
| Battle opening | In 23-11-29, 21 Imps and 7 Gogs face six Halberdier groups of 5, 5, 5, 5, 5 and 4. The first player movement overlay appears around 0:24. With fast-forward, aim for under one second from tap to the next decision. Measure on hardware. |
| Outcome | At 3:17 the result reports 9 Imps, 4 Gogs and 29 Halberdiers lost, with 290 experience earned. Reconcile the two surviving groups of 12 and 3 with the log. In our own battle compare normal and skipped results, including the next random draw. |
| Town | At 6:30 a building costs 1,000 gold and adds 8 troops a week. Surface both figures before opening details. Test with gold one below, exactly at and one above the reserve plus cost. Change plans, end the day and reload. Never spend the reserve or recruit twice. |
| Combat | Walk past and away from an adjacent enemy. Check health and retaliation availability. Target the same defender with a ranged shot, a spell and two melee attacks in one round. If it survives, it retaliates only against the first melee attack. |
| Phone | Play from a cold launch to the ending offline. Suspend during a fight and restart. Verify no lost reward, repeated charge or accidental order. Check audio after resuming. |
| Enjoyment | Play once with a spellcaster, once with a guardian and once after losing an early fight. Record a decision that changed each run. Remove a repetitive tap and replay the same section. Separate developer impressions from feedback by a beginner. |

The viewer passed a local Chrome test on macOS with all 19 video bookmarks, all 16 images and paired video playback. The test reused a recording as the comparison file. No game build or phone test existed at discovery.

## Coordination

Use Claude Opus 5.5 for implementation, review and playtests. Claude Fable 5.2 coordinates and makes design decisions. Use Astra 6.3 for music work and for a second opinion on fun and polish. Start it with the T3 Code tool `delegate_task`, provider `codex`, model `gpt-6.3-astra`. OpenAI models were out of quota on 22 December and worked again on 23 December. Give each agent the relevant capture times and the latest decisions. Review the results against the actual media. The full-resolution battle opening resolves a thumbnail miscount and the audio confirms the importance of morale and luck.

Use short signed commits on a dedicated branch. Read the user's agent identity instructions before committing. Verify each signature and create local backup branches while remote access is unavailable. Keep source recordings, private keys and local transcripts out of Git.

Keep a short playtest log and update the priorities above as evidence changes. Record the next unresolved decision, the last build that ran and any untested device assumptions here.
