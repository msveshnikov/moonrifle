# Task 5: The game in Godot 4.8 — Moonrifle, stage 1

## Mode: fully autonomous
(same rules as task1.md: no questions, decisions.md, issues.md, never stop early, report_task5.md, look at
screenshots). Godot: `%USERPROFILE%\OneDrive\Рабочий стол\Godot_v4.8-stable_win64.exe` (export templates 4.8 are
installed). Mobile renderer on desktop, Compatibility on web and Android.

## Global rule: MSAA off on Android only
`rendering/anti_aliasing/quality/msaa_3d.android=0` in project.godot, plus a runtime guard wherever code sets
`msaa_3d` (main viewport and every SubViewport):
`vp.msaa_3d = Viewport.MSAA_DISABLED if OS.get_name() == "Android" else Viewport.MSAA_2X`.

## Architecture (stage 2 co-op must not need a rewrite)
- `Game` autoload: state (inventory of trophies/essence/ammo, unlocked rooms, lit rooms, cleared rings, the death
  cache), tables from loot.json/creatures.json, save/load (user://save.json), settings, input map built in code.
- Hero = `hero.gd` (body, animation, verbs) driven by an input source (`hero_input_local.gd` for keyboard+mouse,
  gamepad, touch). No "the player" singleton: heroes are in a group, enemies pick the nearest hero, the camera
  follows "its" hero. A second hero (Leo, stage 2) will be another Hero with another input source / network peer.
- Each level is built at runtime from `assets/levels/<id>_layout.json` + `_population.json` (`world.gd`); doors load
  another level with a short fade; a loading screen on first load.

## Steps
1. Import Selena, Felix, the creatures, props, levels. Check scale, collisions, materials, lights.
2. **Hero**: third-person camera behind the back with collision; run, sprint, jump (+ jump_down/fall clips),
   animations blended by speed. **Aim**: hold RMB / LT / the on-screen aim button → camera moves over the right
   shoulder and closer, time slows (Engine.time_scale ≈ 0.35, hero and camera compensate), crosshair, aim pose.
   **Fire** (LMB / RT / fire button): hitscan ray from the camera through the crosshair to the muzzle, tracer and
   muzzle flash, recoil; a weak-spot hit kills in one shot, a body hit does little damage; every shot spends a
   charge. The rifle slowly recharges moon charges in moonlight (outdoors) up to a small cap; other types only by
   crafting. **Ammo switch** (Q / LB-RB / swipe on the ammo icon): moon, fire (burns, DOT), burst (area damage).
   **Shove** (F / B / button): short magic wave that knocks a close beast back, no kill, cooldown.
   **Health**: bites take a chunk, no one-shot deaths; slow regen out of combat.
   **Death**: death clip → fade → wake up in the bed (`MARK_respawn`), Felix beside it says «Опять?»; everything
   collected on this trip drops as a glowing cache where she died; walking there returns it.
3. **Aim assist**: light magnetism + slowdown toward weak spots on gamepad and touch; none with a mouse.
   **Gyro aim** on phones (Input.get_gyroscope) while aiming, with a settings toggle and sensitivity.
4. **Beast AI** per kind from creatures.json: wander, notice, flee (small ones), circle and lunge (wolf/fox), charge
   (boar), heavy swipes (bear); hurt and death clips; drop trophies; curse visual by ring and zone.
5. **Castle loop**: cauldron turns trophies into essence; anvil turns essence into charges (a short cast + joy
   animation and an effect); doors to the greenhouse and library cost essence/trophies to open; a new room starts
   dark — light its `INT_light_*` group to light it up (lit rooms show progress); the greenhouse unlocks fire and
   burst ammo stations; the library gives lore pages and a rune upgrade (e.g. +1 charge cap).
   Ring 1 counts as cleared after N beasts + the bear → dawn preset outside, beasts turn clean and peaceful.
6. **Felix**: waits at the gate and greets her on return with a short sarcastic line, sits by the bed after death,
   hints when the player is stuck (what to craft/open next), lore lines in the library. Lines as data (ru + en).
   Voice: short phrases, meows and purrs (ElevenLabs, voice design "lazy, husky, sarcastic"; sound effects by
   description) — generate a handful in the ElevenLabs connector, everything else is text.
7. **UI** (code, one UiKit, dark fantasy frames): title screen (concept castle_exterior_night as background),
   HUD (health, ammo type + charges, crosshair, trophy toast, interaction prompt), crafting panels at the
   stations, pause, settings (graphics quality, sensitivity, gyro, invert Y, language ru/en, volume), death fade.
8. **Controls on all three platforms**: keyboard+mouse; gamepad (TV: big UI scale option); touch (floating move
   stick, look drag, buttons aim/fire/jump/shove/interact/ammo, auto on phones, `--touch` to force).
9. **Sound and music**: Suno for menu/castle/forest/fight themes; effects (shots per ammo type, shove, bites,
   footsteps on stone/forest, cauldron, anvil, door, beast sounds). Free CC0 sounds allowed (CREDITS.md).
10. Save/load on every return to the castle and on quit.
11. `--autotest`: start → walk the hall → forge → outside → aim/fire/kill a beast with a weak-spot shot, shove,
    take damage, die, wake in bed, return to the cache, craft essence and charges, open and light the greenhouse,
    switch ammo, clear ring 1 → dawn, save/load, pause, settings, touch layout; screenshots to renders/game/ and
    autotest.log. `--tour` for screenshots.
12. Export Windows, Web, Android (README in pipeline 06), deploy to `maxims.top/moonrifle/`
    (`scp build/web/* build/android/Moonrifle.apk ubuntu@severance.lol:/var/www/maxims/moonrifle/`), open the live
    page and check. The user has approved it: create the public GitHub repo `msveshnikov/moonrifle` (`gh repo create moonrifle --public --source . --push`), push, and make a GitHub release v0.1 with the Windows exe and the APK (pipeline 06). Link the live page and releases/latest in README.

## Result
Playable builds, the Godot project, README.md (controls, rebuild order, deploy), report_task5.md.
