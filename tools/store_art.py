#!/usr/bin/env python3
"""Pictures for the stores: python tools/store_art.py
From build/shots/<en|ru|tour>/*.png (see README, Stores) and the title art to store/play (Google Play) and store/itch (itch.io)."""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SHOTS, PLAY, ITCH = (os.path.join(ROOT, *p) for p in (("build", "shots"), ("store", "play"), ("store", "itch")))
GOLD, TEXT = (240, 200, 122), (236, 230, 220)
# name, or folder/name for a picture without words that both languages share
ORDER = ["tour/hall", "29_burst", "tour/ring3", "tour/greenhouse", "tour/ring4", "40_touch_aim", "tour/library", "31_dawn"]


def font(name, size):
    return ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", name), size)


def find(lang, name):
    if name.startswith("tour/"):
        d = os.path.join(SHOTS, "tour")
        return os.path.join(d, [f for f in sorted(os.listdir(d)) if f.endswith("_%s.png" % name[5:])][-1])
    return os.path.join(SHOTS, lang, name + ".png")


def full(im):
    """A window may be a little lower than the screen: cut to 16:9, 1920x1080."""
    im = im.convert("RGB")
    w, h = im.size
    nw, nh = min(w, round(h * 16 / 9)), min(h, round(w * 9 / 16))
    x, y = (w - nw) // 2, (h - nh) // 2
    return im.crop((x, y, x + nw, y + nh)).resize((1920, 1080), Image.LANCZOS)


def lettered(size, box, lines, x, centre=False):
    """The title art cut to `box`, darkened behind the words. lines: text, font, size, y, colour"""
    im = Image.open(os.path.join(ROOT, "assets", "ui", "title.jpg")).convert("RGB").crop(box).resize(size, Image.LANCZOS)
    w, h = size
    dark = Image.new("L", size, 0)
    d = ImageDraw.Draw(dark)
    if centre:
        for y in range(h):
            d.line([(0, y), (w, y)], fill=int(235 * max(0.0, (y / h - 0.45) / 0.55) ** 0.7))
    else:
        for i in range(w):
            d.line([(i, 0), (i, h)], fill=int(225 * max(0.0, 1 - i / (w * 0.72)) ** 0.8))
    im = Image.composite(Image.new("RGB", size, (6, 7, 19)), im, dark)
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    places = []
    for text, f, s, y, col in lines:
        ft = font(f, s)
        px = (w - g.textlength(text, font=ft)) / 2 if centre else x
        places.append((px, y, text, ft, col))
        g.text((px, y), text, font=ft, fill=(0, 0, 0, 255), stroke_width=4, stroke_fill=(0, 0, 0, 255))
    im.paste(glow.filter(ImageFilter.GaussianBlur(7)), (0, 0), glow.filter(ImageFilter.GaussianBlur(7)))
    d = ImageDraw.Draw(im)
    for px, y, text, ft, col in places:
        d.text((px, y), text, font=ft, fill=col)
    return im


def main():
    os.makedirs(PLAY, exist_ok=True)
    os.makedirs(os.path.join(ITCH, "shots"), exist_ok=True)
    Image.open(os.path.join(ROOT, "assets", "ui", "icon.png")).convert("RGB").resize((512, 512), Image.LANCZOS).save(os.path.join(PLAY, "icon_512.png"))
    words = {"en": ["One precise shot.", "A cursed forest. A sarcastic cat."], "ru": ["Один точный выстрел.", "Проклятый лес. Язвительный кот."]}
    for lang, sub in words.items():
        lettered((1024, 500), (0, 100, 1920, 1037), [("Moonrifle", "Forum-Regular.ttf", 122, 120, GOLD)] +
                 [(s, "Philosopher-Bold.ttf", 34, 276 + i * 46, TEXT) for i, s in enumerate(sub)], 56).save(os.path.join(PLAY, "feature_%s.png" % lang))
        for i, name in enumerate(ORDER, 1):
            full(Image.open(find(lang, name))).save(os.path.join(PLAY, "%s_%d.jpg" % (lang, i)), quality=93)
            if lang == "en":
                full(Image.open(find(lang, name))).save(os.path.join(ITCH, "shots", "%d_%s.jpg" % (i, name.split("/")[-1])), quality=92)
    lettered((630, 500), (640, 0, 1920, 1016), [("Moonrifle", "Forum-Regular.ttf", 112, 318, GOLD), ("A witch. A rifle. A sarcastic cat.", "Philosopher-Bold.ttf", 28, 438, TEXT)],
             0, True).save(os.path.join(ITCH, "cover_630x500.png"))


main()
