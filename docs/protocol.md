# The protocol of playing together

Two games talk through the shared relay (`wss://maxims.top/village-ws`, the server of the neighbour project `village`, not changed for this game).
The relay only passes JSON messages on to everybody else in the same room and adds `from`. The game never trusts it or the partner:
`scripts/net.gd` checks the shape of every message, `scripts/coop.gd` its sense. All numbers are in `assets/data/coop.json`.

Files: `net.gd` (rooms, pair, reliable events, clock) · `net_track.gd` (smoothing) · `coop.gd` (rules of the common world) · `coop_files.gd` (saves) ·
`flasks.gd` (thrown potions) · `beast.gd` (`row`, `net_row`, `set_remote`) · `ui/pair_hud.gd`.

## Rooms

| Room | Who |
|---|---|
| `moonrifle-lob<protocol>-<0..5>` | the lobby, six shards because the relay takes 16 to a room. Selenas who play alone wait here, those on the title look in |
| `moonrifle-<8 letters>` | one pair that met in the lobby |
| `moonrifle-<4 letters>` | one pair by code or `?join=CODE`, never shown in the lobby |
| `moonrifle-t<name>-…` | the same for tests (`--net-test=name`), so that players never meet a bot |

Reserved by the relay: a string `n` in any message and `name` in `hello` are read as the name of the player (only `hello` uses it); types `rank_*`, `kill`,
`rf`, `rx`, `dn`, `b`, `p`; 32 KB per message; close code 1013 = room full, then the next shard is tried.

## Finding each other (lobby)

| Message | From | Meaning |
|---|---|---|
| `who {pv, v, pid}` | title | is anybody alone? Same protocol and version only |
| `open {to, pid, nm, v}` | Selena | yes, me. Sent only if helpers are welcome, she is alive, not paused, not in a door, and `pid` was not sent away before |
| `want {to, pid}` | title | the player has said yes |
| `come {to, code}` / `taken {to}` | Selena | the room of the pair / somebody was faster: the next offer is taken silently, or the player is told |

At most two seconds pass on the title before "nobody" (a second more when somebody stands in the lobby and has not answered yet); then it asks again every 12 seconds as long as the title stays. The partner of last time comes first.
Selena leaves the lobby as soon as she has a partner and comes back a minute after he has gone. `pid` is a random word per installation, no personal data.

## The pair (room)

| Message | Meaning |
|---|---|
| `hello {pv, v, name, pid, hero, key}` | guest, every 2 s until answered; `key` = the session when he comes back |
| `yes {to, key, name, pid, hero, world}` | in. `world` is Selena's game: doors, stations, quests, runes, lamps, pages, kills, lives, cache, time, level, place |
| `yes {to, key, again}` | back in the running session |
| `busy {to}` / `no {to, why, v}` | a third one / another version |
| `hb {a, ms, e, w}` | once a second when nothing else is sent; `e`,`w` echo the partner's clock for the round trip |
| `s {ms, …}` | the hero, 15 times a second, twice a second when nothing changes |
| `w {ms, …}` | the beasts and Felix, 10 times a second, only from the owner of the level and only what has changed; everything every 2 s |
| `e {q, a, ms, k, d}` | an event: numbered, kept and sent again until confirmed by `a` in any message, applied in order and exactly once, also over a broken line |

`s`: `l` level number, `p` place in cm, `r` [body, camera, pitch] in degrees, `v` vertical speed, `f` flags (ground, aim, back, sneak, armed, alive, down, menu),
`h` health %, `g` energy %, `b` potions that work, `u` beast in the crosshair + 1, `d` seconds left while down.

`w`: `l`, `r` rows of 12 whole numbers `[number, life, x, y, z, yaw, state, clip, clip starts, speed %, health %, flags]`, `full` = the list is complete,
`x` Felix `[x, y, z, yaw, clip]`. The number of a beast is zone × 100 + place, the same on both sides because both read the same population file.

**Silence**: 3 s "weak connection"; 20 s (60 s while a level loads) or a closed socket = lost. Both play on, the level is run by each for himself. For 60 seconds both try the
same room; then the pair ends. A partner whose game was restarted is let back through the lobby or the code.

**Clock**: every side shows the partner `delay` in the past (90–400 ms, as much as his slowest messages need), between two samples. Events that belong to a picture
(a blow, a bite, a death) carry `ms` and wait for that moment.

## Who decides

| Thing | Decided by |
|---|---|
| own hero, his health, bag, potions | his own side |
| beasts, respawn, Felix of a level | the **owner** of the level: whoever was in it first. If both claim it, Selena's side. When he leaves or is lost, the other one adopts the beasts as they stand |
| whether a shot or a blow hits | the one who strikes (`blow`), the owner checks distance and life and counts the damage from his own tables |
| whether a bite hurts | the bitten one (`bite`), after dodge, shield and distance |
| kills | the owner. A kill carries the number of the life that ended; an old number counts for nothing |
| loot | each side rolls and picks up its own |
| doors, runes | Selena's side sells (`buy` → `sold`); the guest puts the price aside and gets it back if it was sold already |
| lamps, plants, quests, pages, dawn | a set that only grows (`set`); saying it twice does no harm |
| a thrown potion | the catcher says `caught` or `lies`; who picks one up from the ground, Selena's side |

## Events

`enter {l, own, fx, df}` level, −1 = in a door; `df` the difficulty of the sender, 0–2 (the beasts go by the easier of the two) · `do {a, …}` a move of the hero to be repeated (act, hit, gesture, enchant, shove, fire, hurt) · `blow {u, i, k, …}` ·
`bite {u}` · `kill {u, i, l, w}` · `cut {p, w, s, h}` sparks of a hit · `set {doors, stations, quests, lit, pages, upgrades, ring1, cleared, letters}` · `buy {o, w, id, lv}` · `sold {o, ok}` ·
`cache {p, me, i, l}` · `cast {…}` · `gone {p}` · `beacon {b, ask}` / `beacon {b, w}` · `fetched {i}` the red beam · `felix {id, x}` · `raise` · `glow` moonlight for the sword · `mark {m, p}` · `flask {i, o, a, b}` · `caught {i}` ·
`lies {i, o, p, l}` · `take {i}` · `taken {i, g}` · `bye {ban}`

## A new level or a boss

1. Append the level to `Game.LEVELS` (never insert: the place is its number on the wire) and give it a layout and a population file. Ownership, beasts, Felix, lamps, doors and respawn then work.
2. A boss stays single for two players and takes more precise hits (`Boss.need`); a guest who joins during the fight reads phase, shells and "awake" from its row.
3. New moves of a hero: add the name to the white lists in `Coop._got_do`; new kinds of blows: to `Coop._got_blow`; what a beast does to the ground: a kind of `Strike`, sent with `cast`.
4. Raise `Net.PROTOCOL` when old and new builds would misunderstand each other. (Different versions never meet anyway.)

## Rings 2 to 4 and the darkness (protocol 2, task 9)

- **Rows of `w` have no new fields.** Every move is one clip; its moments (`hit_time`, `cast_time`, `weak_open`, …) stand in `creatures.json` / `bosses.json`. The clip number is its place in the list of clips: append, never sort.
- **Flags of a row, from bit 8** (`Beast._more`): a beast of the new rings says there whether it is hidden (melted, buried, under water) or a statue; a boss says phase (2 bits), whole plates (4 bits), awake, hidden. So a partner who joins in the
  middle of a fight sees the right state, and no event for a phase is needed.
- **`blow` carries `s`,** the number of the weak spot. The owner checks that this spot is open now, with half a second of grace (`Boss._is_open`).
- **`cast {u, g, a, p, y, q, s}`:** beast, phase or group, number of the attack, place, direction, target, seed. Each side builds the ring, wall, bolts, rain, beam or tongue itself (`Strike`) and judges only its own hero.
- **`beacon`:** the waves of a beacon run on the side that runs the beasts. The other side asks (`{b, ask: true}`) and is told the wave (`{b, w}`; 0 = it has gone out). That it burns for good comes with `set.lit`, as for a lamp.
- **`gone {p}`:** a root, cover or field at this place was burnt or cut.
- **Summoned beasts** have numbers from 90000, so they never meet those of zones.
- **`h` in `s` is a share** of the hero's own greatest health in per cent, because the jackets of the armoury raise it for both.
- **`set` also carries `cleared`** (levels with a dawn, the mother's room included) **and `letters`.** Each side plays the dawn and the waking of the mother when the word comes.
- **`cache` also carries `l`,** the level where the things lie.
- **Not sent:** wisps (every player has his own, only he is pulled), portraits, training dummies, the potion belt (it is an upgrade like the others).

## Tests

`bash tools/coop_test.sh` (local copy of the relay, two or three headless games, also at 150 ms with 5 % late messages). `LIVE=1 … live` plays one short round over the real relay in a test room.
