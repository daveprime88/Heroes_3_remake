# The Three Lanterns

The Three Lanterns is a turn-based fantasy adventure for Android phones that plays offline. You lead one hero and a companion, restore the harbour town of Saltmere, and relight its three lanterns. The world, story, characters, art and music were made for this game.

![The adventure map, with the hero, a planned route and the sidebar](docs/images/map.jpg)

| Battle | Town | Spellbook |
| --- | --- | --- |
| ![A battle on hexes in front of a windmill](docs/images/battle.jpg) | ![Saltmere with the Steward tab open](docs/images/town.jpg) | ![The spellbook with six painted spells](docs/images/spellbook.jpg) |

## The game

- **One adventure, two endings.** Choose Wren or Thea as the hero and Bram or Odile as the companion. A playtest run takes 6 to 12 game days.
- **Battles on hexes.** Each stack is a group of identical creatures. The game shows the expected losses before you confirm an attack. Speed ×2 and Quick combat shorten a battle.
- **A town that you can run or delegate.** You build, hire and send troops yourself. Hester, the steward, can take over each of the three jobs. She never spends the gold that you set as a reserve.
- **Materials to claim.** A sawmill, a quarry and a bell foundry each stand behind an enemy camp. Buildings and the stronger troops need what they produce.

The current version is 0.6.0. It runs on 64-bit Android phones with Android 7 or later. `tools/desktop-build.sh` also makes Mac and Windows archives. The Mac app passes an automatic start-up check. Nobody has run the Windows build yet.

## Build and test

The scripts need an Apple silicon Mac. Read [the Android guide](tools/android-README.md) first, because the setup script accepts Google's Android SDK licence for you.

1. Install Godot 4.7.2 and the Android tools:

   ```sh
   tools/android-setup.sh --accept-android-sdk-license
   ```

2. Run all the game tests:

   ```sh
   game/tests/run.sh
   ```

3. Import the pictures and the sounds once, then start the game on the Mac:

   ```sh
   godot=~/.local/share/three-lanterns-toolchain/Godot.app/Contents/MacOS/Godot
   "$godot" --headless --path game --import
   "$godot" --path game
   ```

4. Build a signed Android package from the last commit:

   ```sh
   tools/android-build.sh --ref HEAD
   ```

Step 4 needs a signing key, which is not in this repository. [The Android guide](tools/android-README.md) explains the key, and [the desktop guide](tools/desktop-README.md) covers Mac and Windows.

## Where things are

| Path | What it holds |
| --- | --- |
| `game/rules/` | The rules for battles, creatures, the town, materials and levels. These files draw nothing. |
| `game/data/world.gd` | The map, its objects, the people and the story text. |
| `game/autoload/` | `game.gd` holds the game state and the saves. `sound.gd` plays music and effects. |
| `game/ui/` | Every screen. The screens read the state and call the rules. |
| `game/assets/` | The paintings, the audio and the fonts. |
| `game/tests/` | The tests, the balance simulator, the frame benchmark and the scripts that take screenshots. |
| `tools/` | The build scripts, the package checks and the source of the music in `tools/score/`. |

## How this was made

David directed the game. AI agents wrote the code, painted the pictures, composed the music, and tested each version. The first commit is from 22 December 2026, and version 0.6.0 was finished on 24 December. Six documents record how that went:

- **[The handoff](HANDOFF.md)** is the working record. It holds the current state, David's decisions, the open points and the steps to continue. Read "Resume here" first if you want to work on the game. The agents updated it after each message from David, so that another agent could take over at any point.
- **[The journey](docs/JOURNEY.md)** is the log of how the game was made, and a guide for the next one. It covers the decisions, the taste behind them, the lessons and what can be reused.
- **[The playtest record](docs/PLAYTEST.md)** says what each tester did, what went wrong, and what nobody has checked.
- **[The art notes](docs/ART.md)** hold the prompt for each painting.
- **[The score notes](tools/score/README.md)** describe each music track and how to render it.
- **[The audio credits](game/assets/audio/CREDITS.md)** name the instrument recordings and their licences.

The fonts, Alegreya and Cinzel, use the SIL Open Font License. Their licence texts are in `game/assets/fonts/`. This repository has no licence file for its own code, art and music.
