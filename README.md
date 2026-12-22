<div align="center">

# 🌙 Moonrifle

**A witch, a long magic rifle, a very sarcastic cat, and a castle that is bigger on the inside.**

A third-person dark-fantasy action game, a compact metroidvania made with Godot 4.8.

![Status: in development](https://img.shields.io/badge/status-in%20development-c0392b?style=for-the-badge)
![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf?style=for-the-badge&logo=godotengine&logoColor=white)
![Blender 5.2](https://img.shields.io/badge/Blender-5.2-e87d0d?style=for-the-badge&logo=blender&logoColor=white)
![Free, no ads](https://img.shields.io/badge/free-no%20ads-6c5ce7?style=for-the-badge)

![The castle at night, concept art](concept/locations/castle_exterior_night.png)

<sub>Concept art: the castle, seen from the cursed forest</sub>

</div>

> **There is no playable build yet.** The world, the characters and the empty levels are done; loot, effects and the
> game code come next. What you read below is the design of stage 1, a single-player vertical slice.

## The story

The night over the forest never ends. **Selena**, a red-haired witch, lives alone in a huge gloomy castle with
**Felix**, a black cat who has an opinion about everything. Every trip starts the same way: through the gate, over
the moat, and into the trees, where the beasts have gone wrong.

Clear a ring of the forest, and it sees its first dawn. Die, and you wake up in your own bed, with the cat next to
you: *"Again?"*

## How it plays

| | |
|---|---|
| 🎯 **One precise shot** | Every cursed beast has a glowing weak spot. Hit it and the beast falls at once. Time slows while you aim. |
| 🔮 **Scarce charges** | Moon, fire and burst. Moon charges return slowly in the moonlight, the others you have to craft. |
| ⚗️ **Cauldron and anvil** | Bring trophies home, brew them into essence, and forge new charges in the cellar. |
| 🏰 **A castle to wake up** | Open and light its rooms one by one: great hall, bedroom, forge, greenhouse, library. |
| 🐺 **Cursed forest** | Hares, squirrels, hedgehogs, foxes, wolves and boars, and a bear at the far end. |
| 🌅 **Dawn** | A cleared ring of the forest comes back to life. |

Planned for Windows, the browser and Android: mouse, gamepad, or touch with gyro aiming.

## The world so far

Models from this repository, rendered in Godot.

| | |
|---|---|
| ![Castle at night](renders/previews/levels/outside_exterior_night.jpg) | ![The bridge](renders/previews/levels/outside_bridge_night.jpg) |
| **The castle** from the forest edge | **The bridge**, and the crimson mist far behind |
| ![Great hall](renders/previews/levels/hall_from_gate_night.jpg) | ![Library](renders/previews/levels/library_concept_night.jpg) |
| **Great hall** | **Library** |
| ![Forge](renders/previews/levels/forge_concept_night.jpg) | ![Greenhouse](renders/previews/levels/greenhouse_concept_lit_room.jpg) |
| **Forge** | **Greenhouse**, lit |
| ![Cursed beasts](renders/previews/godot/mobile_pack_night.jpg) | ![The same beasts at dawn](renders/previews/godot/mobile_pack_dawn.jpg) |
| **Cursed beasts** at night, in Godot | **The same beasts** at dawn |

<details>
<summary><b>More concept art</b></summary>
<br>

| | |
|---|---|
| ![Great hall](concept/locations/great_hall_night.png) | ![Forest edge](concept/locations/forest_edge_night.png) |
| ![Forge](concept/locations/forge_basement.png) | ![Bedroom](concept/locations/bedroom.png) |
| ![Greenhouse](concept/locations/greenhouse.png) | ![Library](concept/locations/library.png) |

</details>

## Progress

- [x] Design document and concept art
- [x] [Task 1](task1.md): castle kit, 65 props, moat, bridge and the first forest ring ([report](report_task1.md))
- [x] [Task 2](task2.md): Selena, Felix and the cursed beasts ([report](report_task2.md))
- [x] [Task 3](task3.md): six levels and their lighting ([report](report_task3.md))
- [ ] [Task 4](task4.md): population, loot and effects
- [ ] [Task 5](task5.md): the game itself, with builds for Windows, web and Android

## How it is made

The game is built by [Claude Code](https://claude.com/claude-code) with the
[claude-game-pipeline](https://github.com/msveshnikov/claude-game-pipeline): one task file per stage, each run in its
own session.

**Concept art** (ChatGPT, Gemini) → **models and rigs** (Tripo AI) → **castle, terrain and processing** (Python in
headless Blender) → **levels assembled from JSON** (Godot)

The design document is [in Russian](Moonrifle%20—%20concept%20art%20and%20tasks.md). Every decision and every known
problem is written down in [decisions.md](decisions.md) and [issues.md](issues.md).

---

# For developers

## Tools
- Godot 4.8: `%USERPROFILE%\OneDrive\Рабочий стол\Godot_v4.8-stable_win64.exe` (export templates 4.8 installed)
- Blender 5.2: `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe` (headless, `-b --factory-startup -P`)
- Linux: `godot` 4.8 and `blender` 5.0.1 from the PATH work too, under `xvfb-run -a` on a machine without a screen.
- Tripo AI (Tripo MCP, personal Studio account): characters, furniture, props, trees. Task ids in
  `blender/tripo/tripo_jobs.json`, raw downloads in `blender/tripo/raw/`.
- Concept art: ChatGPT in the Claude desktop built-in browser (or Gemini in AI Studio by hand), `concept/`.
- Deploy: `scp build/web/* build/android/Moonrifle.apk ubuntu@severance.lol:/var/www/maxims/moonrifle/` →
  https://maxims.top/moonrifle/

## Layout
```
concept/        concept art (Godot ignores it)        blender/scripts/  Blender generators
blender/tripo/  Tripo jobs + raw GLBs                  assets/           game assets (glTF, textures, levels, audio)
scripts/ scenes/  Godot code and scenes                renders/          previews and game screenshots
```

## Rebuild
Run from the project folder in Git Bash. `python` = system Python with numpy, Pillow, opencv.

### Task 1: environment and props
```
B="/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"
(cd blender/scripts && python make_textures.py)                          # assets/textures
"$B" -b --factory-startup -P blender/scripts/build_tripo_props.py         # raw Tripo GLBs -> assets/props
"$B" -b --factory-startup -P blender/scripts/build_castle_kit.py          # assets/architecture (interior modules)
"$B" -b --factory-startup -P blender/scripts/build_exterior.py            # facade, gate, bridge, hill
"$B" -b --factory-startup -P blender/scripts/terrain.py                   # terrain, moat, assets/levels/outside_kit.json
"$B" -b --factory-startup -P blender/scripts/preview_outside.py           # night previews of the whole outside
"$B" -b --factory-startup -P blender/scripts/library.py                   # blender/library.blend
bash tools/kit_check/run.sh [folder]                                      # import, collision probes, screenshots in Godot
python blender/scripts/location_sheets.py && python blender/scripts/props_table.py
```

### Task 2: characters
```
B="/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"
"$B" -b --factory-startup -P blender/scripts/build_selena.py              # selena.gltf, rifle.gltf, selena.json (-- --quick: no export)
"$B" -b --factory-startup -P blender/scripts/compare_selena.py            # raw and decimated Selena side by side
"$B" -b --factory-startup -P blender/scripts/build_creatures.py           # seven beasts, *_fx.png, creatures.json (-- wolf fox: only these)
"$B" -b --factory-startup -P blender/scripts/build_felix.py               # felix.gltf, felix.json
bash tools/char_check/previews.sh [names]                                 # strips of all clips, renders/previews/char_*
bash tools/char_check/run.sh [folder]                                     # import, clips, sliding, screenshots in Godot
python blender/scripts/creatures_sheet.py [folder] && python blender/scripts/characters_table.py
```
Raw input: `blender/tripo/raw/{selena,felix,boar}_rigged.glb`, `rifle.glb`, `assets/characters/animals/*.glb`. Shared code: `lib_anim.py`
(poses, IK, export), `lib_beast.py` (four-legged gaits, masks), `beast_clips.py` (attack, hurt, death).

### Task 3: levels
```
python blender/scripts/build_levels.py [ids]                              # assets/levels/<id>_layout.json
bash tools/level_check/run.sh [folder] [walk] [map] [shots [levels [preset [camera]]]]   # RENDERERS="mobile gl_compatibility"
"$B" -b --factory-startup -P blender/scripts/build_level_blends.py -- --assets   # blender/levels/*.blend (--render: check pictures, slow)
python blender/scripts/level_sheets.py <folder>                           # renders/previews/levels, assets/levels/outside_map.png
```
On Linux set `B=blender`.

In task 1 the three `build_*` scripts take `-- --only name1,name2` and `-- --no-render`; `terrain.py` takes `-- --no-render`.
`location_sheets.py` reads the Godot screenshots as JPG from `renders/previews/godot/`; copy new ones there by hand.
Conventions are in `decisions.md`, the asset tables in `props_list.md`.
