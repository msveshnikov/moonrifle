"""Contact sheet of the beasts, cursed and at dawn, under the concept art.
python blender/scripts/creatures_sheet.py FOLDER       FOLDER = output of tools/char_check/run.sh (Godot screenshots)
-> renders/previews/creatures_contact.jpg and the screenshots as JPG in renders/previews/godot/"""
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = sys.argv[1]
OUT = os.path.join(ROOT, "renders", "previews")
W = 1500
BEASTS = ["wolf", "fox", "bear", "hare", "squirrel", "hedgehog", "boar"]


def pic(path, w, crop=None):
    im = Image.open(path).convert("RGB")
    if crop:
        a, b, c, d = crop
        im = im.crop((int(a * im.width), int(b * im.height), int(c * im.width), int(d * im.height)))
    return im.resize((w, w * im.height // im.width), Image.LANCZOS)


def label(im, text):
    ImageDraw.Draw(im).text((8, 6), text, fill=(255, 235, 120))
    return im


for n in ("pack_night", "pack_dawn", "selena", "felix"):
    for r in ("mobile", "compat"):
        Image.open(os.path.join(SRC, "%s_%s.png" % (r, n))).convert("RGB").save(os.path.join(OUT, "godot", "%s_%s.jpg" % (r, n)), quality=88)
rows = [[label(pic(os.path.join(ROOT, "concept", "locations", "forest_edge_night.png"), W, (.48, .3, 1, .95)), "concept art")]]
crop = (.12, .16, 1, .86)
rows.append([label(pic(os.path.join(SRC, "mobile_pack_night.png"), W // 2, crop), "cursed, Mobile"), label(pic(os.path.join(SRC, "compat_pack_night.png"), W // 2, crop), "cursed, Compatibility")])
rows.append([label(pic(os.path.join(SRC, "mobile_pack_dawn.png"), W // 2, crop), "dawn, Mobile"), label(pic(os.path.join(SRC, "compat_pack_dawn.png"), W // 2, crop), "dawn, Compatibility")])
rows.append([label(pic(os.path.join(SRC, "mobile_weak_%s.png" % n), W // 7, (.3, .1, .7, .9)), "weak spot: " + n) for n in BEASTS])
S = Image.new("RGB", (W, sum(max(i.height for i in r) for r in rows)))
y = 0
for r in rows:
    x = 0
    for i in r:
        S.paste(i, (x, y))
        x += i.width
    y += max(i.height for i in r)
S.save(os.path.join(OUT, "creatures_contact.jpg"), quality=88)
