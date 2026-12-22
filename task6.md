# Task 6: Leo — body, animations, sword fighting

## Mode: fully autonomous
No questions; append choices to `decisions.md`, problems to `issues.md`, finish with the report file, never stop early. Load the
`game-pipeline` skill first. Read `Moonrifle — stage 2.md` (the design, binding), `decisions.md`, `issues.md` and the latest reports.
Look at rendered pictures of everything you make. Other limits: no signed Tripo URLs or secrets in files; 3D MSAA off on
Android only, also in every SubViewport; old saves must keep loading; the single-player game must keep passing `tools/autotest.sh`.
All text and speech in Russian and English. Check Russian stress in speech as in task 5.

## Inputs
- `blender/tripo/stage2_jobs.json`: Tripo tasks for Leo and his sword. Use the Leo variant marked `chosen`.
- `blender/scripts/build_selena.py`, `scripts/hero.gd`, `hero_input*.gd`: do for Leo what was done for Selena.

## Steps
1. Rig Leo in Tripo (biped), list ALL biped motion presets and retarget: idle, walk, run, jump, fall, land, hurt, death, joy, sword
   slashes, heavy attack, block, dodge/roll, drink, throw, wave. Missing sword moves: `tripo_text_to_motion`, then own keyframes.
2. `build_leo.py`: ~35k triangles, 1.80 m, in-place clips, short names, loops, `WEAPON_sword` with `SOCKET_hand` and `SOCKET_back`,
   `MARK_blade_base` / `MARK_blade_tip` for the trail and hit sweep, `leo.json` with hit windows. Face and hair compared with the
   original in close-ups. Next to Selena he must look like her brother: same world, slightly taller, broad shoulders.
3. Split `hero.gd` into a common base and `hero_selena.gd` / `hero_leo.gd`. No behaviour change for Selena.
4. Leo's verbs from the design: three-hit combo, heavy attack, running lunge, block and parry, dodge, stamina. The hit is a sweep of
   the blade during the hit window, weak spot before body. Hit stop, trail, sparks, camera shake (can be switched off), sounds.
5. Controls on mouse and keyboard, gamepad and touch; touch buttons and hints change with the hero.
6. Beasts react to a sword: stagger, parry opens the weak spot. `--hero=leo` starts the game with him for tests.
7. Autotest for Leo: every verb, killing each beast of ring 1, dying and waking up.

## Result
Leo playable alone in the existing world with `--hero=leo`, previews `renders/previews/char_leo.png` and one picture with
Selena, updated `characters_list.md`, `report_task6.md`, both autotests pass. Commit locally; do not push or deploy.
