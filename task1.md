# Task 1: Environment and props (Blender + Tripo) — Moonrifle, stage 1

## Mode: fully autonomous
- Don't ask questions or wait for confirmation. Make every decision yourself and record it in decisions.md.
- If something is unclear in the concept art, choose a reasonable option in the target style and continue.
- Don't wait for Blender MCP, Godot MCP or other tools to connect. Run Blender from the command line with Python
  scripts: `"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup -P script.py -- args`.
- If a step fails, try another approach. If that fails too, record the problem in issues.md and move on.
- Don't stop until the task is complete. At the end write report_task1.md: what was done, what did not work.
- Look at your results (preview renders, contact sheets) and compare with the concept art before calling anything done.

## External assets
- **This project uses Tripo AI** (Tripo MCP, the user's personal Studio account, ~20 000 credits to spend this month)
  for everything that matters visually: furniture, props, trees, rocks, characters. Architecture (walls, floors,
  stairs, towers, the moat, the bridge, terrain) is built by Blender scripts.
- Tripo prompts end with the style tail from the design doc. Text-to-model HD `v3.5-20261108`, `texture: true`,
  `pbr: true`, face_limit 2–8k for props. Look at every result; regenerate a bad one (new idempotency key).
- Sounds/music are not part of this task.
- Free assets only if something is downloaded (CC0/CC-BY), each listed in assets/CREDITS.md.

## Goal
Build the 3D kit for the castle interiors and the area outside the gate (moat, bridge, forest ring 1) in the style
of the concept art: stylized dark fantasy, hand-painted, chunky readable shapes, moonlight vs warm candle light.

## Inputs
- `Moonrifle — concept art and tasks.md` (style block, scope of stage 1)
- concept/locations/: castle_exterior_night, great_hall_night, forest_edge_night, forge_basement, bedroom
  (+ greenhouse, library if present)
- `blender/tripo/tripo_jobs.json`: Tripo task ids of 20 castle props and 6 forest pieces already generated
- Reference project with the same pipeline: `C:\My-progs\Godot\forest` (terrain.py, paint.py, environment.py)

## Steps
1. Study the art. Write props_list.md per location (hall, bedroom, forge, greenhouse, library, gate+bridge+moat,
   forest ring 1): structures, interactive objects, light sources, set dressing.
2. **Tripo props**: for every entry in tripo_jobs.json `castle_props` and `forest`, read the task, export the model
   as glb (texture_size 1024; 2048 for cauldron, anvil, bed, fireplace), curl it to blender/tripo/raw/props/.
   Then `blender/scripts/build_tripo_props.py`: import, turn to the front = −Y convention, scale to real size
   (table in props_list.md: bed 2.2 m long, bookshelf 2.6 m tall, cauldron 1.1 m, anvil 0.9 m, candelabrum 1.8 m,
   wall torch 0.6 m, lantern post 2.4 m, oak 9–12 m, fir 12–16 m, dead tree 6–8 m, boulder 2 m, log 4 m...),
   decimate to the target triangle budget (props ≤ 4k, big furniture ≤ 8k, trees ≤ 6k), texture ≤ 1024 JPEG,
   pivot at the centre of the base, add a `*-colonly` box/convex collision, export glTF to assets/props/.
   Generate missing pieces in Tripo if the art needs them (e.g. the portcullis-gate doors, a spiral stair
   newel, banners, ancestor portrait frames, a rune workbench for the library, greenhouse planters).
3. **Procedural castle kit** (`lib_geo.py`, `lib_tex.py`, `build_castle_kit.py`): numpy-painted tileable stone
   (worn black-and-white floor tiles, big grey wall blocks, dark slate roof), wood planks, iron; modules on a 1 m
   grid: wall 4 m high with/without lancet window (real opening + moonbeam card), arched doorway with `INT_door`
   leaf (pivot on hinge, `MARK_door_in/out`), vaulted ceiling section, floor tile, stair flight, spiral staircase,
   wooden gallery with balustrade, pillar, cellar vault. Everything with world-scale UVs.
4. **Exterior**: castle facade/shell seen from the forest (towers with pointed roofs, the observatory dome, lit and
   dark windows as emissive), the main gate (`INT_gate`), the stone bridge with parapets and lantern posts,
   the moat (water mesh with depth in vertex colour, shader like forest/assets/materials/water.gdshader but dark
   with moon reflections), the rocky hill. It is a backdrop + the walkable bridge, not an enterable building
   (the interior is the separate "bigger inside" hall).
5. **Forest ring 1 terrain** (`terrain.py`): ~120×120 m around the castle front, painted ground (moss, dirt path,
   fallen needles), the path from the bridge into the woods, gentle hills, an invisible border with dense trees.
6. Light sources: candles, torches, lanterns, the cauldron fire, the chandelier get `LIGHT_*` points (RAW export,
   ×1/30) and emissive flame cards; mark which are baked (static) and which are dynamic.
7. Collisions and node prefixes per the conventions in 03 of the pipeline; write them into decisions.md.
8. Preview renders of every asset and a contact sheet per location → renders/previews/. Compare with the art.

## Result
props_list.md, decisions.md (conventions), blender/*.blend libraries, assets/architecture + assets/props glTF,
assets/textures, preview renders and contact sheets, README "Rebuild" section, report_task1.md. Commit.
