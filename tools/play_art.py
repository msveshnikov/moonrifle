#!/usr/bin/env python3
"""Everything of the Google Play edition that shows a picture of the brand: python tools/play_art.py
From build/iconwork/{rifle,moon}.png (tools/play_icon.py) to assets/ui/play (launcher, splash) and store/play (icon_512, feature graphics).
Google Play refused the castle icon and "Moonrifle: Dark Forest Witch" (Impersonation, 2026-12-30): no castle, no witch, no hat here."""
import os
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
W, UI, PLAY = (os.path.join(ROOT, *p) for p in (("build", "iconwork"), ("assets", "ui", "play"), ("store", "play")))
GOLD, TEXT = (240, 200, 122), (236, 230, 220)
RIFLE = Image.open(os.path.join(W, "rifle.png")).convert("RGBA")
RIFLE = RIFLE.crop(RIFLE.getbbox())
MOON = Image.open(os.path.join(W, "moon.png")).convert("RGBA")
MOON = MOON.crop(MOON.getbbox())


def night(size, at, r):
    """A violet night with a moon of radius r at `at`, stars and a halo"""
    w, h = size
    y, x = np.mgrid[0:h, 0:w].astype(float)
    t = (y / h)[..., None]
    c = np.array([14, 12, 44.0]) * (1 - t) + np.array([64, 26, 92.0]) * t
    d = np.hypot(x - at[0], y - at[1]) / r
    c += np.exp(-np.clip(d - 1, 0, None) * 1.9)[..., None] * np.array([92, 88, 170.0]) * 0.75
    im = Image.fromarray(np.clip(c, 0, 255).astype("uint8")).convert("RGBA")
    g = np.random.default_rng(5); k = max(w, h) / 512
    s = Image.new("RGBA", size, (0, 0, 0, 0)); dr = ImageDraw.Draw(s)
    for _ in range(int(45 * w / h)):
        px, py, q = g.uniform(0, w), g.uniform(0, h), g.uniform(0.5, 1.5) * k
        dr.ellipse((px - q, py - q, px + q, py + q), fill=(255, 250, 235, int(g.uniform(90, 230))))
    im.alpha_composite(s)
    m = MOON.resize((int(2 * r), int(2 * r)), Image.LANCZOS)
    warm = ImageChops.multiply(ImageEnhance.Brightness(m.convert("RGB")).enhance(1.14), Image.new("RGB", m.size, (255, 250, 234))); warm.putalpha(m.getchannel("A")); m = warm
    im.alpha_composite(m, (int(at[0] - r), int(at[1] - r))) if min(at[0] - r, at[1] - r) >= 0 else im.paste(m, (int(at[0] - r), int(at[1] - r)), m)
    return im


def rifle(im, at, length, angle):
    """The rifle, muzzle up and to the right, with a dark edge so that it reads on the bright moon"""
    k = length / RIFLE.width
    q = RIFLE.transpose(Image.FLIP_LEFT_RIGHT).resize((int(length), int(RIFLE.height * k)), Image.LANCZOS)
    rgb = ImageEnhance.Color(ImageEnhance.Brightness(q.convert("RGB")).enhance(1.12)).enhance(1.15); rgb.putalpha(q.getchannel("A"))
    q = rgb.rotate(angle, expand=True, resample=Image.BICUBIC)
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    layer.paste(q, (int(at[0] - q.width / 2), int(at[1] - q.height / 2)), q)
    a = layer.getchannel("A"); e = max(1.0, length * 0.006)
    edge = a.filter(ImageFilter.GaussianBlur(e)).point(lambda v: min(255, v * 4))
    soft = ImageChops.offset(a, int(e * 2), int(e * 4)).filter(ImageFilter.GaussianBlur(e * 4)).point(lambda v: int(v * 0.75))
    for mask in (soft, edge):
        s = Image.new("RGBA", im.size, (13, 9, 38, 255)); s.putalpha(mask); im.alpha_composite(s)
    im.alpha_composite(layer)
    return im


def feature(words):
    im = rifle(night((2048, 1000), (1480, 480), 400), (1430, 520), 1080, 35).resize((1024, 500), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    f = lambda n, s: ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", n), s)
    d.text((52, 128), "Moon Rifle", font=f("Forum-Regular.ttf", 96), fill=GOLD, stroke_width=2, stroke_fill=(13, 9, 38))
    for i, s in enumerate(words):
        d.text((56, 262 + i * 44), s, font=f("Philosopher-Bold.ttf", 31), fill=TEXT, stroke_width=2, stroke_fill=(13, 9, 38))
    return im.convert("RGB")


def main():
    os.makedirs(UI, exist_ok=True)
    big = rifle(night((1024, 1024), (512, 500), 395), (512, 512), 1050, 45).convert("RGB")
    big.resize((512, 512), Image.LANCZOS).save(os.path.join(PLAY, "icon_512.png"))
    big.resize((192, 192), Image.LANCZOS).save(os.path.join(UI, "icon_192.png"))
    # adaptive: a launcher shows the middle 72 of 108 and cuts it to its own shape
    night((864, 864), (432, 432), 235).convert("RGB").resize((432, 432), Image.LANCZOS).save(os.path.join(UI, "adaptive_bg_432.png"))
    rifle(Image.new("RGBA", (864, 864), (0, 0, 0, 0)), (432, 436), 545, 45).resize((432, 432), Image.LANCZOS).save(os.path.join(UI, "adaptive_fg_432.png"))
    for lang, words in {"en": ["One precise shot.", "A cursed forest.", "A sarcastic cat."], "ru": ["Один точный выстрел.", "Проклятый лес.", "Язвительный кот."]}.items():
        feature(words).save(os.path.join(PLAY, "feature_%s.png" % lang))


main()
