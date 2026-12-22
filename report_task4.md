# Report: task 4, population, loot and effects

Committed and pushed. Every step of task4.md is finished.

## What was built
- **Felix:** ten posts in the six levels (parapet, bed, forge stairs, piles of books, and more), with a walk loop and following in the hall. He never passes the gate.
- **Ring 1:** 12 zones with 16 beasts: hare 3, squirrel 2, hedgehog 2, fox 3, wolf 3, boar 2, bear 1. Each zone has a curse strength, a behaviour for night
  and dawn, a walk, a place to flee to, a leash and respawn rules.
- **Loot:** `assets/data/loot.json` with seven trophies, drop tables, recipes for the moon, fire and burst essences and charges, rune bench upgrades, door prices.
- **Effects:** `assets/data/effects.json` has everything on the list of task4.md, plus fountain drops, trophy glow and one shots for the stations.
- **Godot side:** `scripts/population.gd` and `scripts/effects.gd` read these files.
- **Files:** `assets/levels/<id>_population.json`, described in README.md. All data comes from `blender/scripts/build_population.py`.
- **Pictures** in `renders/previews/levels`: `population_beasts.jpg`, `population_rooms.jpg`, `effects.jpg`, `light_sweep.jpg`, and every old camera again.

## Checked
- **In Godot, passed:** Felix's loop, every beast's place, walk and flight path is free for a body of its size; all names of effects and clips exist;
  the walk check of task 3 still passes after the layout changes.
- **Economy**, 2000 simulated players: greenhouse on trip 2, library on trip 3, bear on trip 5 (medians). Nobody got stuck.
- **By eye:** every level in every preset in both renderers. Fixed on the way: white brew and flames, hall and bedroom too light, beasts too pale,
  a boar walk through roots, Felix floating above his books, a trophy glow that went out at once.

## Different from the art
- Trophies are only a glow. The moon, the castle and the hall floor keep the differences of task 3.
- Beasts carry the weak spot as a glowing star, brighter than the small cracks in the art, so that it can be aimed at.

## Not checked
- Frame rate, a real GPU, Android, the browser, and how it plays. See issues.md.

## For the next tasks
- Read "Population, loot and effects" in README.md and "Task 4" in decisions.md.
- **Task 5:** build the AI on `zones`, `actors` and `behaviours.json`; call `pop.trigger(...)` on events and `pop.drop(...)` for trophies; measure the frame rate first.
- Still needed: models or icons for the trophies, texts for Felix's `lines`.
