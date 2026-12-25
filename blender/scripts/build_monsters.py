"""Beasts of the thicket, the swamp and the Heart, the bosses and the mother: raw Tripo GLBs -> assets/characters/<name>.gltf

blender -b --factory-startup -P blender/scripts/build_monsters.py -- [names]      default: all of them, ~1 min each

beasts -> creatures.json (stag lynx owl drowned toad crawler knight shade)
bosses -> bosses.json    (leshy mire shooter darkness), three phases each, see PHASES in monsters_bosses.py
mother -> mother.json
The steps they share are in lib_monster.py; the clips in monsters_human.py, monsters_beasts.py and monsters_bosses.py.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_monster as lm
import monsters_human as mh
import monsters_beasts as mb
import monsters_bosses as mo
import monsters_day as md

OUT = lm.OUT
BEASTS = ["stag", "lynx", "owl", "drowned", "toad", "crawler", "knight", "shade"]
DAY = ["stag_day", "lynx_day", "owl_day", "toad_day"]      # the living animals that take their places at sunrise
BOSSES = ["leshy", "mire", "shooter", "darkness"]
OLD = ["wolf", "fox", "bear", "hare", "squirrel", "hedgehog", "boar"]
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

for n in [a for a in ARGS if not a.startswith("--")] or BEASTS + DAY + BOSSES + ["mother"]:
    fn = next(getattr(m, n) for m in (mh, mb, mo, md) if hasattr(m, n))
    data = fn()
    if n in BEASTS + DAY:
        lm.store(os.path.join(OUT, "creatures.json"), n, data, OLD + BEASTS + DAY)
    elif n in BOSSES:
        lm.store(os.path.join(OUT, "bosses.json"), n, data, BOSSES)
    else:
        json.dump(data, open(os.path.join(OUT, n + ".json"), "w", encoding="utf8", newline="\n"), indent=1)
print("DONE monsters")
