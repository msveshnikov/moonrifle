"""Icons of the things of rings 2 to 4. The teal essence and charge are recoloured from the painted violet ones, the trophies are drawn:
antler, feather, algae, chitin, stone dust. python tools/make_item_icons.py"""
import colorsys, math, random
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

UI = "assets/ui/icons/"
S, N = 6, 128


def recolour(src, dst, hue, only=None):
    a = np.asarray(Image.open(UI + src + ".png").convert("RGBA")).astype(float) / 255
    out = a.copy()
    for y in range(N):
        for x in range(N):
            h, s, v = colorsys.rgb_to_hsv(*a[y, x, :3])
            if .60 < h < .95 and s > .18:
                out[y, x, :3] = colorsys.hsv_to_rgb(hue, s * .92, min(1, v * 1.08))
    Image.fromarray((out * 255).astype("uint8")).save(UI + dst + ".png")


class Pic:
    def __init__(s):
        s.im = Image.new("RGBA", (N * S, N * S))

    def layer(s):
        return Image.new("RGBA", (N * S, N * S))

    def add(s, l):
        s.im = Image.alpha_composite(s.im, l)

    def limb(s, pts, r0, r1, dark, light, steps=60, noise=0.0, seed=1):
        """A shaded tube along a curve: rings of brightness from the dark edge to the light side."""
        rng = random.Random(seed)
        P = curve(pts, steps)
        for k in range(7):
            l = s.layer()
            d = ImageDraw.Draw(l)
            f = 1 - k / 7
            for i, (x, y) in enumerate(P):
                r = (r0 + (r1 - r0) * i / (len(P) - 1)) * f
                q = k / 6 + rng.uniform(-noise, noise)
                c = tuple(int(255 * max(0, min(1, a + (b - a) * q))) for a, b in zip(dark, light))
                o = (1 - f) * (r0 + (r1 - r0) * i / (len(P) - 1)) * .45
                d.ellipse([(x - o - r) * S, (y - o - r) * S, (x - o + r) * S, (y - o + r) * S], fill=c + (255,))
            s.add(l)

    def save(s, name, glow=None):
        im = s.im
        if glow:
            g = Image.new("RGBA", im.size, tuple(int(255 * c) for c in glow) + (0,))
            g.putalpha(im.getchannel("A").filter(ImageFilter.GaussianBlur(5 * S)).point(lambda v: int(v * .55)))
            im = Image.alpha_composite(g, im)
        im = im.resize((N, N), Image.LANCZOS)
        a = np.asarray(im).astype(float)
        n = np.random.default_rng(3).normal(1, .045, a.shape[:2])[..., None]
        a[..., :3] = np.clip(a[..., :3] * n, 0, 255)
        Image.fromarray(a.astype("uint8")).save(UI + name + ".png")


def curve(p, n):
    """Catmull-Rom through the points."""
    q = [p[0]] + list(p) + [p[-1]]
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = q[i:i + 4]
        for k in range(n // (len(p) - 1) + 1):
            t = k / (n // (len(p) - 1) + 1)
            out.append(tuple(.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ** 3) for j in (0, 1)))
    return out + [p[-1]]


def antler():
    p = Pic()
    D, L = (.20, .12, .07), (.86, .74, .56)
    for pts, a, b in (([(52, 84), (34, 74), (22, 58), (21, 48)], 6, 1.4), ([(62, 62), (50, 46), (46, 28), (50, 18)], 5.5, 1.3), ([(78, 46), (76, 30), (82, 14)], 5, 1.2)):
        p.limb(pts, a, b, D, L, 50, .05)
    p.limb([(38, 116), (46, 98), (56, 74), (72, 52), (94, 38), (112, 18)], 9.5, 1.6, D, L, 130, .05)
    p.limb([(33, 112), (45, 118)], 7, 7, (.16, .10, .06), (.60, .46, .32), 20, .12)
    p.save("antler")


def feather():
    p = Pic()
    shaft = curve([(26, 118), (44, 88), (66, 56), (100, 14)], 90)
    rng = random.Random(4)
    for side in (1, -1):
        l = p.layer()
        d = ImageDraw.Draw(l)
        for i in range(16, len(shaft) - 1):
            x, y = shaft[i]
            tx, ty = shaft[i + 1][0] - shaft[i - 1][0], shaft[i + 1][1] - shaft[i - 1][1]
            m = math.hypot(tx, ty); tx, ty = tx / m, ty / m
            u = (i - 16) / (len(shaft) - 17)
            w = 25 * math.sin(math.pi * min(1, .12 + u * .92)) ** .62 * (1 if side > 0 else .78)
            if rng.random() < .06:
                w *= .55
            for k in range(3):
                j = rng.uniform(-.6, .6)
                ex, ey = x + tx * (w * .55 + j) - ty * side * w, y + ty * (w * .55 + j) + tx * side * w
                band = .5 + .5 * math.sin(u * 24 + (.6 if side > 0 else 0))
                c = [a + (b - a) * band for a, b in zip((.24, .17, .20), (.78, .66, .55))]
                q = rng.uniform(.82, 1.12) * (1 if side > 0 else .78)
                d.line([(x * S, y * S), ((x + ex) / 2 * S + tx * 6, (y + ey) / 2 * S), (ex * S, ey * S)], fill=tuple(int(min(1, v * q) * 255) for v in c) + (255,), width=int(1.6 * S), joint="curve")
        p.add(l)
    p.limb([(20, 124), (44, 88), (66, 56), (99, 16)], 2.4, .7, (.35, .28, .22), (.96, .92, .84), 90)
    p.save("feather", (.42, .30, .75))


def algae():
    p = Pic()
    rng = random.Random(9)
    for i in range(19):
        x0 = 64 + rng.uniform(-15, 15)
        a = (i - 9) / 9 + rng.uniform(-.1, .1)
        h = rng.uniform(58, 98) * (1 - .25 * abs(a))
        pts = [(x0, 112), (x0 + a * 20 + rng.uniform(-6, 6), 112 - h * .4), (x0 + a * 36 + rng.uniform(-8, 8), 112 - h * .75), (x0 + a * 46 + rng.uniform(-10, 10), 112 - h)]
        q = rng.uniform(.7, 1.15)
        p.limb(pts, rng.uniform(3, 4.6), .9, (.02, .10 * q, .07), (.22 * q, .62 * q, .30 * q), 46, .06, i)
    l = p.layer()
    d = ImageDraw.Draw(l)
    for i in range(16):
        x, y, r = rng.uniform(26, 102), rng.uniform(34, 96), rng.uniform(1.6, 3.4)
        d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=(90, 210, 160, 235))
        d.ellipse([(x - r * .6) * S, (y - r * .7) * S, (x) * S, (y - r * .1) * S], fill=(230, 255, 240, 255))
    p.add(l)
    p.limb([(40, 106), (64, 111), (90, 105)], 5.5, 5, (.14, .09, .05), (.58, .44, .28), 40, .1)
    p.save("algae", (.15, .7, .45))


def chitin():
    p = Pic()
    for k in range(5):
        l = p.layer()
        d = ImageDraw.Draw(l)
        cx, cy, w, h = 36 + k * 14, 92 - k * 13, 34 - k * 3.4, 40 - k * 4.4
        a = math.radians(-42)
        for j in range(16):
            f = 1 - j / 16
            pts = []
            for i in range(40):
                t = math.pi * i / 39
                x, y = -w * f * math.cos(t), -h * f * math.sin(t) - (1 - f) * 7
                pts.append(((cx + x * math.cos(a) * .9 - y * math.sin(a) + 6) * S, (cy + x * math.sin(a) + y * math.cos(a)) * S))
            q = (j / 15) ** 1.4
            c = (.10 + .30 * q, .07 + .20 * q, .12 + .40 * q) if j > 1 else (.85, .25, .18)
            d.polygon(pts, fill=tuple(int(255 * v) for v in c) + (255,))
        p.add(l)
        l = p.layer()
        d = ImageDraw.Draw(l)
        d.ellipse([(cx + 14 - k) * S, (cy - 24 + k * 3) * S, (cx + 24 - k * 2) * S, (cy - 19 + k * 3) * S], fill=(225, 210, 255, 170))
        p.add(l.filter(ImageFilter.GaussianBlur(1.6 * S)))
    p.im = p.im.rotate(6, center=(64 * S, 64 * S), translate=(8 * S, 6 * S))
    p.save("chitin", (.55, .10, .12))


def dust():
    p = Pic()
    rng = random.Random(12)
    l = p.layer()
    d = ImageDraw.Draw(l)
    for i in range(5200):
        u = rng.gauss(0, .36)
        if abs(u) > 1:
            continue
        top = 108 - 50 * math.exp(-(u * 2.1) ** 2)
        y = top + (108 + 6 * math.cos(u * 2) - top) * rng.random() ** .8
        x = 64 + u * 54
        q = .34 + .5 * (1 - (y - top) / 52) * (1.15 - .5 * (u > .1)) + rng.uniform(-.1, .1)
        r = rng.uniform(.9, 1.9)
        d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=tuple(int(255 * max(0, min(1, q * k))) for k in (.86, .90, 1.0)) + (255,))
    p.add(l)
    for x, y, r, w in ((48, 88, 12, .4), (80, 80, 14, 1.9), (66, 100, 9, .9)):
        l = p.layer()
        d = ImageDraw.Draw(l)
        P = [(x + r * math.cos(w + i * 1.047) * (1.2 if i % 2 else .85), y + r * math.sin(w + i * 1.047) * .85) for i in range(6)]
        for i in range(6):
            q = .32 + .4 * max(0, -math.sin(w + (i + .5) * 1.047 + .5))
            d.polygon([(a * S, b * S) for a, b in (P[i], P[(i + 1) % 6], (x - 2, y - 3))], fill=tuple(int(255 * q * k) for k in (.85, .88, 1.0)) + (255,))
        p.add(l)
    l = p.layer()
    d = ImageDraw.Draw(l)
    for i in range(34):
        x, y, r = 64 + rng.gauss(0, 24), rng.uniform(14, 84), rng.uniform(.8, 2.0)
        d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=(170, 215, 255, 235))
    p.add(l)
    p.save("dust", (.40, .60, 1.0))


if __name__ == "__main__":
    recolour("essence_burst", "essence_pierce", .46)
    recolour("ammo_burst", "ammo_pierce", .46)
    for f in (antler, feather, algae, chitin, dust):
        f()
    names = "essence_pierce ammo_pierce antler feather algae chitin dust".split()
    sheet = Image.new("RGB", (130 * len(names), 180), (40, 40, 60))
    for i, k in enumerate(names):
        im = Image.open(UI + k + ".png")
        sheet.paste(im, (i * 130, 0), im)
        q = im.resize((40, 40), Image.LANCZOS)
        sheet.paste(q, (i * 130 + 40, 134), q)
    sheet.save("build/tmp/items.png")
