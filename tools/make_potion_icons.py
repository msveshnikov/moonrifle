"""Icons of the potions, made out of the painted essence flask: another colour, a slimmer bottle, a tag on the neck and a sign inside.
python tools/make_potion_icons.py"""
import colorsys, json, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

UI = "assets/ui/icons/"
S = 4
base = Image.open(UI + "essence_burst.png").convert("RGBA")
potions = json.load(open("assets/data/loot.json", encoding="utf8"))["potions"]


def sign(k):
    m = Image.new("L", (128 * S, 128 * S))
    d = ImageDraw.Draw(m)
    P = lambda pts: [((64 + x) * S, (78 + y) * S) for x, y in pts]
    if k == "potion_heal":
        pts = []
        for i in range(60):
            t = i / 60 * math.tau
            pts.append((16 * math.sin(t) ** 3 * 1.15, -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * 1.15))
        d.polygon(P(pts), 255)
    elif k == "potion_moon":
        d.ellipse(P([(-19, -19), (19, 19)])[0] + P([(-19, -19), (19, 19)])[1], fill=255)
        d.ellipse(P([(-8, -24), (28, 12)])[0] + P([(-8, -24), (28, 12)])[1], fill=0)
        for x, y, r in [(9, -6, 7)]:
            d.polygon(P([(x + (r if i % 2 == 0 else r * .35) * math.cos(i * math.pi / 4), y + (r if i % 2 == 0 else r * .35) * math.sin(i * math.pi / 4)) for i in range(8)]), 255)
    elif k == "potion_stone":
        d.polygon(P([(0, -19), (16, -13), (15, 4), (0, 19), (-15, 4), (-16, -13)]), 255)
        d.polygon(P([(0, -13), (11, -9), (10, 2), (0, 12)]), 60)
    elif k == "potion_speed":
        for x in (-13, 0, 13):
            d.line(P([(x - 6, -14), (x + 6, 0), (x - 6, 14)]), 255, 6 * S, "curve")
    else:
        pts = [(0, -22), (7, -10), (14, -2), (13, 10), (6, 18), (-6, 18), (-13, 10), (-13, 0), (-7, -4), (-5, -12)]
        d.polygon(P(pts), 255)
        d.polygon(P([(1, -2), (6, 7), (3, 14), (-4, 14), (-6, 7)]), 70)
    return m.resize((128, 128), Image.LANCZOS)


for k, p in potions.items():
    a = np.asarray(base).astype(float) / 255
    h, s, _ = colorsys.rgb_to_hsv(*p["color"])
    rgb = a[..., :3]
    v = rgb.max(-1)
    sat = np.where(v > 0, (v - rgb.min(-1)) / np.maximum(v, 1e-4), 0)
    yy, xx = np.mgrid[0:128, 0:128]
    cork = yy < 18
    hue = np.array(colorsys.hsv_to_rgb(h, 1, 1))
    sat2 = np.clip(sat * (s * 1.25), 0, 1)[..., None]
    new = v[..., None] * (1 - sat2 + sat2 * hue) * 1.12
    out = np.where(cork[..., None], rgb, new)
    im = Image.fromarray((np.clip(np.dstack([out, a[..., 3]]), 0, 1) * 255).astype("uint8"))
    m = sign(k)
    light = Image.new("RGBA", (128, 128), tuple(int(255 * (.35 + .65 * c)) for c in p["color"]) + (0,))
    light.putalpha(m.filter(ImageFilter.GaussianBlur(5)).point(lambda x: int(x * .8)))
    im = Image.alpha_composite(im, light)
    white = Image.new("RGBA", (128, 128), (255, 250, 238, 0))
    white.putalpha(m.point(lambda x: int(x * .93)))
    im = Image.alpha_composite(im, white)
    w = im.crop((8, 0, 120, 122)).resize((96, 128), Image.LANCZOS)      # slimmer than an essence
    im = Image.new("RGBA", (128, 128))
    im.paste(w, (16, 0))
    d = ImageDraw.Draw(im)
    c = tuple(int(255 * x) for x in p["color"])
    d.rounded_rectangle((50, 32, 78, 38), 2, fill=tuple(int(x * .75) for x in c) + (255,), outline=(40, 26, 14, 255))
    d.polygon([(74, 36), (90, 44), (86, 54), (70, 42)], fill=c + (255,), outline=(40, 26, 14, 255))
    im.save(UI + k + ".png")
sheet = Image.new("RGB", (660, 190), (40, 40, 60))
for i, k in enumerate(potions):
    im = Image.open(UI + k + ".png")
    sheet.paste(im, (i * 130, 0), im)
    q = im.resize((40, 40), Image.LANCZOS)
    sheet.paste(q, (i * 130 + 40, 140), q)
sheet.save("build/tmp/potions.png")
