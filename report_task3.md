# Report: task 3, levels and lighting

Committed locally (not pushed). Every step of task3.md is finished.

## What was built
- **Six levels** as JSON in `assets/levels/`: hall (327 instances), bedroom (37), forge (99), greenhouse (71), library (182), outside (842).
  All markers, doors, stations, light groups, areas and spawn zones of task3.md are in them.
- **Presets:** night, dark_room and lit_room for the rooms, night and dawn outside.
- **Godot side:** `scripts/level_builder.gd` builds a level and switches its light; `night_sky.gdshader`, `mist_wall.gdshader`.
- **Eleven new kit modules**: wide arches, hall vault, wide cellar vault, landings, short galleries, cellar stairs, hearth, rune seal.
- **Blender:** `blender/levels/<id>.blend` plus the shared `_assets.blend`.
- **Map:** `assets/levels/outside_map.png`.
- **Pictures** in `renders/previews/levels`: every camera in every preset, `compare_<level>.jpg` (concept art | Mobile | Compatibility), `presets.jpg`.
- **Tool:** `tools/level_check/run.sh` (walk check, map, screenshots) in a temporary project.

## Checked
- **Walk check in Godot, passed:** every marker stands on a floor and is free, a body walks all 19 routes (both library spirals, stairs to the forge,
  bridge to the bear), and 30 runners aimed at the border of the forest did not get out.
- Every level in every preset, 44 views in each of the two renderers, against the concept art. Fixed on the way: lamps too pale, sky and castle washed
  out by fog, garish mist (almost black in Compatibility), blocked cameras.
- All six .blend files build and find their textures.

## Different from the art
- The hall is wider and lighter than the picture, with two straight-sided flights instead of sweeping spirals, and the floor does not reflect.
- The castle stands closer and the bridge is seen from the front. No visible steam, smoke or water jets yet: that is task 4.

## Not checked
- Frame rate, a real GPU, Android, the browser. No light is baked. See issues.md.

## For the next tasks
- Read "Task 3" in decisions.md, it has the JSON format.
- `var level := LevelBuilder.build("hall")`, `add_child(level)`, `LevelBuilder.apply_preset(level, "night")`, `LevelBuilder.set_lit(level, "INT_light_hall_1", true)`.
- **Task 4:** door costs are placeholders; beast zones carry `kind`, `count`, `radius`; `fx` of a station is the point for its effect.
- **Task 5:** spawn at `MARK_spawn_from_<level>`, wake up at `MARK_respawn`, fall below `kill_y`. Measure the frame rate first.
