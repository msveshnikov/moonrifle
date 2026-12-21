"""renders/previews/locations/<location>.jpg: concept art next to the Godot check, then every asset of the location.

python blender/scripts/location_sheets.py      (system Python + Pillow; run after the builds and tools/kit_check/run.sh)
"""
import json
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
P = os.path.join(ROOT, "renders", "previews")
LOC = {
    "hall": ("great_hall_night", ["godot/mobile_hall.jpg", "godot/mobile_hall2.jpg"]),
    "bedroom": ("bedroom", ["godot/mobile_bedroom.jpg"]),
    "forge": ("forge_basement", ["godot/mobile_forge.jpg"]),
    "greenhouse": ("greenhouse", ["godot/mobile_greenhouse.jpg"]),
    "library": ("library", ["godot/mobile_library.jpg"]),
    "exterior": ("castle_exterior_night", ["godot/mobile_out1.jpg", "godot/mobile_out2.jpg", "exterior/outside_exterior_night.png", "exterior/outside_gate.png"]),
    "forest": ("forest_edge_night", ["godot/mobile_out3.jpg", "godot/mobile_out4.jpg", "exterior/outside_forest_edge.png", "exterior/outside_plan.png"]),
}
items = []
for kind, f in (("props", "props_stats.json"), ("kit", "kit_stats.json"), ("exterior", "exterior_stats.json")):
    for n, s in json.load(open(os.path.join(ROOT, "blender", f))).items():
        items.append((kind, n, s["tris"], s.get("group", "exterior").split(",")))
font = ImageFont.truetype("segoeui.ttf", 15)
W, C, CH = 1800, 200, 200
os.makedirs(os.path.join(P, "locations"), exist_ok=True)
for loc, (art, shots) in LOC.items():
    big = [os.path.join(ROOT, "concept", "locations", art + ".png")] + [os.path.join(P, s) for s in shots]
    cells = [(os.path.join(P, k, n + ".png"), "%s  %d" % (n, t)) for k, n, t, g in items if loc in g]
    miss = [f for f in big + [c[0] for c in cells] if not os.path.exists(f)]
    if miss:
        print("missing", loc, miss)
    bw, bh, n = W // 2, 506, W // C
    br = (len(big) + 1) // 2
    rows = (len(cells) + n - 1) // n
    S = Image.new("RGB", (W, br * bh + rows * (CH + 22)), (14, 14, 20))
    d = ImageDraw.Draw(S)
    for i, f in enumerate(big):
        if os.path.exists(f):
            im = Image.open(f).convert("RGB")
            im.thumbnail((bw - 4, bh - 4), Image.LANCZOS)
            x, y = i % 2 * bw, i // 2 * bh
            S.paste(im, (x + (bw - im.width) // 2, y))
            d.text((x + 8, y + 6), ("concept: " if i == 0 else "") + os.path.splitext(os.path.basename(f))[0], fill=(255, 235, 190), font=font, stroke_width=2, stroke_fill=(0, 0, 0))
    for i, (f, t) in enumerate(cells):
        x, y = i % n * C, br * bh + i // n * (CH + 22)
        if os.path.exists(f):
            im = Image.open(f).convert("RGB")
            im.thumbnail((C - 4, CH), Image.LANCZOS)
            S.paste(im, (x + (C - im.width) // 2, y))
        d.text((x + 4, y + CH), t, fill=(230, 215, 180), font=font)
    S.save(os.path.join(P, "locations", loc + ".jpg"), quality=86)
    print("sheet", loc, len(cells), S.size)
