"""Pictures of the levels for renders/previews/levels, from the screenshots of tools/level_check (system Python, Pillow).

    python blender/scripts/level_sheets.py <output folder of tools/level_check/run.sh>

<level>_<camera>_<preset>.jpg (Mobile), compare_<level>.jpg (concept art | Mobile | Compatibility),
presets.jpg, outside_map.jpg and the map itself: assets/levels/outside_map.png.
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
m = os.path.join(src, "outside_map.png")
if os.path.exists(m):
    shutil.copy(m, os.path.join(ROOT, "assets", "levels", "outside_map.png"))
    Image.open(m).convert("RGB").save(os.path.join(OUT, "outside_map.jpg"), quality=86)
