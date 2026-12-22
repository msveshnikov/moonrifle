# Task 8: creatures, bosses, Leo's and Selena's mother, props of the new places

## Mode: fully autonomous
No questions; append choices to `decisions.md`, problems to `issues.md`, finish with the report file, never stop early. Load the
`game-pipeline` skill first. Read `Moonrifle — stage 2.md` (the design, binding), `decisions.md`, `issues.md` and the latest reports.
Look at rendered pictures of everything you make. Other limits: no signed Tripo URLs or secrets in files; 3D MSAA off on
Android only, also in every SubViewport; old saves must keep loading; the single-player game must keep passing `tools/autotest.sh`.
All text and speech in Russian and English. Check Russian stress in speech as in task 5.

## Inputs
`blender/tripo/stage2_jobs.json` (what is already ordered), `build_tripo_props.py`, the beast scripts of task 2, design tables.

## Steps
1. Concept art for the thicket, the swamp, the Heart and the observatory: ChatGPT in the built-in browser with an existing picture
   as the style reference. The free plan gives about five a day: if it runs out, write `concept/PROMPTS_todo.md` and work from the
   design text. Do not wait.
2. New beasts: stag, lynx, owl, drowned man, giant toad, crawler, stone knight, shade. Clips: idle, walk, run (or fly), attack, hurt,
   death, plus one special each. Weak spot, curse and dawn look, numbers in `creatures.json`; armour shell as a separate mesh
   that can break, usable on several beasts. The human-like ones use Tripo biped presets.
3. Bosses: Leshy, Mother Mire, the First Shooter, the darkness of the finale. Three phases each with readable wind-ups; clips and
   weak spots per phase in `bosses.json`.
4. The mother asleep and awake, with a family likeness to both heroes.
5. Props and kit parts: giant trees and root bridges, mushrooms, forester's hut, boardwalks, reeds, sunken houses, will-o'-wisps,
   standing stones, ruins, graves, telescope, armour racks, sword bench, training dummy, potion table, portraits, ritual circle, bed.
6. Budgets for phones as in stage 1, everything imported and photographed in Godot on both renderers.

## Result
Contact sheets next to the art, `props_list.md` and `characters_list.md` updated, `report_task8.md`. Commit locally.
