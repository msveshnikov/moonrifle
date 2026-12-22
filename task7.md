# Task 7: two players — release 0.3

## Mode: fully autonomous
No questions; append choices to `decisions.md`, problems to `issues.md`, finish with the report file, never stop early. Load the
`game-pipeline` skill first. Read `Moonrifle — stage 2.md` (the design, binding), `decisions.md`, `issues.md` and the latest reports.
Look at rendered pictures of everything you make. Other limits: no signed Tripo URLs or secrets in files; 3D MSAA off on
Android only, also in every SubViewport; old saves must keep loading; the single-player game must keep passing `tools/autotest.sh`.
All text and speech in Russian and English. Check Russian stress in speech as in task 5.

## Inputs
- Section "Игра вдвоём" and "Зелья" of the design. `C:\My-progs\Godot\seabattle\scripts\net.gd` (client of the relay),
  `C:\My-progs\Godot\village\server\relay.js` (the relay; READ ONLY, other live games use it: do not change or redeploy it).
  Limits: JSON text, 32 KB a message, room name up to 32 characters; the types `rank_*`, `kill`, `rf`, `rx`, `dn`, `b` and `p`
  mean something to it, so use own names; the player's name goes in `hello`.

## Steps
1. `net.gd` autoload and a protocol written down in `docs/protocol.md`: version check, hello, roles, "busy" for a third player,
   heartbeat, reconnect to the same room within 60 seconds. Never trust a message: check types, ranges and that ids exist.
2. A remote hero is a hero with a network input source: position, look, action events, interpolation; no camera or HUD of its own.
3. Level owner simulates beasts and drops; ownership passes on when he leaves the level. Doors, lights, stations, quests, cache, dawn
   and Felix are shared. Nothing may happen twice: give kills, pick-ups and payments an id.
4. Joining as the design says: on start, look for a game that is played alone right now and ask "join as Leo?"; no = the own game as
   Selena; nobody there or no connection = no question and no waiting (at most 2 seconds). Games are announced in lobby rooms;
   mind MAX_PER_ROOM of the relay (shard the lobby, solo players stay in it only as long as needed). Two people answering "yes" at
   once: one gets in, the other gets the next game or his own. Private game by code and `?join=`. "Accept helpers" on by default, say
   goodbye to a partner from the pause menu (he is not offered that game again). Name, pair indicator, partner's portrait and health,
   marker, gestures and pings. No chat.
   Saves as in the design: the guest's own save is never overwritten; the shared adventure goes to a separate slot; "go on from here
   alone" after Selena leaves. Test every way of leaving: menu, closed tab, lost network, both at once.
5. Partner play: down and revive, thrown potions, moon shot into the raised sword, focus instead of slow motion, armoured beasts,
   the pair scaling. One table `assets/data/coop.json` holds all numbers.
6. Potions in the cauldron: recipes, icons, drink and throw on all three kinds of controls. They work alone too.
7. Menus and pause never stop the world for the partner. Losing the connection never loses progress on either side.
8. Tests: `tools/coop_test.sh` starts a local copy of the relay and two headless games; bots clear a small task together, visit
   different levels, die, revive, throw a potion, lose the connection and return, and a third client is turned away. Run it also with
   150 ms delay and 5 % late messages. Then one short run over the live relay in a test room.
9. Ship 0.3: autotests, builds, deploy, push, GitHub release with exe and APK, README (screenshot of the pair, how to play together).

## Result
Version 0.3 online, `report_task7.md` with measured traffic per player and what only two people can check.
