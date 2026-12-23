# Task 9: rings 2 to 4, the new rooms, four bosses

## Built
- **Three rings:** the Thicket (Leshy), the Swamp (Mother Mire, boardwalks, mire, wisps) and the Heart (the First Shooter, the great circle, the first castle). Each has a gate of its own, beasts, letters, a dawn and a moon stone as the quick way home.
- **Five rooms:** observatory (telescope, starlight), armoury (sword and rifle upgrades, jackets, dummies), potion room, gallery with portraits that wake, the mother's room. Seals with prices, lamps to light, tasks with markers.
- **The finale:** the darkness in the mother's room. When it falls she wakes and the sun rises.
- **Repairs first:** a new mother from the concept picture and a crust that looks like moon stone.
- **For two:** all of it runs over the pair protocol (now version 2).

## Pictures
`renders/previews/stage2/`, each next to its art: `ring2.jpg`, `ring3.jpg`, `ring4.jpg`, `t9_mother.jpg`, `t9_rooms.jpg`, `t9_repairs.jpg`.

## Checked
Final series on commit `83826f2`, after the last change of the game itself; bots, on Windows, without a window.

| Test | Result |
|---|---|
| `autotest.sh`, the game of 0.3 with the new rooms in its chain | Selena 122 checks, Leo 96, all passed |
| `ring_test.sh ring2`, `ring3`, `ring4`: gates, every way on foot, wisps, every kind of beast, boss, dawn | both heroes passed (54, 49 and 44 checks each) |
| `ring_test.sh mother`: room, darkness, dawn, castle after it | both heroes passed (43 checks each) |
| `ring_test.sh` observatory, armory, potions, gallery: every lamp, station and door on foot | both heroes passed |
| `coop_test.sh` play, race, all nine ways of leaving | passed (109, 29 and 214 checks) |
| `coop_test.sh` ring2, ring3, ring4, mother: the pair with the boss | passed |
| the same four on a bad line (150 ms, 5 % late) | rings passed; **mother failed**, see below |
| `coop_test.sh bad` | **ten of ten in a row** on `dc11d31`, and three of three on `83826f2` |

Every boss fell at the first try in this series:

| Boss | Selena | Leo |
|---|---|---|
| Leshy | 27 s, hurt 0 | 32 s, hurt 0 |
| Mother Mire | 22 s, hurt 0 | 42 s, hurt 70, 1 potion |
| First Shooter | 41 s, hurt 0 | 63 s, hurt 20 |
| The darkness | 47 s, hurt 19 | 57 s, hurt 104, 1 potion |

### What failed on the way
- **The pair in the mother's room on a bad line** failed three times, twice in the final series and once more with another seed. The guest's side of the test asked for the boss about 0.1 s before the news of it had crossed the line.
  The test now waits and writes down how long. After that six seeds of six passed, and the good line once more. Only the test was changed.
- **`coop_test.sh bad`** had three causes: two faults of the test, and one of the game. The search on the title gave up after 0.7 s although somebody stood in the lobby.
- **The first final series** failed in ring 2, Leo against the boar: the test had put him on a rock. Looking into it showed two faults of the game, both solved: the crawler could bite from under the ground, and a beast that had missed clawed the air for ever.
- **The stone knight** never opened for a hero who walked backwards; it now catches up.

### Checked earlier in this task, not repeated in the final series
- From the title with `--level` into all eight places, new game and continue, both heroes.
- Saves of 0.2 and 0.3 (half way, and with ring 1 done) load and play, both heroes. They were made by hand from the code of those tags, not taken from a player.
- Pictures next to the art; the panels in Russian and English; the Compatibility renderer in the rooms and at the entries of the rings.
- **Draw calls and triangles:** ring 1 has 387 calls and 1.18 M. Ring 2: 325 calls, up to 1.32 M at the entry, **about 12 % more triangles than ring 1**. Ring 3: 388 calls, up to about 435 with the interface, **more calls than ring 1**, 0.91 M. Ring 4: 341 calls, 0.95 M. Rooms: 44 to 258 calls, at most 0.41 M.

## Not checked, not done
- **No person has played it.** The bots win every boss, but that says little about how hard or how much fun a fight is.
- **No phone was used,** and no web or Android build was made. MSAA is off on Android in the code, only the desktop was run.
- **Nobody has listened to the new sounds.** They are synthesized. New Felix lines have text in Russian and English but **no voice**, so no stress was checked; music for the new places is also task 10.
- **Story, economy and fine balance** are task 10. The waking of the mother is short and without words.
- **Concept art** exists for the rings, the observatory and the mother's room. Armoury, potion room and gallery have none; they follow the style of the forge and the hall.
- The mother's room is larger and emptier in the middle than its art, because a fight with rings of 10 m needs the floor.

Choices are in `decisions.md`, problems in `issues.md`, the messages of the pair in `docs/protocol.md`.
