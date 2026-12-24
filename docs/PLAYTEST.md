# The Three Lanterns playtest record

These are development checks and design impressions. A beginner has yet to play the game on a real phone.

## First playable build

I used Android 36 in airplane mode on the Mac. The Pixel 6a profile showed 2400 × 1080 physical pixels. Godot used a 1600 × 720 canvas. I sent taps, drags and process stops through Android Debug Bridge. I used a development APK with local fixes before the UI commit `e97a971`, then installed the combined art and balance build over it.

| Check | What happened | Change or follow-up |
| --- | --- | --- |
| Cold launch | The package checks passed, but Vulkan presented a black screen. | The compatibility renderer produced the harbour painting. Verify a frame on each release. |
| Hero choice | Hero names wrapped one letter per line. The map opened at zero size. | The fixed cards and map fit in the Pixel layout. |
| Town reserve | I chose Magic, 1,000 gold in reserve and no troops left in town. Day two paid 500 and spent 1,000 on the Lamp Study. Day three paid 500 and spent 480 on eight Quay Guards. | The final balance was 1,020. Thea had Mend and Lantern Ward in her spellbook. |
| First candle | I tapped the blue candle twice, selected Glimmer and followed the wax footprints. | A direct tap on a marker in fog initially failed. The new map accepts paths into the fog. Keep hidden enemies out of previews. |
| First fight | The release build closed when I tapped Fight. | A callback held a null panel. Creating the panel before the callback fixed the crash. |
| Battle resume | Ember Bolt took four of six wisps for four mana. I stopped the app as the Hillrunner moved. | Continue restored 16 mana and the next decision. Victory gave 66 XP and no losses. |
| Hero growth | Thea chose Tailwind. I read the journal in the chest and gained 120 XP. The level-up waited until I restarted. | Check that the next level appears as soon as the dialogue closes. |
| Market | I installed the combined build mid-fight. The battlefield kept the turn, positions and mana. I moved the scouts out of melee, then used Mend. | Moving drew no attack. Six scouts survived. I lost two guards, earned 150 XP and lit the first lantern. Separate the story and level-up panels. |

## Comparison with the supplied recordings

- The first adventure screenshot, `20261221231049_1.jpg`, uses detailed landmarks, winding roads, a mounted hero and starry fog. The first Android build used coloured squares and a portrait. The map in `f88c01a` has painted buildings and riders, roads, soft fog edges and lights that change by district. Add a touch minimap and an easier way to find the next clue.
- The town capture, `20261221231823_1.jpg`, gives the skyline most of the upper screen. The initial steward tabs hide the town. Show the village while the player reviews the next purchase and let her expand the settings.
- In recording `23-11-29`, the player wants to speed through enemy actions, retain feedback, and see a clear result. The painted battlefield shows predicted losses and retaliation. A tap skips playback. Correct the log where it describes a target by the remaining count instead of the count before the hit.
- The chest in `23-05-21` offers gold or experience. The new chest can reopen an inn and leave 300 gold, or teach the hero through a journal. Show the level result immediately.

## Difficulty

I replayed 24 seeds for every combination of hero and companion after the balance changes in `8619c3d`. The simulated player used quick combat, skipped the chest, picked upgrades at random and never asked for reinforcements. Hester still runs the town and can send spare troops after a defeat.

| Hero | Companion | Runs finished | No defeats | Most defeats | Median days |
| --- | --- | --- | --- | --- | --- |
| Wren | Bram | 24 of 24 | 17 | 2 | 7 |
| Wren | Odile | 24 of 24 | 11 | 2 | 6 |
| Thea | Bram | 24 of 24 | 14 | 1 | 6 |
| Thea | Odile | 24 of 24 | 11 | 1 | 6 |

The earlier balance study at `cf2210a` reported 12% completion for Wren and 60% for Thea on these routes. The simulation gives up after eight consecutive defeats. Wren had no damage spell, so quick combat ignored her magic. The weakest armies repeatedly lost the moths at the breakwater. Quick combat now casts support spells. The moths start with four rounds of protection. After a loss Hester can send spare troops without touching the chosen garrison share.

To repeat the comparison from the repository root, run the following commands on the development Mac.

```sh
engine="$HOME/.local/share/three-lanterns-toolchain/Godot.app/Contents/MacOS/Godot"
scratch="$(mktemp -d)"
HOME="$scratch" "$engine" --headless --path game --import
HOME="$scratch" "$engine" --headless --path game --script res://tests/balance_run.gd -- \
  --out="$scratch/plays.jsonl" --seeds=1-24 --styles=beginner
/usr/bin/python3 -I tools/balance_report.py "$scratch/plays.jsonl"
```

## Next design decisions

1. Make the mystery a choice. Let the player guess who left the candles. Give both heroes a reason to remember the flood.
2. Give the gold reserve a purpose. Let the player pay Hester to prepare a home for a returning family. A choice to save the money must leave the ending open.
3. Give Bram and Odile different memories of the same townspeople. Pay off those memories at the harbour.
4. Keep travel intentional. On long journeys, offer a single rest and continue action. Stop for a fight, a choice or a blocked path.
5. Show the player what she is protecting at the breakwater. Keep the moth count visible. Explain what changed after a defeat.

For a later chapter, experiment with one signature action per companion, a second playable town and a homecoming epilogue that remembers the first adventure. Preserve the hero, spellbook and companion instead of making the player build the same army again.

## The mill and the tide road

I installed the signed build from `b2d37b6` over the earlier Android save. Thea kept Odile, her level, the four-day journey and her 1,000 gold reserve. The Goal button centred the marsh through the fog. Camp and walk on crossed exactly one night. Hester built the Town Hall and kept 1,120 gold.

I stopped the app in the mill dialogue. Continue replayed Odile's lines and opened the battle. Quick combat won in five rounds and left four Quay Guards. I stopped Android again on the result. Continue showed the passenger ledger and the guess about the candles. Only after I chose Hester did the game offer level five. The first two changes to keep are the queued story and delayed level-up. Fix the animation that prints the victory log while it still shows round two.

A manual purchase at the Briar Range showed the correct warning. It would use 680 gold from the reserve and leave 320. I backed out. A plan may use fewer troops by choice, but Saltmere has no sieges, so new games now send all spare troops by default. Repeat calls preserve any share the player sets aside.

The desktop packager started the Mac app on Apple Silicon and under Rosetta with a silent audio driver. Both reported a ready title and closed with no leaked players. The Windows package passed static checks. I have yet to run it on Windows.

## Wren to the beacon, and a code review

An Opus agent played commit `f374ef1` (version 0.2.0) on the emulator with `-no-window` and a software renderer. It drove the game with Android Debug Bridge taps and read each screen from a screenshot. Its screenshots are outside Git.

Wren travelled with Bram over the bridge and chose the permanent beacon. She reached the final painting on day 8 at level 6, after 7 battles. The agent lost the breakwater on purpose to see the help offer. The offer named 6 Briar Scouts and 8 Quay Guards for 1,020 gold and left 4,100. A double tap on "Hire and send" charged once. The retry won.

| Check | What happened | Change |
| --- | --- | --- |
| Update | Installing over the earlier build kept the save. Continue opened the finished adventure. | None. |
| Town defaults | Auto-build, Auto-hire and Auto-send all started off. Each switch changed the forecast by itself. | The Auto-hire switch jumped 56 units when turned on. The switches now stay in place. |
| Story choices | A double tap on "Tap to continue" picked the bottom choice, "Not now", for a hearth. | Choices ignore taps for 0.6 s after they appear, and each choice applies once. |
| Goal button | Its hint said "Tap it again to go", but a second tap did nothing. | A second tap walks the drawn way. |
| Town scrolling | A swipe that started on a card did not scroll the page. | Cards pass the press to the scroll area. Nobody has tested the swipe on a touchscreen. |
| After a battle | Continue took 4 to 6 seconds to show the map, with no sign of progress. | The button now reads "Returning to the map…" at once. The wait itself may come from the emulator's software renderer. Time it on a phone. |
| Cutouts | With a hole or a tall cutout, in both landscape directions, a black band covered the cutout side and no control sat under it. | None. The corner overlay is untested. |
| Interruptions | A force-stop in the middle of an attack and in the middle of a dialogue resumed at the same point. The attack resolved once. | None. |
| System settings | Changing the Android font size, or the cutout overlay, closed the game. Continue restored day 6. | Open. See the handoff. |

The agent estimated 25 to 35 minutes for a first playthrough. This is an estimate from 8 days, 7 battles and about 60 dialogue pages, not a measurement. It is above the 15 to 25 minute target.

Pressing only Defend still won the mill, so a beginner may first meet the help offer at the breakwater.

Five reviewers read the battle, saved state, town, map and screen code. A second agent tried to refute each finding with a script. 32 findings were confirmed and 28 are fixed, each with a test that failed first. The fixes with the most effect on play:

- A save that names an unknown companion, ending, spell or skill is rejected instead of crashing the game.
- A counter-strike no longer uses up the Glimmer mark, which the spell text reserves for the player's next attack.
- New adventure asks before it replaces a finished adventure.
- A lantern scene ends on Fight or Not yet, so a dialogue tap cannot start the battle.
- The turn-order bar shows the next round at the end of a round.
- Help after a defeat no longer buys troops that the "Keep in town" share would hold back.

## Sound in version 0.3.0

David asked for a more orchestral score, for effects about 20% quieter, and for softer "dunking noises". No agent can hear audio, so all of this was judged from notation and measurements.

The six music tracks keep their themes, keys, lengths and loudness. Each now has between 16 and 21 parts, where it had 12 to 15: full string sections with a quiet solo layer under each, trumpets, trombones and tuba for the climaxes, bassoon, timpani rolls and cymbal swells. The map track has no heavy brass, because it plays longest. A reviewer agent measured the stems of the first version and found melodies covered by cellos, horns and percussion in 11 places. The revision gives each melody a margin of 2.5 to 4 dB over its accompaniment.

Every effect and sting plays 1.94 dB lower, which is 0.8 times the amplitude. The tap, footstep, building and defend sounds lost their pitched body and now use soft filtered noise with a rounded attack. They fall a further 4 to 5 dB in the range a phone speaker plays. A walk on the map plays about 3 footsteps a second, where it played 10.

David compares the two versions in `build/feedback/Sounds.html`, which `build/` keeps outside Git. Ask him whether tap and footstep are still audible on the phone, and whether they were the sounds he meant.

## Thea to the flotilla on version 0.3.0

A second Opus agent installed version code 3 over version code 2 on the emulator. The save survived, and New adventure asked before it replaced the finished adventure. Thea then travelled with Odile through the marsh and reached the flotilla ending on day 6 at level 5. She fought 4 battles and lost none.

Eleven of the twelve fixes from the first playtest worked on the device. Double taps 12, 250 and 500 ms apart picked no story choice, and a tap one second after the choices appeared did pick one. The twelfth, the wait after a battle, changed only its label. The map still appeared 4.3 to 6.5 seconds after the tap. The emulator renders in software, so a phone may be faster.

The agent captured the device audio to a file. The title, map, town and battle music each started and looped with no gap. With the music muted, 12 button taps had a median level of -47.9 dBFS and a peak of -25.8 dBFS. The music measured -26 to -30 dBFS. A walk of 10 tiles played 2 footsteps. Nobody has listened on a phone speaker.

One new defect appeared. A double tap near the top edge of the dialogue box pressed Fight on the panel that the first tap opened. Version 0.3.1 makes both buttons wait 0.6 s.

Two reviewers then checked the fix commits for side effects. One built 4,040 saves from four earlier builds, 2,704 of them in the middle of a battle. Every save loaded in version 0.3.0. The changed Glimmer rule made 467 of the mid-battle saves replay differently, and 8 changed their outcome. A battle now records its mark rule, and a battle saved by an earlier build replays under the rule it was played with. The other two regressions were on the map: Goal could walk after the player had looked elsewhere, and a hint named a hidden button. All three are fixed with tests.

Version 0.3.1 installed over 0.3.0 on the emulator, drew the title and opened the save with Continue.

## Version 0.4.0: pictures, a change of day and nine tracks

David played version 0.3.1 and asked for six changes on 22 December: pictures and clearer benefits for the town buildings, a transition between days, a thumbnail for each unit, a thin green dotted outline of the hero's reach, at most three pages of story before the player controls the hero, and two or three music tracks for each mode. He also asked for a more fun game in general, and he praised the lanterns and the combat.

Twenty-four Opus agents built, reviewed and tested the changes in three rounds. Each agent worked in its own worktree. Reviewers read each round of work, and a second set of agents fixed each confirmed defect with a test. `game/tests/run.sh` passed 427 tests at `aae224f`.

An Opus agent played the signed 0.4.0 build from `8f7e6b6` on the emulator. The build installed over 0.3.1, and Continue opened the 0.3.1 save on day 4. Thea with Bram reached the beacon ending on day 8 at level 6 after 6 battles, with no crash. Wren with Odile took the marsh path, guessed the ledger correctly and met Callum on day 5. The agent did not play the Wren run to its ending.

| Check | What happened |
| --- | --- |
| Opening | Begin and three story pages gave control of the hero, for both heroes. |
| Town | Each building card showed a picture, a benefit icon with a number, the cost and what is missing. A swipe that started on a picture scrolled the list. Building the Briar Range made 6 Briar Scouts ready at once. |
| Change of day | A plain night took about 1.5 s. A morning with news took 3.7 to 4.0 s. A tap ended it. The report showed the day, the gold, new recruits as unit tiles and a picture for each new building. |
| Reach outline | The green dotted outline drew around the tiles the hero can reach. With many moves most of the outline ran along or past the edge of the view. |
| Lantern moment | The view glided to the lantern, the flame grew and the district lit. It took about 2 s. A tap during it gave no order on the map. |
| Battle result | The result showed unit pictures with losses in red, an XP bar and "Level up!". |
| Interruptions | Home and force-stop during the change of day, the lantern moment and a battle result lost no progress. |
| Music | The agent matched a capture of the device audio against the 12 music files. The right track played each time. The map music crossfaded at the river and at the cliffs with no gap. The shore battle track fell inside an audio failure of the emulator and was not captured. |

The playtest found no new defect and seven weaknesses. Three reviewers then read the same commit and confirmed nine defects. All nine are fixed in `aae224f`, each with a test: a toast hidden under the level-up panel, a journal line, a line in Hester's ending, a sidebar lantern that lit before its moment, a level-up card that took a double tap, a tap loop with reduced motion, a morning report with no dwelling picture, a tap on the needs row, and a reach outline that enclosed tiles the hero cannot reach. The same commit removes an engine error that the log showed about 3 seconds after Begin.

The final APK from `aae224f` then ran on the emulator for a short check only. It installed, drew the title, gave control after three pages, showed the outline and the sidebar icons, and opened the town with its building cards. The device log showed no error from the game. Nobody has played the final APK past the first town visit.

Nobody has listened to the six new tracks. The composers judged them from notation and loudness measurements. The six earlier tracks, the effects and the stings are byte for byte the files of 0.3.1. David auditions the new tracks in `build/feedback/Music-0.4.html`.

No real phone has run any version. Nobody has run the Windows build.

## Version 0.5.0: Astra's review, picture tabs and two emulator playtests

David saw version 0.4.0 on 23 December. He kept the town pictures, the change of day, the level-up cards and the recap. He asked for five changes: remove the green reach outline, rebuild the Steward, Troops and Hero tabs as picture cards like the Buildings tab, shuffle the music on each town visit and each new area, make the `map` and `town` tracks more orchestral, and have an Astra 6.3 agent assess the music and the gameplay.

Astra 6.3 reworked four tracks and played 0.4.0 on the emulator to the beacon ending. It ranked 18 changes, which are in `build/review/astra-assessment/report.md`. Opus agents built all 18, and a second agent reviewed each branch and fixed what it confirmed. The largest is Auto-send on the road: with Auto-send on, hired troops join when the hero passes a signal post or Saltmere.

**First playtest, on an interim build from `29140eb`.** An Opus agent played for about 60 minutes on the Pixel 6a emulator. The build installed over 0.4.0. Thea with Bram reached the beacon ending on day 8 with Auto-build, Auto-hire and Auto-send on. Wren with Odile reached the flotilla ending on day 6 with the three switches off. The game did not crash and lost no progress, and the log showed no fatal signal, no ANR and no exception from the game. The agent reported 22 findings (`build/review/playtest-0.5.0/report.json`). Three implementers fixed 18 of them, and three reviewers checked the fixes and added eight fixes of their own.

**Retest, on the build from `3152307`.** A second Opus agent replayed each fixed finding on the emulator (`build/review/retest-0.5.0/report.json`). It continued the earlier save to its ending, played a new Wren adventure from day 1 to the beacon ending on day 9, and started a Thea adventure. Its verdict was "Yes, I would give version 0.5.0 to a beginner tomorrow. Nothing has to change first." The log showed no error from the game.

| Finding | Result on the emulator |
| --- | --- |
| F01 A tap through a candle memory declined the hearth | Fixed. The choices sit above the story box, and late taps on the box chose nothing. |
| F03 The candles stayed blue at the ending | Fixed in both endings. The candles on the map, the families page and the recap show gold. |
| F04 A tap on "Begin as Wren" seemed lost | Fixed. The button reads "Setting out…" at once, and a second tap did not skip the first page. |
| F05 The Quay Guard card repeated a line | Fixed. |
| F06 The saved level-up page overlapped the recap | Fixed. |
| F07 A "+N" badge stayed after the night | Fixed. |
| F08 The morning report was lost on Home or a stop | Partly fixed. The report came back after Home, and after a stop on a normal night with news. It did not come back after a stop on a "Camp and walk on" night or on a night that brought only gold. |
| F09 Extra taps after a scene planned a walk | Fixed after the intro and the Mote scene. Not replayed after the market scene. |
| F10 The disabled send button gave no advice | Partly fixed. The card says where the hero must stand. The hero's first tile still does not count as Saltmere's gate. |
| F11 Build and Hire all spent on one tap | Fixed. Each purchase takes two taps, and the list keeps its place. |
| F12 No feedback after a send | Fixed. |
| F13 The goal line moved on before the candle answer | Fixed. |
| F14 Auto-send left troops at the hero's camp | Fixed. The troops joined at dawn with a card. |
| F15 "Rest anyway" stayed armed | Fixed, also with Android Back. |
| F16 Labels far from their cause | Fixed. |
| F17 The Goal preview showed only fog | Fixed. |
| F18 Pictures that looked tappable | Fixed for the spell pictures. The Swap control on the Hero tab was not tapped. |
| F19 A level-up raised mana with no word | Fixed. The card says "+N mana now", and the number matched the change. |

The retest reported six new points. Two are fixed in `6879354`, each checked by the coordinator on the emulator with the final package: a Goal tap on the morning after a preview walked at once, and an armed Build button went back to normal after 4 seconds. Goal now starts each day unarmed, and the button waits 8 seconds. Four stay open: the morning report after a stop on a journey night, a "+8" badge on the hero's row of the Troops tab while the send is disabled, a saved level-up at the ending that only a gold dot on View hero marks, and one line of Old Callum's that the tester read as a mistake. The line is "Thank you for seeing through me", and it shows only when the player guessed that Callum kept the ledger, so it means what it says.

**The final package.** `game/tests/run.sh` passed 578 tests at `6879354`. `tools/android-build.sh --ref HEAD` built the signed APK from that commit and all 14 checks passed. Its SHA-256 starts `aebd2198`. `tools/desktop-build.sh --ref HEAD` built the Mac and Windows archives and all 17 checks passed. The coordinator installed the final APK over the retest build on the emulator. Continue opened the save, a Goal tap after a night showed the way and did not walk, a swipe on the Buildings list bought nothing, and a Build bought on a second tap about 6 seconds after the first. The log showed no error from the game. Nobody has played the final APK further than that.

Four findings of the first playtest were not fixed. F02: the first Continue after the install over 0.4.0 said that the latest save was damaged and loaded the save before it. The damaged file was empty and dated 23 December 22:33, before that install. The coordinator infers that an earlier playtest stopped the emulator with `adb emu kill` just after a save, and that the kill acted as a power cut. Nobody reproduced it. F20: Quick combat lost both Hillrunners in Wren's first fight, in both playtests. F21: the stacks overlap when enemies crowd the moths. F22: the mill battle uses the glade background.

Nobody has heard the reworked tracks in the game on a phone speaker. Astra judged them from mono excerpts and loudness measurements. David auditions them in `build/feedback/Music-0.5.html`. The effects and the stings are unchanged since 0.3.1.

No real phone has run any version. Nobody has run the Windows build.

## After 0.5.0: David's phone playtest and the open points

**David's playtest on his phone, 24 December 2026.** David played version 0.5.0 as Thea for at least 10 to 15 minutes. He said that it is "a lot better". He likes the shorter start, the combat, the town panes, the story, Thea, and building several buildings on one day. He found the scroll "a bit framey". The phone "gets quite warm" after about 10 or 15 minutes. The music still sounds synthetic to him, and he asked for "less synthwave and more acoustic". He asked for full-screen Buildings, Troops and Hero tabs, a garrison strip on every tab, more pickups and experience on the map, more enemy camps that guard resource points, and more resource types, "especially for higher-tier units". He named the resource types as the top priority and performance as the second. He reported no crash. The coordinator did not ask which phone he used or how far he played.

**The open points.** The points that the 0.5.0 playtests left open were worked on in `agent/open-points`. The tests and the pictures ran on a Mac. Pictures are in `build/review/open-points/shots/` at 1600, 1560 and 1280 by 720, and at 1600 by 720 with a simulated cutout on the left and on the right. The balance runs are in `build/review/open-points/balance/`.

| Open point | What changed | How it was checked |
| --- | --- | --- |
| F10: troops hired on day 1 could not join at the start | The hero counts as at Saltmere within two tiles of the town, so the start tile counts. The Town button and the town hint use the same distance. | A new test hires troops on day 1 and calls them at the start tile. The balance simulator gave the same result in all 1,440 runs before and after. Not checked on a device. |
| F08: the morning report was lost after a stop on a "Camp and walk on" night or a gold-only night | A stop at any time before the next save now shows the report again once on Continue. Before, the report counted as seen when it closed, so a stop during the walk that followed lost it. A saved level-up now opens first and the report follows it. | New tests stop the game just after the report on an End day night and on a "Camp and walk on" night, both with gold only, and after a level-up. Each report shows once. Not checked on a device. |
| A planned journey was forgotten when the app restarted | The save keeps the journey under the new key `journey`. An older save has no key and loads with no journey, as before. Continue shows the route again if the way is still open, and the hint line names the button that the sidebar shows. A journey that the player cancels is saved as cancelled. | Tests plan a journey, continue, walk on to the goal, cancel a journey before a stop, and load damaged keys. Old saves in `game/tests/old_saves/` load. Not checked on a device. |
| F20: Quick combat lost both Hillrunners in Wren's first fight | For the first three rounds, a melee stack of the player's that has no enemy in reach moves to cells that no enemy melee stack can strike on its next turn, when such a cell is as close as any. It also counts walking steps round obstacles when it closes in. The combat rules and the enemy's choices did not change. A battle saved by an older build keeps the old choices, through the new battle key `quick_rules`. | Over 5,904 battles taken from the simulator's campaigns, every fight won at least as often as before and lost less in total. Battle by battle, a review of 936 battles from seeds 1 to 4 found that 24 of 208 battles at the mill lantern and 8 of 208 at the breakwater lost more health, at most 56 more, while no battle lost more Lantern Moths. At the glade the health lost fell from 15,444 to 1,404, and Hillrunners lost fell from 858 to 78. At the market it fell from 47,492 to 22,064. The three guard fights that the simulator skips also lost less. In the campaigns, no play style did worse. With Wren, the two styles that lost most often went from 20 defeats in 48 runs to 4. Wren's runs that never visit the town reached the ending 46 times in 48, up from 33. Not checked on a device. |
| F22: the mill battle used the glade's background | The mill road and the mill lantern draw the meadow mirrored, with the mill on the far bank, a gold tint and a well among the obstacles. | A test checks the field of each battle. Pictures `f22_*`. Not checked on a device. |
| F21: the counts were hard to read when enemies crowded the moths | When a stack stands next to the front of another stack in the same row and the back is free, the count plate moves to the back corner. Two plates that met between the stacks now stand about half a hex apart, or a whole hex when both stacks have a free back side. | A test places two stacks face to face. Before the change their plates were 7 px apart, and after it 87 px. Pictures `f21_*`. Not checked on a device. |
| The candle row in the sidebar kept unseen candles grey at the ending | At the ending every candle in the row burns gold, as on the map. During the homecoming the row waits, as the map does, for the page that turns the candles gold. | Tests and the pictures `ending_sidebar_candles` and `build/review/open-points-fix/after_*/homecoming_*`. Not checked on a device. |
| A level-up that waited at the ending was marked only by a gold dot on View hero | The words "Level-up waiting" stand beside View hero. The button keeps its height, so the page still fits. | A test at the three widths and the picture `ending_level_up_waiting`. Not checked on a device. |
| The goal line named the market while the first lantern moment still played | No change. Version 0.5.0 already hides the goal line and the hint line during a lantern scene and the lantern moment, and a test checks it. | The picture `first_lantern_moment` shows the map during the moment with no goal line. Not checked on a device. |
| The Lantern Moths had no ally frame in battle | No change. In 0.5.0 the moths already have a player-coloured tile in the turn order, a blue count plate and a gold ward shield. | The pictures `f21_*`. Not checked on a device. |
| "Hester lit N hearths" shows at the top of the map, not at the houses | No change. The message is a toast. Showing it at the houses needs a new label on the map, which is not a small change. | Not checked. |
| A test run once ended with "ERROR: 8 resources still in use at exit" | The cause is likely, not proven: the error appears when a sound playback is still held at exit. Each runner waits at most 0.5 s for the engine to free them, and under a heavy load it can need longer. A runner now waits two more seconds when that happens. | Eight sound runs in parallel did not repeat the error. With the wait cut to zero in a scratch copy, the error appeared, and the extra wait removed it. Shot scripts that quit without releasing the sound showed the same error. Not checked on a device. |

These points were not worked on and stay open: the game closes when the Android font size changes while it runs; Android Back does nothing on the defeat panel; for 3 seconds after a scene, a tap on the lower middle of the map does nothing; the third lantern has no sound of its own; a building that the last build unlocked stays under "Needs another building first" until the Buildings tab opens again; and a "+N" badge shows on the hero's row of the Troops tab while the send is disabled.

## Version 0.6.0: materials, guarded sites, a full-screen town and lower power use

**What the build holds.** Version 0.6.0 (version code 7) was built from `7579706`. Its SHA-256 starts `6355248c`. It adds three materials: timber, stone and bell bronze. A new game starts with 4, 4 and 1. A sawmill, a quarry and a bell foundry each stand behind an enemy camp, and nine finds lie on the map, three of them log pages. The sidebar has a material row that opens a panel, and the Moonlit Market sells materials. The town tabs fill the screen, with a garrison strip under each one, and the Troops strip holds Keep in town, Send and Auto-send. The spellbook fills the screen and marks a new spell in gold. The morning report names a material that Hester waits for and counts the days to new recruits. Battles have a painted mill field, forecast pills, and one line per spell on the level-up cards. The defeat panel names the help. On the map there are painted stalls, a tap guard after a dialogue, a detour hint with a number, and the homecoming boat. For power, the game caps at 60 frames per second, drops to 30 at rest, and stops drawing after a minute with no touch, and the ground and the objects move together in a drag.

**The playtest, on the interim package.** An Opus agent played for about 77 minutes on the Pixel 6a emulator, which draws in software and has no sound. The package installed over 0.5.0 with `adb install -r`. Continue on the 0.5.0 save said that the latest save was damaged and loaded the save before it, as in the 0.5.0 retest. The agent then played a new adventure as Wren with Bram, the pair that earlier testers used least, to the flotilla ending on day 12 at level 7, with 10 battles won, 4 of 4 hearths and 3 of 4 memories. It claimed all three sites, took the three log pages, bought bell bronze at the market and hired with it, and used Keep in town, Send and Auto-send. Last, it started a Thea adventure with Auto-build on and the reserve at 0, and ended days until the day 7 report said "Hester waits for 1 timber for the Seaside Inn." The game did not crash and lost no progress, and the log showed no ERROR or SCRIPT ERROR line from the game. The report, 363 screenshots, the action log and the log are in `build/review/playtest-0.6.0/`.

| Check | Result on the emulator |
| --- | --- |
| Home after 70 s of rest | The battle came back at once. The map and the town came back, then showed one black frame about 2 s after the resume, also after only 5 s of rest (F03). |
| The first tap after 70 s with no touch | End day answered the first tap. |
| Frames at rest | The map drew 108 frames in the 10 s after a touch and none 72 to 82 s after it. The town drew 114 and none. The software renderer stays near 11 frames per second, so the 60 and 30 fps limits were not checked. |
| A drag | Trees, houses and the hero stayed on their ground in a screenshot taken during the drag. |
| Taps after a dialogue | Three taps on the last intro page planned no walk. The next tap on the map planned one. |
| Android Back | It closed the spellbook from the hero sheet, the Hero tab and the battle. On the Hero tab it went to the Steward tab. On the material panel it failed (F01). The defeat panel was not reached. |

| Finding | Severity | What the agent saw |
| --- | --- | --- |
| F01 Back does not close the gold and materials panel | Important | On the map, Back opened the Menu over the panel, and a second Back left the panel open. In the town, Back closed the whole town. The panel is a child of the map or the town screen, and `main.gd` looks for the "closable" mark only on its own top child. |
| F02 A tap on a candle's flame does nothing | Small | Three taps on the Quill candle's flame did nothing. A tap on the gold ring at its base opened it. |
| F03 A black frame after Home | Small | One black frame about 2 s after each resume on the map and in the town, whether or not the map had been idle. It may be the emulator. |
| F04 The morning news is cut off | Small | When the detour hint took the first line, the news line ended with "Hester built". |
| F05 The claim toast of a site was hard to read | Small | Taken 3 to 4 s after Continue, the toast that names the foundry's daily bronze was almost transparent. The emulator is slow to open the map, so a phone may show it longer. |
| F06 The Steward card and the report differ | Small | The report said that Hester waits for timber for the Seaside Inn. The Steward card showed the Harbour Granary with "450 more gold needed". |
| F07 A route hint stays after its route is gone | Small | After a tap on a candle cleared the route, the hint line still said "Walk here: 10 moves". |
| F08 The 0.5.0 save opened as damaged | Small | The latest save was not complete JSON, and the save before it loaded with the start stock of materials. The 0.5.0 retest traced the same message to an earlier `adb emu kill`. The agent could not read the file, so the upgrade is not ruled out. |

The agent liked the material panel, which says where each material comes from, the building cards that say "1 more bell bronze needed" with a Buy button, the site panels that say what a site sends each morning, the gold mark on a new spell, the forecast pills, the detour hint with its number, and the homecoming with the boats and the moth lights.

**Not checked.** The defeat panel and Android Back on it, because the agent lost no battle and the battle has no retreat. The 60 and 30 fps limits. Sound. A real phone, its heat and its battery. The Defence and Magic plans with materials. The relic lamp, the Pell candle, the harbour scholar, Odile and the marsh path. A change of the Android font size. Whether the 0.5.0 save was damaged before the upgrade.

**Verdict.** "Yes, I would give version 0.6.0 to a beginner tomorrow." Nothing blocks a beginner. F01 should be fixed first if there is time, because the materials are the main new feature and Back is how many Android players close a panel. The panel's Close button works, so a beginner is not stuck.

**The retest, on the final package.** The final package is version 0.6.0, version code 7, built from `604c570`. Its SHA-256 starts `1afc2d04`. The agent installed it over the interim package with `adb install -r`, which printed "Performing Streamed Install" and "Success". After the install, `dumpsys package` showed versionName 0.6.0 and versionCode 7. Continue opened the Thea save from the first playtest on day 7, with no message about a damaged save.

An Opus agent played for about 21 minutes on the same Pixel 6a emulator. In the Thea save, which has Auto-build on and the reserve at 0, it ended day 7, opened the town, and tried the gold and materials panel with Back. It also tapped the top of a candle and of a signal post. It then started a new adventure as Wren with the three opening pages. It won the sawmill camp, the glade wisps and the market lantern with Quick combat, and so opened the Moonlit Market on day 3. It recorded each return from Home with `adb shell screenrecord` and measured the brightness of each recorded frame. It counted the frames of the game's layer with `dumpsys SurfaceFlinger --latency`. The game did not crash and lost no progress. The log has no ERROR or SCRIPT ERROR line from the game. The screenshots, the recordings, the action log and the log are in `build/review/retest-0.6.0/`. The numbers in brackets below are screenshot numbers in its `shots/` folder.

| Check | Result | What the agent saw |
| --- | --- | --- |
| F01 Back on the gold and materials panel | Pass | On the map, Back closed the panel and nothing else (010, 011). In the town, Back closed the panel and the Steward tab stayed open (030, 031). At the market, Back closed the panel too (158). |
| F02 A tap on the top of an object | Pass | One tap on the Arden candle's flame, 8 moves away, planned the way to the candle (061). With the hero at the candle, one tap on the flame opened the candle's question (072). One tap on the horn at the top of a signal post planned the way to it (075). One tap on Mote's wings opened Mote (133). |
| F03 Black frames after Home | Fail on the emulator | After each return, the recording is black for a while: from 1.24 to 2.85 s in the town, and from 1.27 to 3.63 s on the map (041b, 054b). The black comes while the screen turns from the upright home screen back to the game, before the game's first frame. After that first frame, no frame was black for the rest of the recording, 6.2 s in the town and 5.4 s on the map. The first playtest's screenshots show the same order. A try with the emulator's rotation locked to landscape changed nothing, because the home screen stayed upright. |
| F03 Frames at rest after a return | Pass | With no touch after the return, the map drew 72 frames in the first 10 s and 0 frames from 72 to 82 s. |
| F04 The news line under a detour hint | Not checked | No detour hint showed on a morning with a building, a hire and a material. |
| F05 The claim toast of a site | Pass | After the sawmill win, the map showed within 1.1 s of Continue. The toast "+2 timber. Sawmill works for Saltmere: +2 each morning." was clear in the screenshots from about 1.5, 3 and 5 s after the map showed (100-04, 100-07, 100-10). It was fading about 5.5 s after the map showed (100-11). |
| F06 The Steward card and the morning report | Pass | The day 8 report said "Hester waits for 1 timber and 1 stone for the Harbour Granary." (021). The Steward card showed the Harbour Granary with "Needs materials" and "1 more timber needed" (023). The card's line names only the timber. Its price badge shows the timber and the stone in red. |
| F07 The hint line after a route clears | Pass | The agent planned a route ("Walk here: 6 moves"), then tapped the candle at the hero. The question opened and the route went. After Leave it, the hint line said "Tap a place to see the way. Tap it again to go." (070, 072, 073). |
| Screen sleep | Pass | `adb shell dumpsys window \| grep -i KEEP_SCREEN_ON` found nothing. The game window's flags are LAYOUT_IN_SCREEN, LAYOUT_INSET_DECOR, TURN_SCREEN_ON, SPLIT_TOUCH, HARDWARE_ACCELERATED and DRAWS_SYSTEM_BAR_BACKGROUNDS. In `dumpsys power`, the only wake lock was a partial "AudioMix" lock that the audio server holds for the game. A partial lock keeps the processor awake, not the screen. The emulator stays awake while it is plugged in, so the agent could not watch the screen go dark. |
| The reserve question at the Moonlit Market | Pass | With 750 gold and a reserve of 500, one tap on the bell bronze Buy button opened "Use your reserve?" with the exact amounts (154). With 400 gold, a tap on the timber Buy button opened the question again, and Back closed it and bought nothing (156, 157). |
| Smoke | Pass | The title, the three opening pages, the sawmill battle, the Steward tab at half screen, the Buildings, Troops and Hero tabs at full screen, and the spellbook at full screen from the battle and the Hero tab all showed correctly. Back closed the spellbook each time. The agent saw no cut or unreadable text. |

**A new finding: the reserve question can be passed by habit.** A normal purchase at the market takes two taps. The first tap shows "Tap again · 350 gold" and the second tap buys (151, 152). When a purchase would use the reserve, the first tap opens the reserve question instead. For bell bronze, the question's "Buy anyway" button lies where the Buy button was. The agent's second tap, meant as the usual confirm, landed on "Buy anyway" and spent 100 gold of the reserve (154, 155). The timber and stone buttons sit higher, so a second tap on them does not reach "Buy anyway". The agent rates this small, because the question shows the exact amounts and the gold loss is a purchase that the player had already started.

**Not checked in the retest.** The agent did not check F04, because no detour hint came on a busy morning. It did not see a claim toast wait for a level-up page, because the sawmill win gave no level-up. It did not tap the Quill candle at the harbour, because the new game did not reach it. It could not watch the screen go dark, because the emulator stays awake. It did not see the defeat panel, because it lost no battle. It did not check the 60 and 30 fps limits or the sound. Nobody has checked whether the black frames after Home also show on a real phone.

**Verdict of the retest.** "Yes, I would give this package to a beginner tomorrow, because each fix that the emulator can show works, nothing crashed or lost progress, and the black screen after a return lasts about 2 seconds and then the game shows correctly."

**David's phone, 24 December.** After he received the 0.6.0 install files, David wrote: "It's been running on my phone for about 15-20 minutes with no problems." He is happy with the music. He did not name the version or the phone. On 25 December he added: "No, it didn't get warm this time." Version 0.5.0 had warmed his phone after about 10 or 15 minutes. He did not say whether the scroll was smooth or whether a black screen showed after Home. Those two checks stay open.
