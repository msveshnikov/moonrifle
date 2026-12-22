"""Pictures of the levels for renders/previews/levels, from the screenshots of tools/level_check (system Python, Pillow).

    python blender/scripts/level_sheets.py <output folder of tools/level_check/run.sh>

<level>_<camera>_<preset>.jpg (Mobile), compare_<level>.jpg (concept art | Mobile | Compatibility),
presets.jpg, population_beasts.jpg (concept art, night, dawn), population_rooms.jpg, effects.jpg (one shots), light_sweep.jpg, outside_map.jpg and the map itself: assets/levels/outside_map.png.
"""
import glob
import json
import os
import shutil
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "renders", "previews", "levels")
src = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
SHOT = os.path.join(src, "shots", "%s_%s_%s_%s.png")


def grid(files, cols, w, h, out):
    im = Image.new("RGB", (cols * w, -(-len(files) // cols) * h))
    for i, f in enumerate(files):
        if f and os.path.exists(f):
            im.paste(Image.open(f).convert("RGB").resize((w, h), Image.LANCZOS), (i % cols * w, i // cols * h))
    im.save(os.path.join(OUT, out), quality=86)


for f in glob.glob(os.path.join(src, "shots", "mobile_*.png")):
    if any(k in f for k in ("_pop_", "_sweep_", "_burst_")):
        continue                                  # they go into the sheets below
    Image.open(f).convert("RGB").save(os.path.join(OUT, os.path.basename(f)[7:-4] + ".jpg"), quality=86)
rows = []
for id in ("hall", "bedroom", "forge", "greenhouse", "library", "outside"):
    d = json.load(open(os.path.join(ROOT, "assets", "levels", id + "_layout.json")))
    pics = []
    for c in d["cameras"]:
        if c["concept"]:
            art = os.path.join(ROOT, "concept", "locations", c["concept"] + ".png")
            pics += [art] + [SHOT % (r, id, c["name"], "night") for r in ("mobile", "compat")]
            if id != "outside":
                rows += [SHOT % ("mobile", id, c["name"], p) for p in ("night", "dark_room", "lit_room")]
    grid(pics, 3, 800, 450, "compare_%s.jpg" % id)
grid(rows, 3, 640, 360, "presets.jpg")
P = lambda level, cam, preset="night", r="mobile": SHOT % (r, level, "pop_" + cam, preset)
grid([os.path.join(ROOT, "concept", "locations", "forest_edge_night.png")] + [P("outside", k) for k in ("wolf", "bear", "fox", "boar", "hare", "squirrel", "hedgehog")]
     + [P("outside", k, "night", "compat") for k in ("wolf", "bear", "fox")] + [P("outside", k, "dawn") for k in ("wolf", "bear", "hare")], 3, 800, 450, "population_beasts.jpg")
grid([P("outside", "felix"), P("bedroom", "felix"), P("hall", "felix"), P("forge", "felix"), P("library", "felix"), P("greenhouse", "fountain", "lit_room"),
      P("forge", "cauldron"), P("forge", "anvil"), P("outside", "moat")], 3, 800, 450, "population_rooms.jpg")
S = lambda kind, n, r="mobile": os.path.join(src, "shots", "%s_%s_%d.png" % (r, kind, n))
if os.path.exists(S("burst", 0)):
    grid([S("burst", n) for n in range(7)] + [S("burst", n, "compat") for n in (0, 1)], 3, 800, 450, "effects.jpg")
if os.path.exists(S("sweep", 0)):
    grid([S("sweep", n) for n in range(6)], 3, 640, 360, "light_sweep.jpg")
m = os.path.join(src, "outside_map.png")
if os.path.exists(m):
    shutil.copy(m, os.path.join(ROOT, "assets", "levels", "outside_map.png"))
    Image.open(m).convert("RGB").save(os.path.join(OUT, "outside_map.jpg"), quality=86)
