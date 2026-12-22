# Sound credits

| Files | Source | Licence |
|---|---|---|
| `sfx/{click,hover,back,toggle,error}.ogg` | Kenney, UI and interface sounds (kenney.nl) | CC0 |
| `sfx/{amb_forest,amb_dawn,shot_moon,shot_fire,bear_roar,bear_growl,wolf_growl,wolf_howl,wolf_yelp,fox,boar,meow_*,purr,bite,hurt,door}.ogg` | generated with ElevenLabs (elevenlabs.io), text to sound v3 | made on the **free plan**: non-commercial use, credit elevenlabs.io |
| `sfx/{squeak,gate,hero_death}.ogg` | made from the ElevenLabs sounds above by `tools/make_sfx.py` | as above |
| `voice/<ru\|en>/*.mp3`, Felix | ElevenLabs v4 with a voice designed for the game | as above |
| all other files in `sfx/` | synthesized by `tools/make_sfx.py` | part of the project |
| `music/<theme>_0.ogg` | synthesized by `tools/make_music.py`, stand-in | part of the project |

Recorded music goes to `music/<theme>_1.mp3`, `<theme>_2.mp3` (themes `menu`, `castle`, `forest`, `fight`, `dawn`). The game finds the files by
itself and then ignores the `_0` stand-in of that theme. The tracks prepared on Suno were also made on a free plan: non-commercial use only.

Before the game is ever sold, the ElevenLabs and Suno files must be made again on a paid plan.
