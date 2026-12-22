# Task 7: two players, potions, release 0.3

## Built
- **Finding each other.** On the title the game looks for somebody who plays alone right now and asks "join as Leo?". Yes: he stands beside her. No, nobody, or no connection: the own game.
  Private games by a four-letter code or `?join=`. A third player is told that the place is taken. Two who say yes at once: one gets in, the other hears about it.
- **One world for two.** Doors, lamps, plants, runes, quests, dawn, Felix and lost trophies are common; the beasts live on the side of whoever was in the level first and move over when he leaves.
- **A visible pair:** title, sound, portrait with health, sign over the partner through walls, face at the edge of the screen, four gestures. Leaving is announced too.
- **Playing for each other:** raise the fallen, throw potions, charge Leo's sword with a moon shot, crusts only a heavy blow, burst or fire breaks, more and tougher beasts.
- **Potions** (also alone): heal, moon, stone skin, speed, torch, on a page of their own in the cauldron, on all three kinds of controls.
- **Saves:** the guest's own game is never written while he is a guest; the adventure has its own file; "go on from here alone" as Selena; the loot of the walk comes home once.
- [docs/protocol.md](docs/protocol.md), all numbers in `assets/data/coop.json`, tests in `tools/coop_test.sh`.

## Measured
Bots, two games on one computer, a local copy of the relay.

| | good line | 150 ms one way between the players, 5 % late by 200 to 400 ms more |
|---|---|---|
| round trip | 16 ms | about 400 ms |
| the partner is shown this much late | 90 ms | 310 to 400 ms |
| the owner of the level sends, at most | 7.9 kB/s, 25 messages/s | 8.1 kB/s, 25 messages/s |
| the other one sends, at most | 1.7 kB/s, 15 messages/s | 1.7 kB/s, 15 messages/s |
| moving beasts against the owner's own picture at the same moment | 95 % within 4 cm | 95 % within 5 cm |

That is about 10 kB/s per player in both directions together, 35 MB an hour at the very most.

## Checked
- **On the packed Windows build:** both single-player autotests (Selena 121 checks, Leo 95), and the whole co-op test: the long play on the good and on the bad line (107 checks each: joining,
  different rooms, change of ownership, a door both pay for at once, potions caught and missed, kills, bites, crust, charged sword, raising, death and lost trophies, a cut line, 23 s of silence, a third
  player), two who join at once, and nine ways of leaving (goodbye, main menu, closed window and killed process on either side, both at once).
- **The pack of the web build** in the desktop engine: both autotests and a short co-op round. The deployed files are the tested ones, compared by hash.
- **Over the live relay** (one build earlier, before the last fix to where Leo first appears): one short round in a test room, round trip 37 ms, all checks passed.
- **A real save of 0.2,** made with the released 0.2 build (five kills, essences, open greenhouse), was loaded by the packed 0.3: kills, items, doors, quests, zones and upgrades all the same, played on, saved and loaded again.
- **By eye:** question, title of the pair, portrait, gestures, both cauldron pages, fallen hero, raising, glowing sword, lost line, "how to go on", phone layout for two.

## Found by the tests and fixed
- On a slow line nobody could join: the socket closed before the last message was out. The same bug sat in the goodbye.
- Players far from the server would never have seen the question: the time for an answer was counted from the start of the connection.
- One side could think the line was dead while the other one played on.
- While Leo was loading in, Selena could see him at the door for a moment before he stood beside her.
- White squares instead of the potion signs beside the portrait; names in the wrong case in Russian; marks over the clock of the fallen.

## Not checked
- **The game was not opened in a browser.** The browser of the session refused every page, because the session was not open in any window and nobody could allow a site. So it is not known
  whether the deployed page starts, or whether the question appears there while a second player waits. To check: start the Windows game as Selena, then open https://maxims.top/moonrifle/.
  To go back to 0.2: copy the files of `build/backup_0.2` (on the PC of the build, compared with the server by hash) over the deployed ones.
- **Only two real people can say** whether the fight for two is fun and hard enough, whether the gestures suffice, how the sounds sound, and how it feels between two homes, on mobile networks above all.
- Gamepad: bound and shown, never held in a hand. No real phone was used.
- A guest arriving in a boss fight: written, but there is no boss yet.

## Different from the plan
- The question also names the player if he has given himself a name.
- New lines of Felix are text only.
- Android: 0.2 was signed with another key on the server, so **the update needs a new installation, which deletes the save.**
