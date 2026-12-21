# The Three Lanterns | Campaign handoff

The Three Lanterns is an original, offline fantasy adventure for Christmas 2026. Restore Saltmere with one hero and a companion. The first release targets Android phones in landscape. Finish this story before adding more maps.

## Resume here

**22 December 2026, Brisbane.** The latest checkpoint on `agent/three-lanterns-build` is `backup/04-painted-campaign` at `74b43dd`. This includes the game, the original art and audio, and the Android builder. The next milestone is to finish both stories on the emulator, check the new controls with simulated cutouts and package a tested release.

1. Run `git status -sb` and `git log -6 --oneline --decorate`. Preserve anyone else's uncommitted work.
2. Check which work below still has an active owner before editing.
3. Run the available game tests and play the last working build before adding features.
4. Update this section with the last verified build, open defects and next action after each milestone.

### Plan and progress

| Stage | Status | Evidence or next step |
| --- | --- | --- |
| 1. Reference review | Complete | The [offline comparison viewer](tools/reference.html) passed checks for 16 images and 19 video bookmarks. See the capture index below. |
| 2. Campaign design | Agreed direction | David confirmed the device, story, controls and rules below. The title, character names and encounters are working designs. |
| 3. Game rules | Playable | 46 game tests and 7 battle screen tests passed in the combined development build. The second suite reported leaked audio streams on shutdown. |
| 4. Android packaging | Verified on emulator | The signed APK passed 14 checks and opened in airplane mode. The Pixel 6a profile needs OpenGL ES in this emulator. Vulkan started with a black screen. See [Android builds](tools/android-README.md). |
| 5. Art and controls | In progress | The adventure map, mounted heroes and three battlefields are in Git. Town, sidebar, story, sound transitions and presentation are in development. |
| 6. First adventure | In playtest | Thea reached and won the market fight on the emulator. I stopped the app during the first battle. Continue restored the next decision and the correct mana. Test interruptions at lanterns and the ending next. |
| 7. Balance and delivery | In progress | All 96 beginner simulations reached the ending after adjusting support magic, protection and reinforcements. No run lost more than two fights. These runs used scripted choices. A first-time player has yet to test them. |

### Work in progress

The narrative developer owns the story, companion dialogue, home preparations, rewards and interrupted decisions. Separate developers are testing the town view, travel controls and audio transitions in temporary copies. The coordinator integrates these patches, reviews captures and runs Android tests. Preserve uncommitted desktop build tools, town art and fonts.

The playtests exposed three defects worth checking on any new build. The battle confirmation could close the app, the chest could postpone a level-up until restart, and two panels could appear together after the first lantern. See [the playtest record](docs/PLAYTEST.md).

### Local recovery

The repository started empty. GitHub rejected the push from the active SSH account. David asked for signed local commits and backup branches. Leave SSH credentials alone. Run `git branch --list 'backup/*' -vv` to see the brief, rules, first playable UI and later checkpoints. Keep working on the development branch.

The toolchain lives outside the repository under `~/.local/share/three-lanterns-toolchain/`. The Godot executable is `Godot.app/Contents/MacOS/Godot` there. David accepted Google's Android SDK terms and authorised local SDK and emulator setup. The dedicated Android 36 test device is `LanternPixel6a` on `emulator-5580`. Preserve the existing release key and password folder at `~/.local/share/three-lanterns-signing/`. Never commit that folder.

## Decisions from David

- Make the world self-contained. Leave personal dedications and references to the couple out of the story.
- Keep the adventure map familiar. David usually gives the army to one hero and levels that hero to unlock stronger spells. Let her keep that army together.
- Put the largest changes into town automation and combat. Keep exploration, roleplay and levelling under the player's control.
- Favour a casual pace and understandable consequences. Borrow selected ideas from D&D 5.5e. Retain tactical battles between groups of creatures.
- Design for landscape on her Google Pixel 6a first and his Samsung Galaxy A55 5G second. Use the Mac for development. Preserve a route to Windows.
- Enable automatic building and recruitment from the start. Keep a gold reserve. Let the player change the town plan at any time.
- In the first adventure, only melee attacks can trigger retaliation. Moving past or away from an enemy is safe. This decision supersedes the movement reactions suggested in the recordings.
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
| 3 | Town steward | Start with automatic building and recruitment. Show the next building, benefit, cost and reason. Offer plans the player can change at any time. Protect the reserve across both purchases. Keep story choices manual. |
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

Use Claude Opus 5.5 for implementation and Claude Fable 5.2 on high effort for design decisions. Give each agent the relevant capture times and the latest decisions. Review the results against the actual media. The full-resolution battle opening resolves a thumbnail miscount and the audio confirms the importance of morale and luck.

Use short signed commits on a dedicated branch. Read the user's agent identity instructions before committing. Verify each signature and create local backup branches while remote access is unavailable. Keep source recordings, private keys and local transcripts out of Git.

Keep a short playtest log and update the priorities above as evidence changes. Record the next unresolved decision, the last build that ran and any untested device assumptions here.
