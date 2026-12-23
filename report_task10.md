# Task 10: the whole game, release 1.0

## Built
- **The story is whole.** Short scenes in the engine: opening, four dawns, the darkness, the waking of the mother (close, lit, both heroes speak when there are two), credits, free play, a new game as Leo with letters and lines of his own.
- **Nine old beacons** in rings 2 to 4, held against three waves each, with a way from one burning beacon to the next. A chain of tasks from the first evening to the last, prices and loot fitted to it.
- **Looks:** the first castle of ring 4 is a ruin with a round tower and Gothic windows; the swamp water reads as water by night and by day; the moon shows its seas; the finale is a scene at the bed.
- **Sound:** two new songs for the bosses, all the voices of the short scenes and 26 more lines of Felix in Russian and English.
- Release 1.0 for Windows, Android and the browser. `Net.PROTOCOL` is 2: **0.3 and 1.0 do not meet.**

Pictures: `renders/previews/stage2/t10_places.jpg`, `t10_beacons.jpg`, `t10_rooms.jpg`, `t10_finale_pair.jpg`.

## Length
Measured with a bot that has the hands of a person: it reacts late, misses, overlooks strikes, reads, walks home for potions.

| Whole game, to free play | time | falls |
|---|---|---|
| Selena, four games | 1:10:51, 1:21:10, 1:17:10 (clumsy), 1:11:19 (packed game) | 0 |
| Leo, four games | 1:06:16, 0:54:20, 0:55:13 (clumsy), 0:54:30 (packed game) | 6, 3, 2, 2 |
| Selena from a save of 0.2 | 1:01:20 | 0 |
| Pair, new game, real time | 1:10:49 | 0 |
| Pair from a save of 0.2, packed game, real time | 1:00:03 | 1, raised by the partner |

**No person has played it through.** A bot never gets lost, never looks around and stands in no menu; with 1.6 to 2 times its time a first game would take about 1.5 to 2.7 hours. That is an estimate. A quick Leo may stay under the 2 hours that were asked for.

**Bosses:** Selena's bot takes 30 to 240 s and wins at the first try; Leo's falls now and then (Leshy 7 of 10 fights won, the last fight 2 of 4). The First Shooter never hurt Selena's bot, because it reads his beam: a person has to say whether he is too easy. Every fall before a boss makes its blows 10 % weaker, down to 60 %.

## Checked
All of it passed at the end; what failed on the way is below.

| | source | packed Windows game |
|---|---|---|
| Autotest | Selena 122, Leo 96 checks | the same |
| Rings 2, 3, 4 | 78, 73, 68 checks, both heroes | the same |
| Rooms (mother, observatory, armoury, potions, gallery) | 13, 11, 17, 8, 18, both heroes | the same |
| Title and saves of 0.2 and 0.3; castle | 31; 34, both heroes | the same |
| Short scenes: Selena, Leo, all skipped | passed | |
| Co-op | all 20 parts, good and bad line, eleven ways of leaving | seven parts: long play good and bad, rings 2 to 4, mother good and bad |
| Whole game | see above | Selena, Leo, pair from 0.2 |

The middle column of the packed game was run on **the released exe itself**, except the whole games: they ran on the build before it, which differs only in one line of text on the loading screen of the browser version. The pack of the web build passed both autotests in the desktop engine.

**In a browser:** the released web build was started from a local server in a headless Chrome with an empty profile (Intel UHD 620). Title, opening scene, bedroom, hall and pause menu work, no errors in the console, the save is found again at the next start. **The first start stands still for about 75 s** while the browser builds its shaders (up to 2 minutes when the computer is busy; 0.3 does the same), the second needs about 20 s. After that 28 to 60 pictures a second. The loading screen now says so. The forest was not walked in a browser. After the deploy https://maxims.top/moonrifle/ was opened in the built-in browser: title "v1.0", loading screen with the hint, opening scene. That browser was hidden and slow; it took more than four minutes. The live files are the tested ones, compared by hash, and so are the files of the release on GitHub. The live relay was not touched and not used.

**Weights:** Windows 573 MB (0.3: 385), APK 290 MB (196), browser download about 164 MB (0.3: about 123). Draw calls and triangles of the new places are at or below the hall of 0.3 on low and medium quality, counted on the PC. 3D MSAA is off on Android only.

## Failed on the way and solved
- In the game: owl loot hung in the air; aiming slowed the recharge of the rifle, so Selena could stand before the Leshy with nothing to shoot; the great circle of ring 4 had no marker; a beacon hid the letter beside it; beacons on the paths stopped the knights.
- In the tests: the old saves are not inside the packed game; the scene test did not light the beacons; the guest's bot looped without end; one broken line of a test in the middle of the packed run.
- Two co-op parts (`bad`, `ring2`) failed once each while a build ran on the same computer. Three repeats of each without the build passed, and so did both on the packed game. Taken for lack of computing time, not proven.

## Missing
- **Felix:** 102 of his 147 lines have text but no voice (the credits of ElevenLabs for this month are used up).
- **Music:** thicket, swamp, heart, the mother's room and the credits play older songs, slowed and darkened. In a browser probably only slowed.
- The Suno songs come from the free plan: **no commercial use** (`assets/audio/CREDITS.md`).

## For people to check
1. **A real phone:** speed, heat, memory after half an hour, touch in the boss fights, installing over 0.3 with the save kept. Nothing of 1.0 has run on a phone.
2. **A gamepad:** all of it, beacons and scenes too. Never held in a hand.
3. **Two real people** from two homes, one on a mobile network. The bots played over a local copy of the relay.
4. **By ear:** the new voices and their Russian stress, the boss songs, the changed music, the synthesized sounds. Nobody has listened to them.
5. **Difficulty and length:** one person, a new game to the end, with a clock. The First Shooter above all.
6. **The wait at the first start in the browser** on an ordinary computer and on a phone.

To go back to 0.3: copy `build/backup_0.3` (on the PC of the build, compared with the server by hash) over the deployed files.
