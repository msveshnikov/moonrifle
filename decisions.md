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
