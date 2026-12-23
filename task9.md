# Task 9: rings 2–4 and the new rooms

## Mode: fully autonomous
No questions; append choices to `decisions.md`, problems to `issues.md`, finish with the report file, never stop early. Load the
`game-pipeline` skill first. Read `Moonrifle — stage 2.md` (the design, binding), `decisions.md`, `issues.md` and the latest reports.
Look at rendered pictures of everything you make. Other limits: no signed Tripo URLs or secrets in files; 3D MSAA off on
Android only, also in every SubViewport; old saves must keep loading; the single-player game must keep passing `tools/autotest.sh`.
All text and speech in Russian and English. Check Russian stress in speech as in task 5.

## Inputs
Art to build after: `concept/locations/thicket_night.png`, `swamp_night.png`, `heart_night.png`, `observatory.png`, `secret_room.png`;
the mother: `concept/characters/mother.png`. Notes of task 8 in `docs/protocol.md`, `characters_list.md`, `props_list.md`, `issues.md`.

## First: two repairs of task 8
- **The mother again,** from `concept/characters/mother.png` (Tripo image to model, the user agreed to the credits). The old one has hair
  like a cap, looks as young as her children and has broken hands when asleep. Same clips, same sleeping variant and blanket, natural
  hairline, good from close up. Look at her face and hands awake and asleep in Godot before going on.
- **The crust** looks like cauliflower. Make it of dark stone or moon ice: flat sharp plates with clear edges, glowing cracks, still easy to
  tell from the body, still bursting into its plates, eyes of the beast free. Same sockets and names.

## Steps
1. `ring2`, `ring3`, `ring4` as levels from JSON like `outside`: terrain, paths with loops and shortcuts, landmarks seen from afar,
   secrets with lore, letters of Leo, boss arenas, MultiMesh plants. Each ring has its own colour, sound place and night and dawn look.
2. Rooms: `observatory`, `armory`, `potions`, `gallery`, `mother`; doors in the hall and on the way up, seals with prices, lamps to light.
3. Entrances and gates from the design table; from a cleared ring a quick way home and back.
4. Swamp ground slows, deep mire returns the hero to the last firm place with a little damage. Will-o'-wisps lure from the path.
5. Population, beast zones, plants to gather, balanced walking distances. Every place works for one and for two heroes: spawn points,
   camera space, narrow bridges.
6. The new beasts and the four bosses fight: their special moves, weak spots, crust, phases and drawn attack effects, alone and for two over
   the protocol. Every boss can be beaten by Selena alone, Leo alone and the pair. (Fine balance, story and economy stay in task 10.)
7. Find out why `tools/coop_test.sh bad` fails now and then (`issues.md`, task 8): a fault of the test or of the game. Fix it, then the bad line
   part passes ten times in a row.
8. Walk tests with a capsule of both heroes, screenshot tour of every level next to the art, draw calls and triangles no worse than
   ring 1.

## Result
All levels can be walked through from the title with a test switch, previews, `report_task9.md`. Commit locally.
