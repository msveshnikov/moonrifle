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

At most two seconds pass on the title before "nobody"; then it asks again every 12 seconds as long as the title stays. The partner of last time comes first.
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
`h` health, `g` energy %, `b` potions that work, `u` beast in the crosshair + 1, `d` seconds left while down.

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

`enter {l, own, fx}` level, −1 = in a door · `do {a, …}` a move of the hero to be repeated (act, hit, gesture, enchant, shove, fire, hurt) · `blow {u, i, k, …}` ·
`bite {u}` · `kill {u, i, l, w}` · `cut {p, w, s, h}` sparks of a hit · `set {doors, stations, quests, lit, pages, upgrades, ring1}` · `buy {o, w, id, lv}` · `sold {o, ok}` ·
`cache {p, me, i}` · `fetched {i}` the red beam · `felix {id, x}` · `raise` · `glow` moonlight for the sword · `mark {m, p}` · `flask {i, o, a, b}` · `caught {i}` ·
`lies {i, o, p, l}` · `take {i}` · `taken {i, g}` · `bye {ban}`

## A new level or a boss (tasks 8–10)

1. Append the level to `Game.LEVELS` (never insert: the place is its number on the wire) and give it a layout and a population file. Ownership, beasts, Felix, lamps and doors then work.
2. `World` spawns beasts of `outside` only (`spawn_beasts`, `_respawn`, `check_ring`): widen these three places to every level with `zones`.
3. A boss with `behaviour: "heavy"` stays single for two players; a guest who joins during the fight appears `spawn.boss` metres away on the side of `MARK_spawn`.
4. New moves of a hero: add the name to the white lists in `Coop._got_do`; new kinds of blows: to `Coop._got_blow`; what a boss does to the ground or the hall: a new event, played with `_at(ms, …)`.
5. Raise `Net.PROTOCOL` when old and new builds would misunderstand each other. (Different versions never meet anyway.)

## Beasts and bosses of stage 2: what task 9 has to send

The models, clips and numbers are made (task 8), nothing of this is on the wire yet. All looks go through `CreatureVisuals`, so both sides call the same functions.

- **`w` row, no new fields:** clip, clip start and speed carry every new move, because each move is one clip and its moments (`hit_time`, `cast_time`, `cast_times`, `shot_time`, `air`, `weak_open`)
  stand in `creatures.json` / `bosses.json`. The clip number is its place in the list of clips of that kind: never sort or insert, append.
- **Flags:** free bits for *fade* (shade and darkness melt), *statue* (`set_petrify`) and *buried / under water* (crawler, drowned, Mire: no body to hit, no star).
- **Shells are a mask,** not one bit: bit n = `SHELL_n+1` whole. The owner decides; the other side calls `armor([...])` on joining and `break_armor(n)` when a bit falls. A broken plate never comes back within a phase.
- **Phase of a boss:** event `phase {i, n, ms}` from the owner, played with `_at(ms, …)`: `set_phase(n)`, clip `enter`. The full state (`phase`, hits left, shells) also belongs into the `full` list, for a partner who joins in the middle.
- **Which spot was hit:** `blow` needs `s`, the index from `weak_at(point)`. The owner checks that this spot is open now (`open_spots`, and `weak_open` of the running clip when the phase says `open: "clip"`).
- **What a boss does to the ground** is one event `cast {i, a, ms, p, q, seed}`: `a` = index of the attack in the phase, `p` place, `q` direction or target, `seed` for everything random. Each side builds ring, wall,
  bolts, rain or beam itself from the numbers in `bosses.json` and decides only about its own hero, as with `bite`. Kinds: melee, ring, wall, bolt, beam, rain, blink, summon, grab, dodge.
- **Things that can be destroyed** (roots, cover) get a number from the cast (`event × 16 + place`); the owner says `gone {n}`.
- **Tongue of the toad:** `lash {i, ms, u}`; both sides call `ToadTongue.lash` to where their picture of hero `u` stands. Only the side of `u` decides whether it holds.
- **Grab (darkness, drowned):** the grabbed one is held by his own side; the partner frees him with a `blow` on the holder. `raise` stays for the fallen.
- **Summoned beasts** take numbers `900 + place`, so they never meet the numbers of zones.
- **Wisps** are not sent: place = function of `seed_t` and the clock of the room. Only `go_out` is an event, once per wisp (`set`-like).
- **Portraits, shards, the ritual circle, the sleeping mother:** progress of the story, a `set` that only grows.
- Raise `Net.PROTOCOL` with the first of these.

## Tests

`bash tools/coop_test.sh` (local copy of the relay, two or three headless games, also at 150 ms with 5 % late messages). `LIVE=1 … live` plays one short round over the real relay in a test room.
