# Report: task 2, characters and creatures

Done and committed locally (not pushed). Every step of task2.md is finished.

## What was built
- **Selena** (`selena.gltf`): 35 000 triangles, 1.70 m (1.97 m with the hat), 24 clips, rifle in the hand socket, a second socket on the back.
  **Rifle** alone: `rifle.gltf`, 1.33 m, 5200 triangles, `MARK_muzzle`.
- **Felix** (`felix.gltf`): 0.35 m at the shoulder, own skeleton, glowing amber eyes; idle, walk, sit, sit_idle, lie_down, lie, stretch.
- **Seven beasts** (wolf, fox, bear, hare, squirrel, hedgehog, boar): idle, walk, run, attack, hurt, death, eat; the six animals also sleep and jump;
  bear `roar`, boar `charge`. Sizes, speeds, weak spots, damage and clip timing in `creatures.json`.
- **Godot side:** `assets/materials/creature.gdshader`, `weak_spot.gdshader`, `scripts/creature_visuals.gd`.
- **Tools:** `tools/char_check/run.sh` (test in a temporary project), `previews.sh` (strips).
- **Previews** in `renders/previews`: `char_<name>` (every clip), `creatures_contact.jpg` (cursed, dawn, concept art), `selena_decimation.jpg`,
  `godot/{mobile,compat}_*.jpg`.

## Checked
- Selena before and after decimation in close-ups: face, eyes, hat and hands look the same, the hair is slightly lumpier.
- Frames of every clip of every character: no torn skin, the rifle sits in both hands in `aim`, dead bodies lie on the ground.
- Godot 4.8, Mobile and Compatibility on Windows: everything imports, every clip exists and moves, lengths match the JSON, loops close
  without a jump, sockets are present, weak spots lie on the skin.
- Feet, measured in Godot per frame while on the ground: ≤ 0.02 m, except run of Selena 0.04, hare 0.03 and squirrel 0.07.
- Against `forest_edge_night.png`: dark bodies, red eyes and red star match. The art has denser fur, open mouths and red smoke; smoke is task4.

## Not checked
- Android, browser, frame rate. Blending between clips and the additive `recoil` in an AnimationTree. Slopes.

## For the next tasks
- Read "Task 2" in decisions.md; clip tables are in characters_list.md.
- **Beasts:** `var n := CreatureVisuals.spawn("wolf", 0.8)`; `CreatureVisuals.of(n).curse` 0…1, `fade_curse(0.0, 4.0)` at dawn, `hit_flash()`,
  `weak_position()` + `info.weak_spot.radius` for the hit test. Attack damage lands inside `hit_window`.
- **Loops** are not stored in glTF: `CreatureVisuals.set_loops(player, CreatureVisuals.data("selena").clips)` for Selena; `spawn` does it for the rest.
- **Speeds, m/s (walk / run):** Selena 1.15 / 4.18, Felix 0.40, wolf 0.83 / 5.23, fox 0.74 / 3.89, bear 0.73 / 3.02, hare 1.20 / 6.08,
  squirrel 0.97 / 3.64, hedgehog 0.22 / 0.75, boar 0.77 / 4.31 (charge 4.62). For another speed set `speed_scale`.
- **Rifle:** `*_rifle`, `aim*`, `shoot` need it in `SOCKET_hand`, the other clips in `SOCKET_back`: `rifle.reparent(socket, false)`.
- **Aiming:** `aim` / `aim_walk` as base, `shoot` or the additive `recoil` on top; bones for an upper-body filter are in `selena.json`.
- **Weak spots that hide:** the bear shows its chest in `roar` and `attack`, the hedgehog its belly only in `attack` (`weak_open` in the JSON).
- **Task3:** Felix's paws need about 0.4 × 0.8 m of flat surface at each post. **Task4:** smoke and sparks on `WEAK_spot` and `MARK_mouth`.
- **Task5:** 3D MSAA off on Android only; consider 1024 textures for Selena on Android (issues.md).
