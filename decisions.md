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
