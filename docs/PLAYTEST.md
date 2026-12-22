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
