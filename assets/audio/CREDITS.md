# Sound credits

| Files | Source | Licence |
|---|---|---|
| `sfx/{click,hover,back,toggle,error}.ogg` | Kenney, UI and interface sounds (kenney.nl) | CC0 |
| `sfx/{amb_forest,amb_dawn,shot_moon,shot_fire,bear_roar,bear_growl,wolf_growl,wolf_howl,wolf_yelp,meow_*,purr,bite,hurt,door}.ogg` | generated with ElevenLabs (elevenlabs.io), text to sound v3 | made on the **free plan**: non-commercial use, credit elevenlabs.io |
| `sfx/{gate,hero_death,hurt_leo,hero_death_leo}.ogg` | made from the ElevenLabs sounds above by `tools/make_sfx.py` | as above |
| `voice/<ru\|en>/*.mp3`, Felix | ElevenLabs v4 with a voice designed for the game | as above |
| all other files in `sfx/` | synthesized by `tools/make_sfx.py` | part of the project |
| `music/<theme>_<n>.ogg`, twelve tracks | Suno, levelled to about -17 LUFS | made on the **free plan**: non-commercial use |

Themes: `menu`, `castle`, `forest`, `fight`, `boss`, `dawn`. The game finds the files by itself; more takes of a theme are simply added to the random choice.

Before the game is ever sold, the ElevenLabs and Suno files must be made again on a paid plan.

## Added for 1.0

- `voice/<lang>/s_*.mp3` (lines of the short scenes) and 26 more lines of Felix per language: ElevenLabs, model eleven_v4, **free plan: non-commercial use**.
  Felix: the designed voice of task 5. Mother: stock voice "Lily". The First Shooter: library voice "Maxim - Premium Baritone". The Darkness: Mother's voice, lowered and doubled with ffmpeg.
- `music/boss_1.ogg`, `music/boss_2.ogg`: Suno, "Moonrifle - Boss", **free plan: non-commercial use**. All four bosses play them as recorded.
- The places `thicket`, `swamp`, `heart`, `mother` and `credits` have no recordings of their own: the game plays ten of the Suno tracks above slower, muffled and in a larger room (`MOODS` in `scripts/sfx.gd`).

## Added for 1.1

- The new lines of `voice/ru` (109, among them `s_in_1`, `s_m_3`, `s_fin_7_pair` of Felix and `s_r4_2`, `s_r4_2_pair` of the First Shooter) and of `voice/en` (93): ElevenLabs, model eleven_v4, the same voices, made on the paid **Starter plan**. The other voice files and the sounds are still those of the free plan.

## Added for 1.2

- `voice/<lang>/s_*.mp3` of Selena and Leo: ElevenLabs, model eleven_v4, library voices, made on the **Starter plan**. Selena: "Ekaterina - Soft, Silky and Tender" (Russian), "Emily E. - RPG's Games" (English). Leo: "Vasiliy - Calm, Engaging and Warm" (Russian), "Cassian - British Noble" (English).
- `sfx/{wolf,boar,stag,lynx,fox,owl}_{attack,hurt,die}_*.ogg`, `sfx/bear_{hurt,die}_*.ogg`, `sfx/{toad,crawler,drowned,shade,knight,squeak}_*.ogg`, `sfx/step_{forest,stone}_*.ogg`: ElevenLabs, text to sound v3, made on the **Starter plan**, cut by `tools/make_cries.py`. They replace the older cries and steps.
