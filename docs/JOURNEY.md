# How The Three Lanterns was made

This is the log of how the game was made and a guide for the next one. It records what David asked for, how the agents built it, what changed his mind, and what to do differently.

If you are starting a new game, read these three parts first:

1. [The taste guide](#the-taste-guide) says what David likes, with his words as evidence.
2. [Lessons for the next game](#lessons-for-the-next-game) says how to work.
3. [Start the next game](#start-the-next-game) is a checklist and a list of what you can reuse.

The quotations are David's own words from his messages. Where this log explains why something happened, it says whether the reason was measured or is a judgement. [The handoff](../HANDOFF.md) holds the current state, and [the playtest record](PLAYTEST.md) holds the test results.

## In short

David supplied screenshots, narrated recordings and a brief. AI agents built the game and tested it, and David played versions of it and answered in his own words. The first commit is from 00:01 on 22 December 2026. Version 0.6.0 was finished at 19:05 on 24 December, about 67 hours later. That time includes pauses, because the OpenAI models ran out of quota several times on the first day.

| Version | Finished | Tests passed | What it added |
| --- | --- | --- | --- |
| First playable | 22 Dec, 00:48 | 30 | Title, map, battles, town and story, playable but plain |
| 0.3.1 | 22 Dec, 15:19 | 295 | Painted map, manual town, spellbook, two endings, orchestral score, quieter effects |
| 0.4.0 | 23 Dec, 02:39 | 427 | Pictures in the town, a change of day, a three-page opening, nine tracks for the map, town and battles |
| 0.5.0 | 24 Dec, 04:19 | 578 | Every town tab as picture cards, shuffled music, 18 changes from an outside review |
| 0.6.0 | 24 Dec, 19:05 | 735 | Materials and guarded sites, full-screen town pages, lower power use, recorded instruments |

David's verdict on the last round: "This is excellent. I can't fault you. This has gone really well."

## The log

### 1. From a remake to an original game

The first brief asked for a remake of a turn-based strategy game from the late 1990s that David loves. It came with 16 screenshots and four narrated recordings, almost 14 minutes in total. In the recordings, David said what he valued and what annoyed him.

The plan kept the genre and its kind of play, and made everything else new. The game has its own world, story, names, creatures, paintings and music. The recordings became a list of things that David values, with a time stamp for each one: strong spells, visible morale and luck, short enemy turns, and town work that can be delegated.

Four decisions from that first night never changed:

- One complete adventure with an ending comes before more maps.
- The phone comes first, in landscape. Windows and Mac are extra.
- The player keeps one hero and one army.
- The world is self-contained. No personal references go into the story.

**Lesson.** Ask for recordings with narration. They gave the agents reasons, not only pictures.

### 2. The first playable version

The rules came first, with tests and without any graphics. The screens came after them. The same rules later ran thousands of simulated adventures, because they never needed a screen.

The first real run on the emulator found faults that no test had found:

- The package passed every check and then showed a black screen. A different renderer fixed it.
- Hero names wrapped at one letter per line.
- The game closed when the player tapped Fight for the first time.

A simulator then played 48 adventures for each hero as a beginner. Only 12% of Wren's runs and 60% of Thea's reached the ending. Wren had no damage spell, so Quick combat ignored her magic. After the fix, all 96 beginner runs reached the ending.

**Lesson.** Passing checks do not show that a game can be played. Look at a real frame, and simulate a beginner before you call a game easy.

### 3. Automation, but not by default

The first plan switched on automatic building and hiring, because David had asked for less micromanagement. When he asked for the first gameplay video, he changed the decision: "I'd like to make sure the automation is not default_on, so you're micromanaging by default, but you can easily and clearly configure or turn on some automation."

The town now starts in manual mode. Hester, the steward, has three separate switches: build, hire and send. She never spends the reserve.

David also saw the first video of the game here: "I really like the combat system, and the ability to speed it up is a real game-changer." The clip seemed silent to him. The live test windows had audio switched off, so the agents added a test chime to the settings.

**Lesson.** A wish for less micromanagement was a wish to choose what to delegate. It was not a wish to have the work done unasked.

### 4. The first sound feedback

David heard the score and asked for three things: more orchestral music, effects "maybe 20%" quieter, and softer "dunking noises", which felt "very similar to a lot of mobile games".

The effects became 20% lower in amplitude, and the knocking sounds were rebuilt as soft noise. That worked: "they're much better now, especially the map walking one." The music gained instruments and was still "a little bit too 8-bit". David then froze all sound work: "we're not going to change any of the sounds anymore."

The agents kept the freeze as a hard rule. From then on, only the music was reopened, and David approved one change to an effect.

**Lesson.** Record a freeze as a decision with a date, and ask before you touch what it covers.

### 5. Pictures before text (0.4.0)

David played 0.3.1 and gave the note that shaped the rest of the game: "More visuals you can rely on, rather than using text, would be a really useful addition." He also set a limit for the opening: "a maximum of 3 interactions (or pieces of information) before you can get control of your character".

The team added pictures for every building and unit, a visible change of day, picture cards for each level-up, and a picture recap at the ending. The opening went down to three pages, and hints during play teach the rest.

### 6. A feature that was asked for, built and removed (0.4.0 to 0.5.0)

David asked for a thin green dotted line around the area that the hero can reach in a day. It was built, tested and shipped in 0.4.0.

![The green dotted outline around the hero's reach in version 0.4.0](images/journey-reach-outline.jpg)

When he saw it, he asked to remove it: "I think it just adds clutter." He also gave the reason: "It's a 2D quadrant-based map, so it's always going to be blocky."

**Lesson.** Show a picture of an overlay before you build it fully. Here one mock-up could have saved a build, a review and a removal. When David asks to remove a feature, remove it and do not defend the work.

### 7. An outside opinion (0.5.0)

David asked for a second model to judge the music and the gameplay, and said: "I'm happy for you to use your judgment or defer to Astra's judgment as well."

Astra played the game to an ending and ranked 18 changes. The first was a real fault that the team had missed. The Auto-send switch promised to deliver troops, but they waited until the hero visited a signal post. After the fix, simulated beginners as Wren lost 4 battles in 48 runs, where they had lost 20. As Thea they lost 6, where they had lost 16.

Two emulator playtests followed. The first gave 22 findings, and 18 were fixed. One finding mattered most for a beginner: a single tap on "Build" or "Hire all" spent the gold. Every purchase in the town now takes two taps.

**Lesson.** The people who build a feature stop seeing it. Ask someone who did not build it to play to the end, and ask for a ranked list.

### 8. The first real phone (0.6.0)

David played 0.5.0 on his own phone. He reported two things that the emulator had not shown: "My phone gets quite warm playing this, even after about 10 or 15 minutes", and the map was "a bit framey when you scroll across".

He also set the order of work. More resource types came first and power use came second.

**Resources.** David named examples from an older game. The team designed three materials for this world instead: timber, stone and bell bronze. Astra wrote the design before anyone wrote code. While it read the old simulator runs, it found that none of 1,440 runs had ever built the Bell Tower. The strongest troops in the game were out of reach. The new design halved the tower's gold price and removed one requirement.

**Power.** A benchmark measured the game before and after on the test Mac, in a 1600 × 720 window:

| Measurement | Before | After |
| --- | --- | --- |
| Frames drawn each second with the map at rest | 120 | 30, then 0 a minute after the last touch |
| Frames drawn each second with a battle at rest | 120 | 30, then 0 a minute after the last touch |
| Scroll frames where the houses lagged behind the ground | 178 of 234 | 0 of 239 |
| Time to the first frame when the map opens again | 152 ms | 10 ms |

After the change, David ran the game for about 15 to 20 minutes and said: "No, it didn't get warm this time." The first two rows are the most likely reason, but this is a judgement. Nobody measured the temperature of a phone. The third row explains the "framey" scroll: the ground followed the finger on every frame, and the objects moved only 30 times a second.

**Lesson.** Play the first version on the real phone. Here the first run on a phone was version 0.5.0. A turn-based game has no reason to draw when nothing moves.

### 9. The town, three times

The Troops tab shows how a taste decision develops. In 0.4.0 it was a list with small pictures. David liked the Buildings tab more, so in 0.5.0 the Troops tab got the same picture cards. After he played on a phone, he asked for full-screen pages and a garrison strip.

| 0.4.0 | 0.5.0 | 0.6.0 |
| --- | --- | --- |
| ![Troops as a list](images/journey-troops-0.4.jpg) | ![Troops as picture cards on half the screen](images/journey-troops-0.5.jpg) | ![Troops as full-screen picture cards with a garrison strip](images/journey-troops-0.6.jpg) |

His final rule is short: "only the Steward tab should be half screen. Everything else should be full screen".

**Lesson.** When David likes one screen, use its pattern for the others without waiting for him to ask.

### 10. The music, four times

This was the longest thread, and it has the clearest lesson.

| Round | What changed | What David said |
| --- | --- | --- |
| 0.3.0 | More instruments, 16 to 21 parts for each track | "a little bit better", but "too 8-bit" |
| 0.4.0 | Six more tracks, led by strings | "I'm pretty happy with the tracks" |
| 0.5.0 | The map and town tracks reworked, and a shuffle | "seems a little better", but make it "less synthwave and more acoustic" |
| 0.6.0 | The same tunes, played with recordings of real instruments | "I'm really happy with the new music" |

The first three rounds changed the notes and the arrangement. The complaint was about the sound of the instruments, which came from one synthetic sound library. In the last round, Astra compared three versions of the same 30 seconds: a new mix, a recorded orchestra and a small recorded ensemble. The small ensemble sounded the least synthetic, and the tunes did not change at all.

**Lesson.** When David says that something sounds "8-bit" or synthetic, change the raw material first. Compare short samples before you redo a whole score.

### 11. The last checks

A tester played an interim 0.6.0 package on the emulator for 77 minutes and gave eight findings. Six were fixed. A reviewer then found two more faults in those fixes. One of them could have kept the phone drawing every frame after a return from the home screen, until the next return. That was the kind of waste that this round was meant to remove.

**Lesson.** Review the last small fixes as carefully as the large features.

## The taste guide

These are David's preferences, with the evidence for each. "Settled" means that he saw the result and liked it. "Accepted with 0.6.0" means that he accepted the whole version and did not name this part. Use them as the starting point for the next game, and ask again if the new game is for a different player.

### What the player sees

| Preference | Evidence | Status |
| --- | --- | --- |
| Show a picture and a number before a sentence. | "More visuals you can rely on, rather than using text" | Settled |
| Use picture cards with short descriptions for every list. | "a much better and more professional way to do it in a game" | Settled |
| Use the full screen for a page with choices. Keep the scenery for the one overview page. | "only the Steward tab should be half screen" | Accepted with 0.6.0 |
| Keep the map free of outlines and overlay lines. | "I think it just adds clutter" | Settled |
| Mark the end of a day. | "I'm really happy with the day transition as well." | Settled |
| Always show the state of the army and the garrison. | He asked for "a horizontal strip, about 20% of the vertical height" | Accepted with 0.6.0 |
| Celebrate growth and endings with pictures. | "The level-up cards are a really good idea too" | Settled |
| Group things by purpose, with a picture and two short sentences. | The spellbook: offensive, defensive, buffs, modifiers | Settled |

### How the game plays

| Preference | Evidence | Status |
| --- | --- | --- |
| Give control within three pages. Teach the rest with small hints. | "a maximum of 3 interactions" | Settled |
| Start in manual mode. Make automation easy to find and separate for each job. | "you're micromanaging by default" | Settled |
| Let the player speed up anything that repeats. | "the ability to speed it up is a real game-changer" | Settled |
| Keep tactical combat with wait, defend, spells and a visible turn order. | "The combat is excellent—very well done." | Settled. Do not change it without a reason. |
| Let the player build several things in one day. | "It was frustrating having to wait" in older games | Settled |
| Give reasons to leave the road: finds, camps and sites to claim. | It "increases how much attention you have to pay to the world" | Accepted with 0.6.0 |
| Keep the player safe from accidents: two taps to buy, no hidden costs. | Found by playtests, not asked for by David | He has not commented on it. |

### How the game sounds

| Preference | Evidence | Status |
| --- | --- | --- |
| Acoustic instruments, recorded and not synthetic. | "less synthwave and more acoustic (rather than that 8-bit feel)" | Settled |
| Several tracks for each place, in one style, shuffled. | "so it's not always the exact same track playing" | Settled |
| Quiet, soft effects without knocks or jingles. | The "dunking noises" are "really annoying and feel very similar to a lot of mobile games" | Frozen. He later called the sounds "pretty good". |

### What he wants from the world

David said that he likes the lanterns, the story and its premise, and Thea. The tone is warm and mysterious, with a small community to restore and choices that pay off at the end. In this game the enemies are spirits, storms and wild creatures, and nobody is a villain.

### How he decides

These are observations by the agents, not his words:

- **He decides when he sees it.** The outline, the town tabs and the automation all changed after he saw them. Give him something to look at early.
- **He describes a feeling, not a fix.** "Dunking", "framey" and "8-bit" each pointed at a real fault. The agents had to find the cause.
- **He sets an order of priority.** Follow it.
- **He is happy to delegate.** He allowed the agents to use their own judgement or Astra's on most details, and he kept the decisions about feel for himself.

## How the work was organised

### The roles

| Role | Who | What they did |
| --- | --- | --- |
| Director | David | The brief, the taste decisions, the order of work and the play on a real phone |
| Coordinator | Codex with Astra 6.3 on 22 December, then Claude Fable 5.2 | Split the work, wrote the briefs, merged the branches, kept the handoff |
| Builders, reviewers and testers | Claude Opus 5.5 | Code, tests, reviews and the emulator playtests |
| Music, paintings and second opinion | Astra 6.3 | The final score, the paintings for 0.6.0 and two ranked reviews |

The repository holds 410 commits up to version 0.6.0. Their trailers name Opus in 294, Fable in 83 and Astra in 33.

### The loop

Each round from 0.4.0 on followed the same steps:

1. David plays and writes down what he feels.
2. The coordinator writes his decisions into the handoff, with quotations and a date.
3. For a design question, an agent writes a short design before anyone writes code.
4. One agent builds each part in its own copy of the repository.
5. A second agent tries to prove that the work is wrong. It fixes what it can confirm and adds a test that failed before the fix.
6. The coordinator merges and runs every test.
7. An agent plays the real package on the emulator to an ending and reports findings with screenshots.
8. The findings go through steps 4 to 6 again, and another agent checks the fixes on the device.
9. David gets one file to install and a short list of things that only he can check.

### The tools that paid off

- **A balance simulator.** Different styles of player finish the whole adventure without a screen. It showed that the game was too hard for beginners, that Auto-send worked, and that nobody could reach the strongest troops.
- **Screenshot scripts.** They draw the same screens at three widths, so a reviewer can see a layout fault without playing.
- **A frame benchmark.** It turned "framey" into a number that a fix could improve.
- **A build that checks itself.** The Android build stops if one of 14 checks fails, and the desktop build has 17.
- **Old saves as tests.** Every update had to open the saves of earlier versions.

## Lessons for the next game

### Do again

1. **Write the rules before the screens.** Rules without graphics can be tested and simulated.
2. **Finish one small adventure first.** Every round improved a complete game, so there was always something to play.
3. **Keep decisions in one place with quotations.** The coordinator changed once and lost its context several times. The handoff carried the work across each time.
4. **Have someone else review every change.** Nearly every reviewed branch got a second branch with the reviewer's fixes.
5. **Say what nobody has checked.** Every report had this list. It told David exactly what to try on the phone.

### Do differently

1. **Test on the real phone in the first version.** Heat, scrolling and the character of the sound were all invisible on the emulator. The first run on a phone was version 0.5.0.
2. **Agree on the sound with 30-second samples.** Do this before anyone writes a full score.
3. **Show a mock-up for any new overlay or layout.** One picture is cheaper than a feature.
4. **Set a power budget on day one.** Cap the frame rate and stop drawing when nothing moves.
5. **Simulate the whole range of content early.** Check that a normal player can reach every building and every unit.
6. **Keep the state and the history apart.** The handoff grew to more than 60 KB, because each round added paragraphs and removed few. Keep the handoff to one page of current state, and move finished work into a log like this one.
7. **Keep the evidence in Git, or copy the findings.** The reviews, balance tables and test screenshots are in `build/review/`, which Git ignores. They exist only on the development Mac.
8. **Do not add tests at the end of a shared file from several branches.** This caused the same merge conflict again and again. Give each branch its own test file.

### Traps that cost time

- Before you stop the Android emulator, close the game with Home and wait 10 seconds. An immediate stop is the likely cause of an empty save file.
- The emulator draws at about 11 frames a second here. Do not judge speed on it.
- A quick second tap lands on whatever appears under the finger. Let new buttons wait 0.6 seconds before they take a tap.
- Godot closes the app on Android Back by default. Switch that off and handle Back on every screen.
- Check early that the repository accepts a push. Here the first push waited until 23 December for a working key.

## Start the next game

### Questions to ask first

1. Who plays it, on which phone, and for how long at a time?
2. What feeling must it give? Ask for two or three recordings with narration.
3. Which parts must the player control, and which may the game do for them?
4. Which 30-second music sample fits?
5. What must the first version prove?

### The first version

1. Write the rules and a simulator.
2. Build one place, one battle and one ending.
3. Install it on the real phone.
4. Check heat, scrolling, text size and sound there.
5. Ask for David's reaction before you add content.

### What can be reused

This table comes from reading the code. Nobody has built a second game from it yet.

| Part | How ready it is |
| --- | --- |
| `game/rules/hex.gd`, `game/rules/battle.gd` | Ready. The battle rules are separate from the story. |
| `game/rules/creatures.gd`, `progression.gd`, `materials.gd` | The structure is ready. Replace the tables. |
| `game/rules/town.gd` | One town and one steward. A second town needs new tables and a new design for more than one town. |
| `game/data/world.gd` | Replace it. It holds the map, the objects and the story of this adventure. |
| `game/autoload/game.gd` | Saves, backups and resume are ready. The story events of this adventure are mixed in and need to be separated. |
| `game/ui/` | The cards, the spellbook, the change of day and the garrison strip are good patterns. Many screens name Saltmere or its people directly. |
| `tools/` | The build scripts and the checks are ready. Change the name, the package ID and the icon. Decide which signing key to use. |
| `tools/score/` | The way to render recorded instruments is ready. Write new tunes. |

### Ideas for this series

These ideas come from David's messages and from the design notes. None of them is built.

- **A longer chapter with more towns and factions.** David sees the materials as the base for expansions. In 0.6.0 a player who claims the sawmill and the quarry ends with about 15 unused timber and 15 unused stone, so a longer campaign has room for more to buy.
- **A material for each kind of town.** David asked for special resources "for different towns". Lamp oil was designed for this game and left out, because too few buildings would use it.
- **A hero who carries on.** The plan was always to keep the hero, the spells, the companion and the ending for a second chapter. The game does not export them yet.
- **A special action for each companion.** The design notes suggest one action that only that companion can do, which gives a reason to play again.

Whatever comes next, keep the rule from the first night: use the genre, and make the world, the names, the pictures and the music new.
