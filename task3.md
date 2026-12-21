# Task 3: Empty levels — Moonrifle, stage 1

## Mode: fully autonomous
(same rules as task1.md: no questions, decisions.md, issues.md, never stop early, report_task3.md, look at renders)

## Goal
Assemble from task1 assets the empty levels of stage 1 and write them as JSON for Godot. The castle is
"bigger inside than outside": **every room is its own level** (scene) linked by doors, so rooms can be added forever.

## Levels
| id | What | Size |
|---|---|---|
| `hall` | Great hall hub (concept great_hall_night): 2 floors + galleries, two spiral stairs, doors to every room, the main gate to the outside, stairs down to the cellar | ~24×30 m, 12 m high |
| `bedroom` | Selena's tower bedroom (concept bedroom): bed = respawn point, Felix's spot beside it | ~9 m round |
| `forge` | Cellar alchemical forge (concept forge_basement): cauldron station, rune anvil station, bullet rack, trophy shelves | ~14×12 m vaulted |
| `greenhouse` | Glass-domed greenhouse, locked at start; dark until lit; fire-flower and burst-pod planters (stations for fire and burst ammo) | ~14 m round |
| `library` | Tall library, locked at start; lectern (lore), rune bench (rifle upgrade) | ~16×12 m, 3 tiers |
| `outside` | Castle facade + gate + bridge over the moat + forest ring 1 (the light edge, concept forest_edge_night) | ~120×120 m |

## Steps
1. Plan each layout from the art; keep rooms compact and readable from a third-person camera (ceilings ≥ 4 m,
   corridors ≥ 3 m, nothing that traps the camera). Write the plan in decisions.md.
2. Place architecture, Tripo props and terrain; the hall and the outside are the most detailed.
3. Markers (empties, front −Y): `MARK_spawn` (per entry: `MARK_spawn_from_<level>`), `INT_door_<target>`
   (+ `locked`, `cost` in the JSON), `MARK_respawn` (bed), `MARK_felix_*` (gate, bed, forge, library),
   `INT_station_cauldron`, `INT_station_anvil`, `INT_station_fireflower`, `INT_station_burstpod`,
   `INT_station_lectern`, `INT_station_runebench`, `INT_light_*` (a candle/brazier group the player lights to light
   a new room), outside: `MARK_beast_<kind>_*` spawn zones (by distance from the gate: hare/squirrel/hedgehog near,
   fox/wolf mid, boar/bear far), `MARK_trophy_cache` default spot, `AREA_ring1`, `AREA_ring2_blocked` (barrier of
   crimson mist that needs a new ammo type — the hook for stage 2+), `kill_y`.
4. Lighting presets per level: `night` (default), `dark_room` (before lighting), `lit_room`, `dawn` (outside, after
   ring 1 is cleared). Castle lighting is baked-friendly: static lights flagged `bake`, dynamic only near the hero.
5. Render every level in every preset from the camera of its concept art; compare side by side; fix.
6. Write `assets/levels/<id>_layout.json` (instances, markers, doors, areas, lighting presets, kill_y, map rect)
   and a top-down plan render of `outside` for the map.

## Result
Level .blend files, 6 layout JSONs, renders, report_task3.md. Commit.
