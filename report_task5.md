# Report: task 5, the game

Moonrifle 0.1 is playable from the first awakening to the first dawn: https://maxims.top/moonrifle/ and
[releases/latest](https://github.com/msveshnikov/moonrifle/releases/latest) (Windows, Android).

## What was built
- **Selena:** third-person camera with collision, run, jump, aiming with slow time, three kinds of charges, magic shove, health, death and waking up beside Felix.
- **Beasts:** sight and hearing, attacks, retreat, packs, the leash and respawn of their zone; weak spots, burning, the bear with his roar. At dawn they walk peacefully.
- **Castle loop:** doors and seals with a price, cauldron, anvil, light groups, greenhouse harvest, library pages, rune bench, the lost trophies in the forest, dawn over ring 1.
- **Felix:** ten posts, following in the hall, remarks, hints for the next step and stories, in Russian and English; 19 lines per language are spoken.
- **Interface:** title, settings, pause, crafting panels, item icons, large TV mode. Mouse and keyboard, gamepad, touch with a floating stick and gyroscope aiming.
- **Sound:** 58 sound files, voice, ambience of three places, five themes with a change to the fight theme.
- **Tools:** `tools/autotest.sh`, `--tour`, `tools/build.sh`, `tools/textures.py`, `tools/make_sfx.py`.

## Checked
- **A bot plays the whole game** (85 checks) in three ways, all passed: headless, with the Mobile renderer and pictures, and from the packed web and Windows files.
- **By eye:** all 35 pictures of that run, [on one sheet](renders/previews/game/autotest.jpg), plus a tour of every level in the Compatibility renderer with touch controls.
- **On the site:** all files answer over https with the right type, the .pck is identical to the build. The APK signature is valid.
- Found and fixed on the way: the phone stick did not work at all, textures had no mipmaps and no compression, the wake-up camera stood inside the bed, beasts were invisible from afar.

## Not checked
- **No real GPU, phone, gamepad or browser was available**, so the frame rate, the touch feel and the gyroscope are untested, and the web page was never opened in a browser.
- **Nobody has listened to the sounds, the voice or the music.**
- Difficulty: the bot aims perfectly, a person does not.

## Different from the plan
- The free plans of ElevenLabs and Suno allow non-commercial use only (`assets/audio/CREDITS.md`).

## For the next tasks
- Play it on a PC and a phone first and tune `assets/data/behaviours.json` and `loot.json`.
- **Stage 2, network play:** Selena takes everything from a `HeroInput` object, so a remote player is one more input source.

## Version 0.2 (22 December 2026)
- **Tasks:** a chain of 13 with an explanation, a marker and a list (`J`, `Tab` or a tap); Felix explains the current one.
- **Music:** ten Suno tracks, two per theme, instead of the synthesized ones.
- After the dawn the beasts leave trophies, so nothing stays unfinished.
