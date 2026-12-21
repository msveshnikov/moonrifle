# Moonrifle

A third-person dark-fantasy action game (a compact metroidvania): Selena, a red-haired witch with a long magic rifle,
lives alone with Felix, a sarcastic black cat, in a huge gloomy castle that is bigger inside than outside. She goes
out over the moat into a cursed forest of endless night, hunts corrupted beasts with scarce charges (each beast has a
glowing weak spot — one precise shot kills), brings trophies home, brews essence and forges new charges in the cellar,
opens new rooms of the castle and pushes deeper into the forest. A cleared ring of the forest sees the first dawn.

Free, no ads, source on GitHub. Platforms: PC (mouse), phone (touch + gyro), TV with a gamepad.

**Status:** stage 1 (single-player vertical slice) in production. Plan: `Moonrifle — concept art and tasks.md`,
tasks `task1.md` … `task5.md`.

## Tools
- Godot 4.8: `%USERPROFILE%\OneDrive\Рабочий стол\Godot_v4.8-stable_win64.exe` (export templates 4.8 installed)
- Blender 5.2: `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe` (headless, `-b --factory-startup -P`)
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
The three `build_*` scripts take `-- --only name1,name2` and `-- --no-render`; `terrain.py` takes `-- --no-render`.
`location_sheets.py` reads the Godot screenshots as JPG from `renders/previews/godot/`; copy new ones there by hand.
Conventions are in `decisions.md`, the asset tables in `props_list.md`.
