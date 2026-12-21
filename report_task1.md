# Report: task 1, environment and props

Done and committed locally (not pushed). Every step of task1.md is finished.

## What was built
- **65 props** from 61 Tripo models (the 26 given + 35 new) in `assets/props`: real sizes, front, pivot, collision, flames and lights.
- **68 castle modules** in `assets/architecture`: walls, windows with moonbeams, doors, floors, vaults, galleries, straight, spiral and
  grand stairs, the round bedroom, the greenhouse, the cellar.
- **Outside:** castle facade with the observatory, opening gate, bridge, rock, moat, forest ring 1 with the path, three branches, clearings and
  invisible borders, plus a ready scatter of 796 trees, plants, rocks and lanterns in `assets/levels/outside_kit.json`.
- **Godot shaders** in `assets/materials` (ground, moat, flame, moonbeam) and `scripts/kit_materials.gd`, which applies them.
- **Documents:** props_list.md, decisions.md, issues.md, README "Rebuild"; `blender/library.blend` for browsing.
- **Previews:** every asset, and `renders/previews/locations/<location>.jpg` with the concept art beside it.

## Checked
- All files import into Godot 4.8 without errors. Part of each of the five rooms and the whole outside were assembled and photographed
  on Mobile and Compatibility (Windows).
- Ray probes confirmed the floor of the bridge and path, the borders, ring-2 barrier, stairs, galleries, a door open and closed.
- Compared with the art: castle silhouette, gate, bridge, hall, forge and furniture are close. The art is denser in detail and warmer;
  that is left to the layout, sky, fog and lights of task3.

## Not checked
- Frame rate, Android and the browser. A walking character (there is none yet).

## For the next tasks
- **Task2:** the front of a model is +Z in Godot; units are metres. `rifle_brackets` has `MARK_rifle` for the rifle on the wall.
- **Task3:**
  - Read decisions.md first (wall origins, vault heights, round room). Call `KitMaterials.apply()` on every instance.
  - Place the six outside pieces at (0, 0, 0), then read `outside_kit.json`. **Use MultiMesh**: as single nodes the outside draws up to 3.2 M
    primitives and 1350 draw calls. The trunk and rock collisions then have to be added separately.
  - The kit has no sky, moon, fog or `MARK_beast_*` zones. Clearings in the JSON (bridgehead, east, west, bear, cross) suit them.
  - There is no project.godot yet: set `rendering/anti_aliasing/quality/msaa_3d.android=0` when creating it.
  - `tools/kit_check/test.gd` shows working room assemblies to copy from.
- **Task4:** beasts must stay within x −52…52, z 25…97. Put lights out through `lit` in the flame shader and the `LIGHT_D_*` nodes.
- **Task5:** `INT_door` and `INT_gateleaf_L/R` turn on rotation.y, their collision turns with them. Delete `ring2_barrier` to open ring 2.
  Moat at dawn: `moon_strength` = 0.
