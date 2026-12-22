# Issues

## Task 1
- **Outside is heavy when every instance is its own node.** The test scene drew 1.4–3.2 million primitives (shadow passes included)
  and 324–889 draw calls on Mobile, 600–1350 on Compatibility. Task3 should use MultiMesh for trees, ferns, bushes and rocks, limit
  the shadow distance and check the frame rate. The frame rate itself was not measured.
- **Not tested on Android or in a browser**, only on Windows with both renderers (Mobile and Compatibility).
- **Collision was checked with ray probes, not with a walking character**: bridge, path, border, ring-2 barrier, stairs, doors.
- **Light limit:** Godot applies at most 8 omni lights per mesh on Mobile (and by default on Compatibility). Keep that in mind for the
  large meshes: castle_walls, the bridge, big floors.
- One-sided invisible walls: welding removed the back faces of the border, so it blocked from one side only. Fixed in
  `lib_geo.col_faces`; the probes hit it from inside on both sides now.
- `stairs_grand_*` had a small collision gap at the landing. Fixed with a level strip.
- Lamp glass, flames and the chandelier look nearly white with the test exposure. Task3 tunes glow and exposure.
- Moat: seen from low angles at the side, the window reflections break into hard orange specks. Lower `glow_strength` if it distracts.
- Hanging chandelier height, moon and sky are not part of the kit; the sky in the previews is a stand-in.
- The Blender exporter prints "More than one shader node tex image": harmless.
- glTF import in Blender packs textures; `library.py` unpacks them again (44 MB → 13 MB).

## Task 2
- **Not tested on Android or in a browser**, and the frame rate was not measured. Checked on Windows (Intel UHD 620), Mobile and Compatibility.
- **Selena's 2048 textures on mobile:** Godot's import has no size per platform. Task5 can set `process/size_limit=1024` on `selena_*.jpg` and
  `rifle_*.jpg` for the Android build, or ship 1024 everywhere.
- Mobile renders the cursed fur lighter than Compatibility under the same light. `CreatureVisuals` uses `darken` 0.80 and 0.66 for them; tune it with the final night light.
- Small remaining slides while a foot is on the ground (per frame, measured in Godot): Selena run 0.04 m, squirrel run 0.07 m, hare run 0.03 m, the rest ≤ 0.02 m.
- Dead bodies are put on a flat floor: on a slope a side may float or sink a few centimetres.
- Mouths do not open (no jaw bone), so roar and bite are head and body movement only. Felix has `stretch` instead of `yawn`.
- The hedgehog is slow (0.75 m/s) because its legs are 6 cm long. Playing `run` at `speed_scale` 2 gives 1.5 m/s.
- `cast`, `death` and `joy` of Selena keep some footwork of the captured motion.
- Seven Blender EEVEE renders at once hung on the integrated GPU: render the strips one after another.
- Eyes do not close (no eyelids): the sleeping hare, squirrel and hedgehog sit with open eyes. The old `jump` lands with the hind paws a few cm in the air.
- `lunge_m`: hare and squirrel leap ahead inside `attack` and come back, so keep the collision body where it is during the clip.

## Task 3
- **No real GPU, no Android, no browser.** Everything was rendered on a Linux server with a software renderer (Mobile and Compatibility), so the
  **frame rate is unknown**. Worst views at 1280 × 720: 375 draw calls (hall, Compatibility) and 825 000 primitives (outside, forest camera).
- **More than 8 lamps on a mesh** with everything lit: 11 meshes in the hall (worst: `stairs_grand_right`, 12), 2 forge vaults, 1 library window. Godot drops
  the extra lamps there, so light may pop when the player lights a brazier. Shorten a `range` in `build_levels.py` if it shows.
- **Nothing is baked.** Lights are flagged, but levels are built from JSON at run time and a LightmapGI needs a scene saved in the editor.
- The walk check moves a capsule along fixed routes. The third-person camera itself was not tested, only room sizes; the spirals of the library are the tightest place.
- The vaults have no collision; invisible boxes at ceiling height stop the camera and the player.
- Moonbeams are fainter in Compatibility than in Mobile. The crimson mist needed its own brightness there (`mist_wall.gdshader`).
- At dawn the sun stands behind the ring 2 mist and shines through the gaps between the trees.
- The .blend files show the default preset only and approximately: no fog, no sky, lamp strength by eye, no water or flame shaders.
- Built with Blender 5.0.1 (the README names 5.2). Task 1 modules other than `stairs_spiral` were not rebuilt.
- Godot 4.8 under xvfb hung on exit after the window was resized; the map is drawn in a SubViewport for that reason.

## Task 4
- **No real GPU, no Android, no browser**, as in task 3: everything was rendered by a software renderer, so the cost of the particles is unknown.
  `Effects.quality` scales the number of particles; outside has the most of them.
- **No AI.** Beasts and Felix are placed and described, nobody walks, bites or respawns yet. Speeds, distances and times in `behaviours.json` and `respawn` are estimates to be tuned in play.
- **The economy was simulated, not played**: 60 % of the shots kill, one trip after another. The real numbers depend on how hard the aiming is.
- **Trophies have no models and no icons.** On the ground they are a coloured glow only.
- Compatibility shows moonlit ground clearly brighter and moonbeams fainter than Mobile.
- The bodies of black beasts nearly vanish in tree shadow (boar, fox); there only the red rim, the eyes and the weak spot show them.
- The curse lifting from a beast is red smoke at first, close to its usual smoke; if a kill reads badly, raise `curse_lift.energy`.
- Hall lamps: still more than 8 on some meshes with everything lit (see Task 3).
- `Population.spawn_all()` is a paused picture for the screenshots, not a way to start the game.

## Task 5
- **Not tried on a real GPU, a real phone or in a real browser.** The build server has none of them. The game was played by a bot and rendered with a software renderer in
  Mobile and Compatibility; the packed web files were played by the bot too, but outside a browser. Frame rate, touch comfort, the direction of the gyroscope and a gamepad need a human.
- **Nobody has listened to the sound.** Levels were set by measurement. Voice, effects and the synthesized music need an ear.
- **Music is a stand-in**, see `assets/audio/CREDITS.md` for the file names of the real tracks.
- The free plans of ElevenLabs and Suno do not allow commercial use.
- The camera can pass through curtains and plants (they have no collision), most of all beside the bed.
- Beasts go straight to their goal and step aside when something blocks them, without a navigation mesh. In a dense group of trees they may get stuck for a while.
- The Windows file is about 360 MB because the textures are at full size. It is not signed, SmartScreen warns.
- The APK is signed with the debug key: a later build with another key needs a reinstall, which removes the save.
- Outside draws about 1 million triangles and 430 draw calls at the forest edge. If phones are too slow, start with the trees.
- No second ring, no boss of the mist: the crimson wall is the end of stage 1.
