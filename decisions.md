# Decisions

## Conventions (task1, valid for every later task)
- **Units and axes:** 1 unit = 1 m. Blender Z up; the front of an asset is Blender −Y = Godot **+Z**.
- **Pivots:** centre of the base, except (column "Pivot" in props_list.md): `wall` = mounting plane, vertically centred;
  `walltop` = mounting plane, top edge; `top` = hanging point.
- **Wall modules:** origin = middle of the base on the **room-side** face. The room is at +Z, the wall fills 0.5 m behind it (−Z).
  Yaw: back wall 0°, left wall 90°, right wall −90°.
- **Vaults** start at their own y = 0: place vault_4x4 at (wall top − 2.4 m), vault_6x6 at −3.6 m, cellar_vault_4x4 at −1.7 m
  (y 2.3 on pillar_cellar with 4 m walls).
- **Round bedroom:** twelve wall_r9_* at radius 4.5 m, yaw 0, 30, … 330°, position (−4.5 sin yaw, 0, −4.5 cos yaw); roof_round9 at y = 4.
- **Outside:** castle_hill, castle_facade, castle_gate, bridge, outside_terrain and moat share one origin (the threshold of the gate).
  Place all of them at (0, 0, 0). The forest is at +Z.

### Node names
| Prefix | Meaning |
|---|---|
| `INT_<kind>` | interactive node; doors and gates have their pivot on the hinge |
| `MARK_<name>` | marker, looks along its front (+Z in Godot) |
| `AREA_<name>` | gameplay area |
| `ANIM_<name>` | node to animate by code |
| `LIGHT_S_<kind>_<n>` | **static** light, may be baked |
| `LIGHT_D_<kind>_<n>` | **dynamic**, flickers or is switched |
| `FLAME_<name>` | crossed flame cards, material `M_flame` |
| `BEAM_<name>` | moonbeam cards, material `M_moonbeam` |
| `*-colonly` | collision only; Godot turns it into a StaticBody3D and drops the suffix |
| `*-col` | mesh with its own trimesh collision (terrain chunks) |

- `INT_door`: closed at rotation 0, opens **away from the room** with rotation.y ≈ +95…100°. Its collision turns with the leaf.
  `MARK_door_in` is on the room side facing the room, `MARK_door_out` behind the door facing away. Task3 renames the
  instance to `INT_door_<target>`.
- Behind a doorway put `door_passage` (a dark stub), otherwise the opening shows the sky.
- **Collisions:** boxes, cylinders or hulls; stairs are smooth ramps with a level strip at the landing. Trees collide with the trunk
  only. Ferns, bushes, wall pieces, small clutter and `*_low` trees have none.
- **Lights:** exported RAW, ×1/30. In the Godot check the interiors looked right at ×1.5 and the outside at ×2 of the imported energy.
- **Materials:** glTF separate, shared textures in `assets/textures`. `KitMaterials.apply(node)` (`scripts/kit_materials.gd`)
  swaps `M_terrain`, `M_moat`, `M_flame`, `M_moonbeam` for the shaders in `assets/materials`. Call it on every instance.
- **Vertex colours** on castle, bridge and rock are weathering. On terrain and moat they are data (splat weights, depth).
- **3D MSAA** is off on Android only (global rule); task3/5 set it when they create project.godot.

## Choices made in task1
- 35 more Tripo models were generated for pieces the art shows and the first 26 lacked (banner, portraits, armour, fountain,
  bookcases, rune bench, red oak, ferns…). None of the original 26 was regenerated.
- The first wardrobe, torch and oak are kept as `wardrobe_narrow`, `wall_torch_angled` and `tree_oak`; new versions are the main ones.
- Tripo textures: 1024 px (2048 for bed, cauldron, anvil, fireplaces). Rock and dead bark had their roughness raised, they looked like plastic.
- Gate opening 5.4 × 7.5 m, larger than a door needs: at 4.4 m it vanished in the facade.
- The bridge is 25 m long and 5.2 m wide. Its parapets carry a higher invisible guard, so nobody can jump into the moat.
- The facade is a backdrop with no interior.
- The terrain is 130 × 160 m including the ground around the castle; the playable forest is about 104 × 72 m, x −52…52, z 25…97.
- `ring2_barrier` is a separate collision node: delete or disable it to open ring 2.
- The moat shader fakes its reflections (moon direction and a grid of windows on the facade plane) because the
  Compatibility renderer on phones should not pay for screen textures.
- `assets/levels/outside_kit.json` holds a ready scatter of 796 instances in Godot coordinates; task3 may use or change it.
- `blender/library.blend` is generated from the glTF files for browsing. The scripts are the source.

# Task 2: characters

## Conventions (task3–task5 use these)
- `assets/characters/<name>.gltf`, front +Z in Godot, pivot between the feet on the ground, every clip in place (the game moves the body).
  Data: `selena.json`, `felix.json`, `creatures.json`; readable tables: `characters_list.md`.
- glTF has no loop flags: call `CreatureVisuals.set_loops(player, data.clips)` (beasts and Felix get it from `spawn` / `attach`).
- **Speeds** in the JSON are measured on the planted feet. Another speed = `speed_scale = wanted / speed`.
- **Curse**: `CreatureVisuals.spawn("wolf", 0.8)`, then `CreatureVisuals.of(node).curse` (0 animal … 1 cursed) or `fade_curse(0.0, 4.0)` at
  dawn. The star of the weak spot fades out with it. Every creature has its own copy of the material (no instance uniforms).
- **Weak spot**: node `WEAK_spot` (inside a BoneAttachment3D, moves with the animation), radius in `creatures.json`. Hit test: distance
  from the shot ray to `look.weak_position()` below the radius.
- Other sockets: `MARK_eye_l/r`, `MARK_mouth` on beasts; `MARK_eye_l/r`, `MARK_head_top` on Felix; `SOCKET_hand`, `SOCKET_back` on Selena;
  `MARK_muzzle`, `MARK_grip`, `MARK_hand_l`, `MARK_scope` on the rifle.
- **Rifle**: `WEAPON_rifle` is already in `selena.gltf`, in the hand socket. To sling it: `rifle.reparent(SOCKET_back, false)`; the same back to
  `SOCKET_hand` (its transform is identity in both). `rifle.gltf` is the same rifle alone, for the wall brackets or a pickup.
- `*_fx.png` per creature: R = eyes, G = soft glow around the weak spot.

## Choices made in task2
- **Selena is 1.70 m to the crown**, 1.97 m with the hat. The rifle is 1.33 m (0.78 × 1.70) and has 5200 triangles, not 4000: fewer broke the scope.
- **The rifle is held at its real grip** (about 12 % from the butt), not at 30 % as in the artifact: this stock is short.
- **Tripo clip names did not match their content.** `defeat_02` is a sad gesture, she does not fall, so `death` = raw `fall`. Raw `hurt` is her
  sitting on the ground, so it became `sit_hurt`, and `hurt` is a new short stagger. Raw `shoot` runs and kneels, so `shoot` is a new kick from
  the aim pose. Raw `jump` is a row of small hops, so `jump` / `fall` / `jump_down` are cut from raw `jump_down`, without the flight height.
- **Clips with the rifle in the hands are separate** (`*_rifle`), made with IK on both hands, so no weapon layer is needed for walking.
- **Animals: walk and run are new.** The old ones slid. All legs are solved with IK on a moving footprint. Idle, eat, sleep and jump are the old
  clips (feet put back on the ground); wolf and fox got a new `sleep`, the old one hovered.
- Front legs of fox, wolf, bear, hare and hedgehog hung on the neck bone; they hang on the chest bone now, otherwise the paws followed the head.
- **Extra clips:** bear `roar` (stands up, shows the chest), boar `charge` (run with the head down). The hedgehog shows its belly only while it rears in `attack`.
- **Hare and squirrel** hop: the feet touch the ground for 1–2 frames per hop.
- Sizes of hare and squirrel (0.45 / 0.30 m) are to the top of the skull, without ears and tail.
- Meshes of the beasts were not decimated (about 13–15k triangles, one draw call each).
- **Felix has his own skeleton.** Tripo's rig has no right hind leg. The head of the model is turned 42° to its left; every clip turns it back.
- Tripo offers one quadruped motion (walk), so no Tripo motion is used for Felix or the boar.
- Textures: Selena 2048, everyone else 1024. Godot has no size per platform at import: see issues.md for mobile.
- HP 1 for all beasts (README: one precise shot). Damage and sight are first guesses.

# Task 3: levels

## Layout plans
Godot coordinates, metres; −Z is the back wall as seen from the entrance of the hall and the outside gate looks at +Z. All numbers live in
`blender/scripts/build_levels.py`. Every ceiling is at least 4 m, except under the galleries (floor at 4 m, their brackets reach lower at the wall) and at the springing of the
cellar vaults along the walls of the forge (2.3 m).

- **hall**, 24 × 30 × 12, x −12…12, z −15…15. Main gate in the front wall (0, 0, 15), a red carpet from it over the medallion to the grand stairs.
  Two mirrored flights rise along the back to a landing at y 4: door to the bedroom (0, 4, −15). From the landing galleries run along both side
  walls: library (12, 4, 0), sealed doors at (±12, 4, −6). Below the landing an arch leads down to a cellar passage and the forge door
  (0, −2, −23). Greenhouse door on the ground floor, (12, 0, 0). Fireplace with armchairs on the west side. The middle stays empty for the camera.
- **bedroom**, round, 9 m. Door in the east, fireplace next to it, bed against the west side between the windows, desk, map and wardrobe along the back
  wall, rifle brackets above the wardrobe, rug in the free middle.
- **forge**, 16 × 12, vault 4 m. The hall door is at y 2 at the top of a staircase at the back right (6, 2, −14), behind a 3.4 m arch. Cauldron on a round
  hearth in the middle of the wide nave, rune anvil front right, trophies and potions left, workbench right.
- **greenhouse**, round, 14 m. Door at the front (0, 0, 7), fountain behind the middle, workbench and fire flowers left, burst pods right.
- **library**, 16 × 12 × 12, tiers at 0, 4 and 8 m. Door front (−2, 0, 6), tall window and lectern at the back, rune bench right. Spiral 1 goes to
  tier 2 on the left, spiral 2 from tier 2 to tier 3 on the right.
- **outside**, 130 × 160 with the playable forest x −52…52, z 25…97. Gate at the origin, bridge to z 25, one winding path to the barrier at
  z 96 and three side paths: wolves west, foxes east, bear south-east.

## Format of `assets/levels/<id>_layout.json`
| Field | Meaning |
|---|---|
| `rect`, `size`, `kill_y`, `music` | bounds in x and z, nominal size, fall height, `castle` or `forest` |
| `instances` | `asset`, `lib` (architecture / props), `pos`, `yaw` (degrees around +Y), `scale`, `group`, `id`; `light` = lamp group (`always`, `base`, `INT_light_*`), `gain` and `range` of its lamp, `no_light` = flame without a lamp |
| `markers` | `MARK_*`; beasts also have `kind`, `radius`, `count`, `band` (near / mid / far), `distance` from the gate |
| `doors` | `target`, `kind` (door / gate / fade), `locked`, `cost`, `sealed`, `instance` (node name), `spawn`, `use` + `use_radius` (where the player stands) |
| `stations` | `stand` + `stand_yaw` (where Selena works), `radius`, `fx` (point for effects), `ammo` |
| `lights` | the `INT_light_*` groups the player lights |
| `areas`, `colliders` | boxes `min` / `max`; colliders are invisible ceilings |
| `fx` | `mist_wall` with an `amount` per preset |
| `cameras` | `concept` picture, `pos`, `target`, **horizontal** `fov` |
| `lighting` | `default` and `presets`: background or sky, ambient, fog, sun, `gain` per class of lamp (fire, candle, moon, magic), `warm` tint, `lit` |
| outside only | `play`, `water_y`, `path`, `branches`, `clearings`, `multimesh` + `multimesh_cell` |

`LevelBuilder.build(id)`, `apply_preset(level, preset)` and `set_lit(level, group, on)` in `scripts/level_builder.gd` read it.

## Choices made in task3
- **Presets:** `night` = everyday light (`base` lamps), `dark_room` = only moon, plants, runes and the cauldron, `lit_room` = every group lit; outside `night` and `dawn`.
  `night` is the default of hall, bedroom, forge and outside. Greenhouse and library start in `dark_room`, as they are locked and unlit at first.
- **Bake:** `LIGHT_S_*` gets `BAKE_STATIC`, `LIGHT_D_*` gets `BAKE_DYNAMIC`. This follows from the node name, the JSON has no separate flag.
- **Two grand stairs** stand for the "two spiral stairs" of the hall: the art shows wide sweeping flights, and the camera cannot follow into a 3 m spiral. The library has two real spirals.
- **Two sealed doors** in the hall (`target` null, a rune seal on them) wait for later rooms.
- **Forge 16 × 12** instead of 14 × 12: the kit is a 4 m grid. The middle vault is 8 m wide without pillars, for the camera.
- **Costs of the locked doors are provisional** (greenhouse 3 moon essence; library 5 moon essence and 4 trophies). Task 4 owns the economy.
- **Ring 2 mist stays at dawn**: it needs a new ammunition, not a cleared ring. To open it: free `ring2_barrier` and hide `FX_ring2_mist`.
- **Eight lamps per mesh:** lamp ranges are cut, pieces above `high_y` sit on render layer 2 which small lamps skip, chandeliers sit on layer 3 (mask 4) which their own lamp skips.
- **MultiMesh** outside per asset and 26 m cell, with one merged collision shape per cell.
- **Level .blend files** are a view, the JSON is the source. They link `blender/levels/_assets.blend`, which holds each asset once.
- **Rune seal** is an eight-pointed star with a crescent. The first version was a hexagram and read as a Star of David.
- `stairs_spiral` got a wider invisible core and a finer collision ramp: a walking body got stuck on it.
- **Map:** `assets/levels/outside_map.png`, 1040 × 1280, 8 px per metre, north (castle) up: `px = (x + 65) * 8`, `py = (z + 55) * 8`.

# Task 4: population and effects

- **Data first.** `build_population.py` writes all JSON files, their format is in README.md. `Population` places Felix and the beasts and runs the effects; it has no AI, that is task5.
- **Curse** grows with the walking distance from the gate: 0.45 at 42 m, 1.0 from 88 m. Near: skittish, bite only when cornered. Mid: wolves circle in a pack, foxes hit and run. Far: boars charge, the bear.
- **The bear dies from one weak-spot hit too.** That is the main rule of the game; what makes it the mini-boss is that its chest is open only during `weak_open` of `roar` and `attack`.
- **Hedgehogs** are too slow to flee, so they freeze and bite when touched, which opens the belly.
- **Respawn:** near 4, mid 7, far 12, bear 15 minutes, or on return from the castle (not the bear), never within 30 m of the hero.
- **Ring 1 is cleared** after 12 kills in total and the bear. Then the dawn preset, clean beasts, no respawn.
- **Beasts' places, walks and hiding spots** are found by the script between the trunks and tested in Godot with a body of their size.
- **Economy.** The door prices of task3 stay: a simulation of 2000 players opens the greenhouse on trip 2 (1–3), the library on trip 3 (2–5), meets the bear on trip 5 (4–7).
  Any four trophies make one moon essence, and moon charges come back up to 3 in the moonlight, so nobody gets stuck.
- **Fire and burst essence** need a plant from the greenhouse (`harvest`), so the greenhouse unlocks them.
- **Felix** has ten posts. In the hall he walks a loop or follows her up to 9 m; outside he sits on the parapet and never passes z 5.5.
  In the library he now lies on two piles of books: the old marker hung in the air over a chest.
- **Effects:** GPUParticles3D with StandardMaterial, no depth or screen textures, so the same data works in Mobile, Compatibility and the browser. Mist is emitted from points on the ground, big soft cards that fade in front of the camera.
- **Lamp effects** are children of the prop, named `FXL_*`: `LevelBuilder.set_lit` switches them with the lamp. Candles only get one glow card, torches and hearths sparks.
- **`LevelBuilder.light_nodes` and `set_node_lit`** are public now. Lamps keep their energy in the meta `energy`; flicker and the light sweep work around it.

## Style fixes against the art
- Flames deeper orange; brew, anvil runes and burst pods no longer burn white; ivy dark green (`KitMaterials.TUNE`).
- Hall and bedroom darker with warm pools, bedroom moonbeams half as strong, night ground less white, sky around the moon and over the greenhouse darker.
- Beasts black earlier in the curse, smaller star of the weak spot. Moat reflections are soft vertical strokes instead of specks.

## Task 5: the game

### Structure
- `scenes/game.tscn` + `scripts/world.gd` run everything. Levels are built from the JSON layouts at run time, one at a time, behind a short fade.
  State, inventory, saves, settings and the input map live in the autoload `Game`, sounds in the autoload `Sfx`.
- **Selena reads a `HeroInput`**, never the keyboard. Local devices, the test bot and, in stage 2, the network fill the same object.
- Hero, camera and beasts move in `_process` with the real frame time taken into account, so slow motion stays smooth.

### Rules
- **The rifle is on her back in the castle and in her hands outside.** She can aim outside only.
- **Weak spot** = a sphere around the bone socket, plus a check of the facing from `creatures.json`; it is tested before the body. The bear shows his
  chest only while he roars or swipes, a hedgehog shows the belly in the attack or after a shove.
- **Notice:** 0.65 of the normal sight when she stands or walks slowly.
- **Death:** the trophies of this trip stay in one cache where she fell. A second death adds to the same cache and moves it. What is already at home is safe.
- **Saves** are written on the return to the castle, after crafting and upgrades, and on quit. A saved game goes on in the great hall and the trip counts as brought home.
- **Rooms wake their stations:** the fire flowers need lamp 1 of the greenhouse, burst pods lamp 2, the lectern lamp 2 of the library, the rune bench lamp 3.
  One page of the library lore comes free, one more per lamp, the last one after dawn.
- Crafting panels do not pause the game: the cauldron and the anvil show their effect behind them.
- **Aim assist** only for gamepad and touch: 1.5 × radius of the weak spot and a slower camera near it. It can be switched off.

### Look and speed
- `quality` 0 / 1 / 2: phones in the browser / Android and browser / desktop. It sets the 3D resolution (0.65 / 0.85 / 1), glow, shadows and particles.
- MSAA is off on Android only (project setting and a check at run time for every viewport).
- **The red outline of the beasts grows with the distance** (`rim_far` in `creature.gdshader`), because a black wolf in a black forest could not be seen in time. A brightness slider is in the settings.
- **Textures:** every 3D texture has mipmaps and GPU compression now (tasks 1–4 left them uncompressed and without mipmaps). `tools/textures.py` holds three
  profiles; the committed state is `desktop`. Web uses Basis Universal at 512 px, so one download serves desktop and phone browsers.

### Sound
- Felix's voice was designed on ElevenLabs. Out of three samples the lowest and huskiest one was taken **by measurement** (144 Hz), not by ear.
- 19 lines per language are spoken, the others are text only. They were cut from four long takes by the word times that ElevenLabs returns.
- A stress mark (За́мок, U+0301) in the text for ElevenLabs puts the Russian stress where it belongs; checked by pitch, loudness and length of the two vowels. The subtitles have no mark.
- Music: two Suno takes per theme, chosen at random and never the same one twice in a row. After a fight shorter than a minute the forest piece goes on where it was.
- kenney.nl refuses automatic downloads; the five Kenney sounds come from an earlier project of the author.

### Tasks (0.2)
- **Why:** a player stood in the library and did not know what to do there. The old one-line goal never mentioned candles, the book or the rune bench.
- **One chain of 13 small tasks** (`scripts/quests.gd`), worked out from the state of the game, so old saves join in the middle. A finished task never comes back.
- The explanation says what is missing right now: no essence but trophies in the bag leads to the cauldron, neither of them leads to the forest.
- **The marker leads step by step:** to the door, to the foot of the stairs, to the nearest unlit lamp, to the nearest beast. It can be switched off.
- Felix says one line at each new task when he is near and answers with the current task when she talks to him. These lines are text only.
- **A moon crystal lies between the pages of the book**, otherwise the first rune would depend on a rare drop.
- **After the dawn the beasts shed trophies**, so that a task left over from the castle can still be finished when nobody fights any more.

## Task 6: Leo

### Body and clips
- **Rig and captures from Tripo** (`leo_rig` in `stage2_jobs.json`). Used from the captures: idle, walk, run, landing, death, joy, sitting hurt, cast, stagger, roll, the legs of
  the lunge, drink, throw, wave. The captured slashes, heavy blow and block were weak or slow, so these are **own key poses** (`leo_moves.py`) with IK for the feet and both hands.
- **The coat has 30 bones of its own.** Its movement is a cloth simulation baked into every clip (`lib_coat.py`); the game computes nothing. Leo has 108 bones, clips of 48 frames a second.
- **His roughness texture is raised by 1.55** (`cloth()` in `build_leo.py`): Tripo made the coat as smooth as vinyl (0.42, Selena has 0.70) and the moon slid over it. Colours are untouched.
- Every clip in which he may stand in the castle exists with the sword on his back, the fighting ones with the sword in his hand (`*_sword`).

### Code
- `hero.gd` is the common body, `hero_selena.gd` and `hero_leo.gd` add the weapon. `Hero.make("leo")` builds one. `--hero=leo` picks him and uses **its own save** `save_leo.json`.
- **For the network:** what a hero does goes out as `acted(action, data)` and is repeated with `perform(action, data)`; `net_state()` and `net_apply()` carry the rest.
  A hero with `puppet = true` has no camera and no input, hurts no beast, and a bite on him comes out as the signal `bitten` for his owner.
- **The way of the blade is baked** in `leo.json` at 96 samples a second. A hit is the sweep of the edge between two moments in steps of 1/120 s, so it does not depend on the frame rate.

### Fight
- **Each move steps to its prey** (soft aiming at the nearest beast in the direction of the stick or the view) and **bends the spine** so that the edge goes through a hare as well as through a bear.
- **The weak spot comes first:** a touch of the body waits 45 ms for it. It has to be hit exactly on a beast on its guard; one that lies open forgives 10 cm.
- **A hit in the weak spot kills**, as with the rifle. Light cuts take about three hits for a wolf. A curled hedgehog has a shell that only the heavy blow breaks.
- **Hit stop is local** (60 to 150 ms for him and his prey), never the time of the world, because a second player lives in the same world. Leo has no slow motion.
- **Parry:** the shield went up at most 0.22 s before the bite. The beast reels for 2.3 s (bear 1.9) and lies open. The shield lasts 1.6 s, covers his front only, each bite costs stamina.
  Without stamina the guard breaks: he reels and takes 35 % of the damage.
- **Roll:** 3.6 m, nothing hurts him from 0.03 to 0.42 s. Without the stick he rolls away from the beast he fights.
- A button pressed up to 0.42 s too early still counts (it was 0.32 s, and a press right at the start of a slash was lost).
- Light cuts do not stop a bear, nor a boar in its charge; the heavy blow knocks everything down, the bear only reels.
- **Camera:** 2.9 m, over the right shoulder by 0.72 m, otherwise his own back hides the beast. When he falls it rises and looks at him.
- Camera shake can be switched off in the settings, for both heroes.
- Texts: `<key>_leo` in `texts.json` wins when Leo is played.

## Task 7: two players and potions
### Finding each other
- **The lobby is six rooms of its own** on the shared relay (`moonrifle-lob<protocol>-<0..5>`), because the relay lets 16 into a room. Only Selenas who play alone wait there; a pair leaves it.
- **The first question takes two seconds at most.** Without a partner or a connection the title just goes on, and keeps asking quietly every 12 s while it is open.
- **The question names the player** ("Прямо сейчас Алиса играет за Селену"), names are optional and limited to 16 letters. Without a name the text of the design is used. There is no chat.
- **Protocol and version must be equal.** Players of different versions never see each other, so an old build cannot spoil a game.
- **Partner of last time first**, a game somebody was sent away from is not offered to him again (kept by a random word per installation, no personal data).

### Who decides
- **The level belongs to whoever was in it first**; if both claim it, to Selena's side. When he leaves or is lost, the other one adopts the beasts as they stand. Nothing here is about ring 1, see `docs/protocol.md`.
- **The one who strikes checks the hit, the owner counts the damage; the one who is bitten decides whether it hurts.** So aiming, dodging and the shield feel as they do alone, whatever the line does.
- **Every event is numbered, kept and repeated until confirmed**, also over a broken line; kills carry the number of the life that ended. That is what makes "nothing twice" true.
- **Selena's side sells doors and runes.** The guest pays when he asks and gets it back if she was faster.
- **A broken line:** both play on for 60 s in their own copy of the world and are put together again. After that the pair is over.

### Saves
- The guest plays in `user://pair/<partner>.json`; his own `save.json` is not opened for writing at all while he is a guest. What he collected waits in `gift.json` and is unpacked once in his own game.
- **The gift has a cap** per kind (4 tufts, 3 fangs … 2 moon essences), so that helping is worth it and does not skip the own game.
- "Go on from here alone" makes a third file, the common adventure stays for the next time together.
- Loot is rolled on each side for itself: both get their own, nothing to quarrel about.

### Balance for two (all in `assets/data/coop.json`)
- 1.5 times the beasts, 1.6 times the health, 18 kills and the bear for the ring instead of 12, two wolves may attack at once instead of one, a pack divides itself between the two.
- Crust on foxes, wolves and boars (35 to 60 %). A body hit through it does 30 %. The heavy blow, a burst or a fire charge breaks it.
- Fallen: 20 s, raising takes 1.2 s and gives 40 % of the health. E after the first second gives up.
- No slow motion for two: only the beast in the crosshair slows down, to 35 %.
- The push of a bite is capped at the strength of 60 damage.

### Potions
- Heal 60 · three moon charges for Selena or 20 s of a shining sword for Leo · stone skin, half damage for 45 s · speed 1.3 for 30 s · torch for 120 s. Three of each at most.
- **The cauldron has two pages**, essences and potions; with 13 recipes in one list nobody found the potions.
- Drinking takes no time and does not stop the hero. A throw goes to the partner when he is within 15 m and 40° of the view, else to the ground ahead. Alone it can be thrown too and picked up again.
- `R` drink, `G` throw, `T` the next one, `V` and `1`–`4` gestures; gamepad on the D-pad; three buttons above the stick on the phone.

## Task 8

### Where models come from
- **Bodies, people-like motions and props are from Tripo, the rest is code.** 14 bodies and 30 props were ordered once and are listed in `blender/tripo/stage2_jobs.json` (part `task8`). Variations come from what exists: two trees
  of one model turned and scaled, the bedroom kit for the observatory, one frame for six portraits.
- **Four-legged beasts, the owl, the crawler and the darkness are animated by code** (`monsters_beasts.py`, `monsters_bosses.py`): presets for people do not fit them. Drowned, knight, shade, Leshy, Mire, First Shooter and the mother use
  Tripo motions, cut, looped, grounded and given their timing.
- **All bodies get a small skeleton** (18 to 35 bones) before export. Fingers bend as one; phones profit from it.

### Beasts
- **Three kinds per ring, each asks another question.** Stag: get out of the line. Lynx: look up. Owl: hit it in the dive. Drowned: fire at the chest while he rises. Toad: do not get caught by the tongue. Crawler: wait until it
  comes up. Knight: only the visor. Shade: only while it is solid.
- **Weak spots lie in front** (chest, throat, visor), at the height at which both heroes reach them. The crawler shows its belly when it attacks or comes up.
- **`dawn` in `creatures.json`** says what the morning does: animals calm down, the drowned lie down to rest, crawlers dig themselves in, knights turn to stone for good, shades melt.
- **Beasts of stage 2 get a weaker red rim** than those of ring 1. Their skins are full of small shapes; with the old rim the whole body turned red and lost its form.

### Crust
- **One shell for all:** fourteen plates and a glow (`crust_shell.gltf`), put on sockets `SHELL_n` with the radius from the JSON. It bursts into its own plates. Foxes, wolves and boars of ring 1 have no sockets and keep one shell on the weak spot.

### Bosses
- **Phases are data, not code.** `bosses.json` names for each phase: hits, weak spots, when they are open (`always` or only in the moments `weak_open` of the clips), whole plates, the attacks with wind-up, reach and damage, the entry.
- **Shortest wind-up of a heavy attack (24 damage and more): 0.95 s,** except for Mire coming up under the hero (0.55 s): there a sign on the water runs 1.2 to 1.6 s before (`sign_s`).
- **At least one attack of every phase opens a weak spot,** `lib_monster.py` refuses to build otherwise.
- **The darkness has the figure of the mother** with six arms and no face of its own in the first phase. It fights around her bed and never is she herself.

### Mother
- Red hair like Selena, the blue and crimson of both children, crescent on the belt. Awake and asleep are one model; closed eyes are a second texture.
- **Her blanket is made from her body:** a cloth laid over the skin of the sleeping pose (`blanket()`), so nothing pokes through.

### Places
- **Boardwalks are a kit** of 2 and 4 m with one height (0.30 m), not one long model: task 9 can lay any way.
- **Portraits are our own characters** rendered in Blender and painted over by a filter. No picture generator. Asleep = dull and still, awake = colour, breath, a gleam in the eyes.
- **No concept art for stage 2.** The built-in browser refused, prompts for Gemini are in `concept/PROMPTS_todo.md`. Shapes follow the design text and the pictures of stage 1.
- `tools/textures.py desktop` also set Leo's and the sword's textures to the common profile (compressed, mipmaps). Task 6 had left them uncompressed.

## Task 9
### Repairs
- **New mother** from `concept/characters/mother.png` (Tripo HD v3.5, rig, two presets; ids in `stage2_jobs.json` under `task9`). 38 000 triangles, more than a beast: she is one person in one room and is seen from near.
- **Her hands were broken because of the pose of the model:** `Selena()` believes that palms look at the floor in the rest pose, Tripo's mother stands with the palms to her body. `palms()` reads the direction off the finger bones.
  The folded hands lie on the measured surface of the robe, the left one on the right one.
- **The crust is moon stone:** fourteen flat slabs, each cut by its neighbours, with a pale chamfer and an ember in the cracks; no noise, no round shapes. The slab on the knight's head sits on the brow, his slit stays free.

### Rings 2 to 4
- **Shape and things are two scripts:** `rings_shape.py` (heights, ways, water) and `rings_layout.py` (what stands where); `ring_terrain.py` makes the ground. All three rings use the ground material of ring 1.
- **Low cover plants** (`cover_green`, `cover_red`, `cover_sedge`) are new and made in Blender. Three plants fill the ground instead of hundreds of ferns, so the budget of ring 1 holds; plants fade out nearer than in ring 1.
- **Gates open by what the hero has learnt:** roots burn (fire charge or Leo's heavy blow), red crystals on the boardwalk need the pierce charge or a lunge, the stone gate needs the three shards. Leo never needs a bullet.
- **Quick way home = moon stones.** One stands at the entrance of each ring; they lead to the castle and to every ring whose stone was touched.
- **The mire slows, the deep pulls down** and puts the hero back on the planks with less health. Wisps lead astray; each player has his own, they are not sent.
- **8 kills and the boss bring the dawn** of a ring; 16 to 18 beasts live there at once.
- **The first castle is built from the castle kit,** no new model.
- The pierce charge reaches 14 m through stone.
- **New sounds are synthesized** (`tools/make_sfx.py`). Nothing was bought for this task except the new mother (Tripo).

### Rooms
- **Doors:** observatory and gallery on the west balcony of the hall, armoury on the east one, potion room in the forge. Prices: observatory 6 moon essences, armoury 5 and 6 trophies, potions 4. The gallery opens by the story (after ring 1),
  the mother's door with the key of the First Shooter. Task 10 may change every price in `build_population.py`.
- **The telescope gives starlight,** two pierce essences every five minutes, and two charges at the first look, so nobody stands before the crystals with empty hands.
- **After a dawn there are few beasts left for moon essence,** so the cauldron also makes it from two plants (`moon_plants`).
- Upgrades: `moon_blade`, `light_grip`, `runed_barrel` (armoury), `sturdy_jacket` (more health for both), `potion_belt`. The dummies count nothing, they only shake.
- **The mother's room is bigger than in the art** (20 × 20 m), because a boss with rings of 10 m fights there. Six pillars are the cover from its ray.
- **After the darkness falls the mother wakes in the bed,** the sun rises, and she stands beside it from then on. A real scene belongs to task 10.

### Fights
- **Each side judges only its own hero** (rings, rays, rain), like the bites of task 7. The state of a boss travels in the flags of its row, no extra events.
- **Leo's blade reaches 0.9 m higher against bosses** (`REACH_UP`). The stars of the darkness hang at 3.3 m; before that Leo could not win.
- **A boss that cannot reach anybody strikes where it stands.** Its light opens only when it strikes; a hero behind furniture could stop the fight for ever.
- **The stone knight gets faster the longer it follows** (`rush`), for the same reason: whoever walked backwards never saw his visor open.
- **Whoever missed comes nearer before the next swipe** (`_swipe_range`). Most beasts start a swipe from farther away than it reaches, so that one can step back; before a hero who stood still they clawed the air for ever.
- **The crawler always bursts out before it bites.** It could bite from under the ground, where nobody sees or hits it.
- The darkness was softened by a fifth, because Leo lost every fight at first.

### Playing together
- **Protocol 2.** Health is sent as a share, because jackets change the greatest health.
- **The search on the title waits up to 1.6 s for an answer when somebody stands in the lobby** (`net.answer`), before 0.7 s. On a slow line it gave up and looked again only 12 s later.

### Tests
- `--level=<id>` starts from the title in any place with everything before it done, in a save of its own (`user://test_level.json`).
- `tools/saves/` holds games as 0.2 and 0.3 wrote them, made by hand from the code of those tags.

## Task 10: sound
- **Voices:** all lines of Felix, Mother, the Shooter and the Darkness in the short scenes are spoken, and 26 of Felix's 107 silent lines (first steps into a ring, dawns, bosses, new rooms, the pair). Selena and Leo stay text.
- Takes were cut by the word times of ElevenLabs. The two long takes came without word times: `tools/align_voice.py` finds the lines from pauses and lengths; on a take with known times it was right to about 0.4 s.
- **Music of the new places** is made from the existing tracks while the game runs (`Sfx.MOODS`). The bosses have two recordings of their own, played as they are, also for the darkness: nobody could listen to a changed version. The boss theme plays while the boss is awake and near; after it 15 s without fight music, so that the dawn is heard. A file `<theme>_1.ogg` takes over by itself.

## Task 10: looks
- **The first castle of ring 4 is a ruin**: broken wall tops, a round tower with battlements, empty Gothic windows, an uneven outline, after `concept/locations/heart_night.png`.
- **The swamp water has a material of its own**: dark and mirroring at night, light and clear at dawn, with moving ripples.
- **The moon is a picture with seas and craters** (`assets/textures/moon.png`), dimmed so that it no longer burns out.
- **Beacons:** a cold bowl, a burning bowl, a soft blue column of light 34 m high (`beacon.gdshader`). The column also shows from afar what is already done.

## Task 10: story
- **Short scenes in the engine** (`story.gd`): bars, camera, words, skipped with one key. In a pair each side sees its own copy; the game does not wait for the other one.
- **The finale is at the bed**: she wakes close and lit, both heroes speak when there are two, then names, then free play.
- **A new game as Leo** is offered from the title. He has letters by Selena in place of those by himself, and Felix lines of his own.
- Name tags and the partner's box are hidden while a scene plays.

## Task 10: length and balance
- **A bot with the hands of a person plays the whole game** (`human_brain.gd`, `whole_test.gd`): it reacts late, overlooks strikes, misses, reads, goes home for potions. All numbers of this task come from it. For people the time is only estimated.
- **Nine old beacons, three in each of rings 2 to 4.** Without them these rings were "kill eight, then the boss". A hero kindles a bowl and holds the place against three waves. They lie at the ends of the side paths, so the player sees the whole map. They must burn before the dawn. Beasts they call do not count for the ring and carry 40 % of the usual loot.
- **The way of the beacons:** at a burning beacon one steps to any other that burns, or to the gate. It saves the third walk through the same ring.
- **The bowls stand beside the paths**, not on them: beasts and knights ran into them.
- **Going far away or falling puts a beacon out**, but nothing else is lost.
- **The task marker sends home only when the bag holds enough** for the price. Before, two tufts were enough for the marker to turn, and one door meant four walks.
- **Bosses take 4 hits per phase** (before 3, the last one 5). The sword does a third less to them, or Leo would have won in under a minute.
- **Leo takes 35 % less from bosses**: he has to stand close.
- **Mercy:** every fall before a boss makes its blows 10 % weaker there, down to 60 %. Nobody is told. A person who learns the fight never meets it.
- **A wrong charge takes half a plate of a boss** (two shots), so nobody is stuck for want of the right one.
- **The bear needs three shots** into his star. One was over in three seconds.
- **The moon loads the rifle every 12 s** (before 25), up to 4 charges, 6 and 8 with the reservoir; 2.2 times faster while a boss is awake or a beacon burns up. Selena gets 3 charges when a boss changes. She never has to walk away from a fight for want of charges. The time is real time: aiming slows the world, not the moon.
- **Upgrades are cheaper**, so that a first game buys more than half of them without hunting for it (`tools/economy.py`).

## Task 10: phones
- Things disappear nearer on low and medium quality (72 % and 86 % of the distance). Every new place now draws no more than the hall of 0.3 did.
- **Web:** colours 512, normal maps of walls and props 256, the big flat pictures lossy. The pack is 132 MB (0.3: 91).
- **The browser says that the first start is slow.** It builds its shaders at the first picture; on the PC of the build (Intel UHD 620) this took 75 s to two minutes, in 0.3 just as in 1.0. A second start needs about 20 s.
- On phones and in the browser only one forest stays in memory.

## 1.1: difficulty and voices
- **Three levels** in `assets/data/difficulty.json`; normal is 1.0, number by number. Why: a real player found the beacons too hard.
- **Two kinds of numbers.** Wounds and healing belong to the player (`Game.mine`). Toughness, pauses between attacks, boss phases and beacon waves belong to the beasts (`Game.shared`).
- **A pair of two levels:** each keeps the own wounds, the beasts take the easier level. The highest would punish the weaker player for the choice of the other, and beasts cannot be two things at once.
- The level is a setting, not part of the saved game: it can be lowered in the middle of a fight. After every second fall a line reminds of it.
- Precise shots are the same on all levels: a weak spot still ends a common beast at once.
- Mercy before bosses (10 % per fall) works on top of the level.
- **Measured** with a bot that has the hands of a beginner (`--human=0`), swamp beacons, two runs per level: wounds of 12 on both runs on easy, 123 and 66 on normal; on hard it lost one and two of the three beacons.
- **Version 1.1 does not meet 1.0 online**, as before: the versions must be equal.

## 1.2: what a player found
- **Falling out of the first ring.** The door to ring 2 took away the invisible wall behind the way (`ring2_barrier`) once the ring was won. Beside the way one could walk past the end of the terrain. The wall now stays, only the mist goes.
- **An open way to the next ring is walked through**, without a key: it looks like an open way, so it has to be one. Doors of the castle still ask for E.
- **Whoever falls all the same** comes back to where he stood a second or two before, with a line that says so, not to the bridge. A second fall within 8 s leads to the entrance.
- **`border` in `tools/ring_test.sh`** walks, jumps and slides over every half metre of a ring with all ways open and looks for places without ground. On the old map it finds the hole, on the new ones none in rings 1 to 4.
- **Beasts face the hero** while they wait, back off and recover; they creep sideways and hop aside instead of running in circles. `stars` in the ring test measures how much of the time the star can be hit: wolf 20 → 83 %, lynx 25 → 83 %, stag 60 → 74 %, owl 57 → 82 %, fox 46 → 99 %.
- **Behind an opened gate stands a picture** of the place it leads to (night or day, lit or dark hall). Before, one saw the grey end of the level.
- **Water by day has a shader of its own** (`moat_day.gdshader`), and there is less fog by day: the old one mirrored a beige sky.
- **Steps** are new recordings and 10 dB quieter.

## 1.3: the telescope
- **A picture instead of a table.** The telescope had a list of rings with "dawn" or "night". Now `scripts/ui/telescope.gd` builds a small forest of its own in a SubViewport and shows it through a lens shader (`scope_lens.gdshader`). It uses only models that the game already has.
- **It tells what the table told:** free rings have their morning and animals, the first dark one shows its boss, those behind it are mist and eyes and never come into focus.
- **One world at a time:** the level of the castle is not drawn while the lens is open. The game goes on meanwhile, as at every other station.
- **The tube finds its target** when the hand rests near it, so a finger, a mouse, a stick and the arrow keys all work.
- **What comes through the lens is shown in the lens:** the messages of the game lie behind this page.
- **Felix says nothing before the opening scene;** his hint for the first task waits until it is over. The lines `intro` and `intro_leo` are gone.
- **The book has five pages for the task.** The sixth is found later and is called "One more page".

## 1.4: the forest by day
- **The cause:** stag, lynx, owl and toad are rotten in the model itself, so taking the curse off left them rotten. The drowned, the crawlers and the shades were meant to be gone at dawn, but nothing ever called that part, so they stood and wandered about in free rings. A mistake, not an intention.
- **Living animals take their places** (`CreatureVisuals.DAY`): new bodies of stag, lynx, owl and frog; frogs for the drowned, hedgehogs and hares for the crawlers, deer and foxes for the shades. The change happens in the white flash of the sunrise and whenever one enters a free ring. The stone knights stay, as statues.
- **The bodies never fight:** only idle, eat, walk and run. Tripo's rigs had no usable neck and head, so the skeletons are set by hand in `monsters_day.py` and bound with bone heat.
- **The Cursed Forest is called the Dawn Forest** («Рассветный лес») once its first ring is free, on the map and at the doors.

## After 1.4: together for good, and lists for a finger
- **All versions from 1.4 on play together, for good** (the user's decision). `Net.SPEAKS` stays "1.4" and `Net.PROTOCOL` stays 2, whatever the version of the game: 1.4 lets in only who says "1.4". New messages must be such that an older side can ignore them. Before a release: `GUEST_EXE=<Moonrifle.exe of 1.4> bash tools/coop_test.sh play`, and the same with `HOST_EXE`.
- **Lists are pulled anywhere** (`UiKit.Scroll`): the rows and buttons let the finger through, and pulling presses nothing. The bar is 36 wide on a touch screen (8 before) and 16 on a computer.
- **A brew leaves the list where it was,** and the focus at its button. Each page of the cauldron remembers its own place.
- **The panel takes the height of the screen,** so the list is longer when there is little in the bag.
