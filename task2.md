# Task 2: Characters and creatures — Moonrifle, stage 1

## Mode: fully autonomous
(same rules as task1.md: no questions, decisions.md, issues.md, never stop early, report_task2.md, look at renders)

## External assets
- Tripo AI (Tripo MCP) for new bodies, rigs and motions; Blender scripts for everything else.
- Do NOT regenerate Selena or the six forest animals: they are ready. New in Tripo: only what is listed below.

## Goal
Every moving thing of stage 1, game-ready, same scale (1 unit = 1 m) and conventions as task1.

## Inputs
- `blender/tripo/raw/selena_rigged.glb` — Selena (Tripo HD, 78-bone Tripo biped rig, 244k tris) with 12 clips:
  idle, walk, run, shoot, the long-named rifle clip (aim + fire, from text-to-motion), jump, hurt,
  victory_celebration, fall, defeat_02, cast_a_spell, jump_down.
- `blender/tripo/raw/rifle.glb` — her rifle (149k tris, long axis Y).
- The artifact "Рыжая ведьма-стрелок" (claude.ai/artifact/MjKMFv74eNPG57Cp5pjinL) shows how the rifle sits in
  R_Hand in the aim pose (grip at 30 % of the length from the stock, barrel toward L_Hand, rifle length ≈ 0.78 ×
  her height) and on the back (on Spine02, barrel up over the shoulder). Copy that logic.
- `assets/characters/animals/{wolf,fox,bear,hare,squirrel,hedgehog}.glb` — copied from
  `C:\My-progs\Godot\forest` (Tripo bodies, clips idle/walk/run/eat/sleep/jump). Their build script:
  forest/tools/tripo/build_animals.py + forest/tools/blender/animals.py (animations).
- `blender/tripo/tripo_jobs.json` — Felix and boar text-to-model tasks.
- concept/locations/forest_edge_night.png — the cursed look of the animals.

## Steps
1. characters_list.md: each character with height, triangle budget, clips, walk/run speeds without foot sliding.
2. **Selena** (`build_selena.py`): remove the stray `Icosphere`, decimate to ≈ 35k tris keeping the face/hair,
   texture 2048 (1024 for mobile via Godot import), height 1.70 m, front −Y. Rename clips to short names:
   idle, walk, run, aim_fire (the long rifle clip), shoot, jump, jump_down, fall, hurt, death (defeat_02),
   cast (cast_a_spell), joy (victory_celebration). Check each clip for root motion; remove horizontal root
   motion (in place), keep vertical. Make an **aim pose** clip (single frame from aim_fire where the barrel is
   level) for the over-the-shoulder aiming state, and an additive-friendly **recoil** clip (short kick).
   Rifle: decimate to ≈ 4k, attach as `WEAPON_rifle` under a `BoneAttachment` socket on R_Hand (export the
   socket transform in a json if glTF can't carry it) plus `MARK_muzzle` at the muzzle. Back slot `SOCKET_back`.
   Render a preview strip of all clips with the rifle (renders/previews/char_selena.png). Feet must not slide.
3. **Felix** (Tripo): get the model from the task id, rig with `tripo_rig_model` topology quadruped, try the
   Tripo quadruped motion presets (idle, walk, sit/lie, a tail flick); if they are missing or bad, bake the
   procedural animal animations like forest/tools/tripo/build_animals.py does. Size: ~0.35 m at the shoulder.
   Clips: idle, walk, sit, sit_idle, lie, yawn (or stretch). Emissive amber eyes.
4. **Boar** (Tripo): rig quadruped, rename bones to the animals.py names, bake idle/walk/run/attack(charge)/hurt/
   death. 0.9 m at the shoulder.
5. **Cursed animals** (all six forest animals + boar): keep the meshes and clips, add the curse at material level
   so it can be dialled per ring and turned off at dawn: a `curse` shader parameter (darken + desaturate + crimson
   rim/fresnel), emissive red eyes (find the eyes: mask from texture or the head bone + raycast), smoke/sparks are
   particles in Godot (task4/5). Add missing clips each animal needs for combat: `attack` (bite/lunge/swipe),
   `hurt`, `death` (procedural, like animals.py, same bone names). Scale them up to threatening size where the
   art does (wolf 0.9 m shoulder, bear 1.4 m, fox 0.6 m, hare 0.45 m, squirrel 0.3 m, hedgehog 0.3 m).
   **Weak spot**: per animal a `WEAK_spot` socket (bone + offset) — wolf chest, bear chest, fox head, hare back,
   squirrel tail root, hedgehog belly, boar forehead — a glowing crimson emissive decal/orb there. Write them to
   assets/characters/creatures.json (scale, speeds, sockets, hit radius of the weak spot, HP, damage).
6. Preview strips and a contact sheet of all creatures, cursed and clean (dawn) look, next to the concept art.

## Result
characters_list.md, assets/characters/*.glb|gltf with clips, creatures.json, previews, report_task2.md. Commit.
