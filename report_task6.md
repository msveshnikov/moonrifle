# Report: task 6, Leo and sword fighting

Leo can be played alone in the existing world: `godot --path . -- --hero=leo`. He has a save of his own, Selena's game is unchanged.

![Selena and Leo in the game](renders/previews/char_leo_selena.jpg)

## What was built
- **Body:** variant A from Tripo, 35 000 triangles, 1.80 m, sword of 4 200. 32 clips ([all of them](renders/previews/char_leo.png), table in `characters_list.md`).
  The long coat has 30 bones with a cloth simulation baked into every clip.
- **Fight:** a combo of three, a heavy blow that breaks shells and knocks down, a lunge out of the run, a rune shield, a parry that opens the weak spot, a roll, stamina.
  Trail, sparks, local hit stop, camera shake with a switch in the settings, 14 new sounds.
- **Beasts** stagger, fall, reel after a parry and lose their shell. The sword numbers are in `loot.json`.
- **Controls** for mouse and keyboard, gamepad and touch; buttons, tasks and hints speak of the sword when Leo is played, in Russian and English.
- **Code:** `hero.gd` (common), `hero_selena.gd`, `hero_leo.gd`. Actions travel as events, so task 7 can drive either hero from the network.
- **Tools:** `tools/autotest.sh leo`, `tools/duel.sh` (one move frame by frame), `--duel=<beast>:stats` (how often the blade meets its goal).
  `tools/build.sh` and `tools/autotest.sh` work in Git Bash on Windows now.

## Checked
- **Both autotests pass**, from the source and from the packed Windows build. Leo's plays every verb, kills all seven kinds of ring 1, dies, wakes up, fetches his trophies, presses
  the touch buttons and drives a puppet of each hero. It passed at 144, 60, 30 and 20 frames a second (one run of nine at 20 gave no result, see `issues.md`), and with pictures in Compatibility at 15.
- **By eye, frame by frame:** combo, heavy blow, lunge, parry, broken guard, roll, walk, run and death, at night and at dawn. Face and hair next to the raw Tripo model: the same.
- **Hits:** 240 random cuts per kind on standing beasts. No miss on wolf, fox, boar, hare and bear, 2 on the hedgehog, 30 on the squirrel.
- Found and fixed on the way: every lunge and half of the slashes missed low beasts; the coat shone like vinyl; Leo's back hid the beast; the camera lost him when he fell; a press at the
  start of a slash was lost.
- `build_leo.py` was run again from the start: the same model, byte for byte.

## Not checked
- **No human has played him.** The feel, the difficulty and all sounds need a person.
- **The gamepad was not tried, nor a phone or a browser.** Android and web builds were not made.
- No real 0.2 save file was loaded: format, version and path are unchanged in the code.

## Different from the plan
- Slashes, heavy blow and block are own key poses; the captured ones from Tripo were weaker.
- Felix still speaks to Selena when Leo is played (voiced lines, see `issues.md`).
