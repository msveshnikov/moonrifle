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
- **The build server has no GPU, phone or browser.** The author played 0.1, everything else is unknown. The game was played by a bot and rendered with a software renderer in
  Mobile and Compatibility; the packed web files were played by the bot too, but outside a browser. Frame rate, touch comfort, the direction of the gyroscope and a gamepad need a human.
- **Nobody has listened to the sound.** Levels were set by measurement. The author liked 0.1; the volume of the new music (0.2) still need an ear.
- The free plans of ElevenLabs and Suno do not allow commercial use.
- The camera can pass through curtains and plants (they have no collision), most of all beside the bed.
- Beasts go straight to their goal and step aside when something blocks them, without a navigation mesh. In a dense group of trees they may get stuck for a while.
- The Windows file is about 360 MB because the textures are at full size. It is not signed, SmartScreen warns.
- The APK is signed with the debug key: a later build with another key needs a reinstall, which removes the save.
- Outside draws about 1 million triangles and 430 draw calls at the forest edge. If phones are too slow, start with the trees.
- No second ring, no boss of the mist: the crimson wall is the end of stage 1.

## Task 6
- **Felix still talks to Selena.** With `--hero=leo` he says "проснулась" and "the rifle is on your back". These lines are voiced; Leo needs lines of his own (task 10).
- **No human has played Leo.** Timing was tuned on sequences of frames, by statistics and by a bot. Mouse, gamepad and phone feel, and the sound, need a person.
  The gamepad was not tried at all; the touch buttons were pressed by the bot.
- `hurt_leo` and `hero_death_leo` are Selena's sounds at a lower pitch. The other new sounds are synthesized and nobody has listened to them.
- **Small and quick beasts:** about one cut in eight misses a squirrel (hopping, 0.3 m high). All others are hit whenever Leo stands free; a rock or a trunk between them stops the blade on purpose.
- **An unaware bear dies in one combo:** the second cut makes it rear up and shows the weak spot, the third one goes in. Raise `sword.body.bear` or its answer in task 7 or 10 if this is too easy.
- The coat may cut slightly into the thigh in the roll and in the deepest lunge.
- Runes, charges and upgrades still speak of the rifle; Leo's upgrades come with task 10. The hooks `Game.effect("sword_damage")` and `Game.effect("stamina_cost")` exist.
- The puppet hero was tested inside one game, not over a network.
- Loading a save made by 0.2 was not tried with a real file. (Done in task 7: works.)
- One of nine headless runs of `autotest.sh leo` at 20 frames a second gave no result within 100 s while Blender was busy on the same machine; the other eight passed. Not explained.

## Task 7
- **Nobody has played this as two people.** Everything below was done by bots on one computer. Feel of the fight for two, difficulty, gestures and all new sounds need people.
- **An update of the Android app from 0.2 needs a new installation, and that deletes the save.** The 0.2 APK was signed on the server with another debug key. From 0.3 on the key is the one of this PC (`~/.android/debug.keystore`).
- **The relay is a shared one without accounts.** A changed client could cheat its partner within the limits that are checked (types, ranges, distances). It cannot touch the partner's own save or bag.
- **With a round trip of 400 ms** the partner is shown 300 to 400 ms late. Own moves, hits and dodges are not delayed.
- **After a broken line** beasts both had killed or wounded in their own copies are put together by the owner of the level; what the other one did to them in that minute may be lost, his loot is not.
- New lines of Felix (`pair`, `pair_left`, `q_ring_pair`) are text only.
- `callable = object.method` does not keep a `RefCounted` alive: a timer with `link.close` closed the socket at once and the last message was lost on a slow line. Use `func(): link.close()`.
- A texture that is loaded inside `_draw` and held by nobody is drawn white. `UiKit.icon_texture` keeps them.
- `PORT=1 TO=$PORT cmd` in bash: the second one sees the new value. The proxy of the test talked to itself.
- `ERROR: Parameter "material" is null` in headless runs comes from the dummy renderer; 0.2 prints it too.
- **The web build of 0.3 was never started in a browser,** see `report_task7.md`. Only its pack was tested, in the desktop engine.

## Task 8
- **No concept art for the thicket, the swamp, the Heart and the observatory.** The built-in browser refused ChatGPT. Ready prompts: `concept/PROMPTS_todo.md`.
- **No beast and no boss of stage 2 has been fought.** `beast.gd` knows none of the new moves (charge, pounce, dive, tongue, burrow, statue, fade), and no code runs the phases of `bosses.json`. That is task 9. All numbers are first guesses.
- **No sounds** for the new beasts, bosses, the mother or the new things.
- **Not tried on a phone.** Triangles, bones and texture sizes are inside the budgets of stage 1; the example scenes draw 45 to 170 calls with 440 to 490 thousand triangles outside, shadow passes included.
- `hollow_log` looks like a tunnel, but its hole is crooked and too narrow for a hero. It is a trunk to go around.
- The shell on a head (knight, lynx) covers the eyes too. Readable, but the beast loses its look while the shell is whole.
- Fingers of the people-like ones move as one (small skeleton). Close pictures of hands should be avoided.
- The mother's hair grows out of the model like a cap. It looks right from two metres; in the last scene keep the camera at that distance or use her sleeping face, which was checked close up.
- In a mirror of still water `moat_water` paints the lit windows of the castle. Away from the castle set `glow_strength` 0 and `facade_z` 1000 on a copy (see `tools/kit_check/stage2.gd`).
- A particle system that is added with `emitting = true` throws its first puff at the origin, before the node gets its place. Start it deferred.
- Vertex colours of glTF files are exported only when they are the active colour of the mesh in Blender.
- **(solved in task 9, a fault of the test)** `coop_test.sh bad` fails now and then (2 of 6 runs; 0 of 3 on the commit before). Once Selena's bot did not fire a single shot at the resting hare in 30 s, not explained, and every later step failed because of it
  (among them script errors about `roar` and `swipes`: the test puts a hare into the state REST, which only bears and boars use). Once "the hall is his now" was asked the moment Selena's new level was known: the message about
  the owner may come a moment later on a slow line; waiting for it with `until` would be right. The code of the pair was not changed in this task.

## Task 9
- **Why the crust of task 8 was white:** `export_vertex_color="ACTIVE"` wrote a white `COLOR_0` and the real colours into `COLOR_1`. `MATERIAL` is right when the material reads the colours. No other model has a `COLOR_1` (checked).
- **`coop_test.sh bad` failing now and then: three causes, all solved.** (1) The test put Selena 14 m from the hare without looking whether a tree stood between: 6 of 40 places gave no shot at all, now none.
  (2) "The hall is his now" was asked before the word of the owner had come. (3) **A fault of the game:** the search on the title gave up after 0.7 s although somebody stood in the lobby (see `decisions.md`).
- Two pair tests at once need ports of their own (a run takes `PORT` and `PORT + 1`). A second run on the same port answered for the first one and died in the middle of it; the script now refuses a busy port.
- A tour that begins inside an arena shows the bar of the boss although it sleeps. Only in tours.
- `hits` of Leo's bot in the logs are presses of the button, not hits.
- `ERROR: Parameter "material" is null` in headless runs is old and harmless.
- Fingers and hair of the new mother: see task 8, still true from close by. When she sits up in bed her stiff dress would stand in the air, so the blanket stays on her lap.
- Wall niches have no floor behind them; one sees it only with a bright sky, so only the mother's room got a slab there.
- The bots found three faults in the last runs: the crawler that bit from under the ground, the drowned one that clawed the air (both solved, see `decisions.md`), and a test that set the hero on top of a rock or a stump. It now looks for level, open ground.
- A beast in the mire does not reach a hero who stands on something a metre high, and does not climb over the boardwalk.
- `coop_test.sh bad_mother` asked for the boss before the news of it had crossed the slow line (0.1 s). Solved in the test.

## Task 10: sound
- Suno's free plan had no download credits left for the game's session. The user downloaded the two songs "Moonrifle - Boss" by hand on 2026-12-23; they are `boss_1.ogg` and `boss_2.ogg`. Five places (thicket, swamp, heart, the mother's room, credits) still play old tracks, changed. Nothing was bought.
- ElevenLabs: solved in 1.1, a Starter plan was bought and every line of Felix is spoken.
- Nobody has listened to the new voices, their Russian stress or the changed music. In a browser the music is only slower: effects on the bus are not expected to work there (not checked).

## Task 10: play
- The task "make a charge" could send the player to the cauldron for a recipe that gives none. Solved in `quests.gd`.
- `_set` is a method of every Godot object: a function of that name in a script does not compile, and the headless tests then hang instead of failing.
- A new `class_name` is unknown to headless runs until `--import` has run once.
- The bot gets stuck on roots and between rocks and is then lifted a few metres (counted in its report). A person jumps or walks round.
- **Found by the whole-game bots and solved in the game:** loot of owls hung in the air; aiming slowed the recharge of the rifle to one charge in 15 s, so Selena could stand before the Leshy with nothing to shoot; the great circle of ring 4 had no marker; a beacon hid the letter beside it.
- **Found in the tests, not in the game:** the old saves are not in the packed game (`--saves=` now), the scene test did not light the beacons, the guest's bot could loop without end.
- `coop_test.sh bad` and `ring2` failed once each while a build ran on the same 8 cores; three repeats of both without the build passed, and so did both on the packed game. These tests run in real time and want a quiet computer.
- **The browser stands still at the first 3D picture** (75 s to two minutes on Intel UHD 620, Chrome, Direct3D; only once per browser), the same in 0.3. It is the compiling of shaders. A real cure would be fewer kinds of materials or a warm-up behind the title.

## 1.1
- `--difficulty=easy|normal|hard` was read with `int()` at first, so every test ran on easy. The numbers of the three levels are now checked one by one (`levels` in `tools/ring_test.sh`).
- ElevenLabs gave no word times for seven of eight English takes. They were transcribed on ElevenLabs (free of charge) and cut at the real pause nearest to each border. The transcription of the first take was off by up to half a second; its borders are the 14 longest pauses, compared with the text.
- `tools/promo/make.py` cuts the trailer from the old recordings: the times and captions of `VOICE` no longer fit the new ones. The published trailer is not touched.
- Nobody has listened to the new recordings.
- The co-op part `play` failed once on the packed 1.1 while five other tests ran: the bot of the host did not hit the hare within 30 s, and the rest followed from that. Nine later runs passed, three of them on a busy computer. The cause was not looked for further.

## 1.2
- The co-op test failed with a relative folder (`B=a`): the guest could not list his own files. The script makes the path a full one now. The game was not at fault.
- One run of `ring2 leo` failed at the beacons: the bot stood nearer to a letter than to the bowl. The bot now tries the other sides; the full run passed afterwards.
- `border` checks the ground, not the look: it does not see a place that is closed but ugly.
- Nobody has listened to the new voices, cries and steps.

## 1.3
- `tools/promo/make.py` still names the recording `intro_1`, which is gone. The published trailer is not touched.
- The telescope has been looked at on the PC and with the renderer of the browser, not on a real phone and not with a gamepad.

## 1.4
- Tripo gave the lynx the long tail of a leopard and the stag the colour of a traffic cone. Both are put right in `monsters_day.py`, the raw files are as they came.
- The balance of Tripo cannot be read through its tools, only on its site.
- One full run of `ring3 leo` failed at the third beacon (one wolf was left after 59 s, while three other tests ran beside it). Nine repeats on the new code and nine on 1.3 passed. The cause was not found.

## After 1.4
- The finger on the lists has been tested with simulated touches at the size of a phone, not on a real one.
- `ScrollContainer` takes the width of its bar from the style and ignores `custom_minimum_size`: the wide bar lay over the buttons at first.
