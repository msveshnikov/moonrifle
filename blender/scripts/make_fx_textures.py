"""Particle textures -> assets/textures/fx_*.png (system Python: numpy + opencv).

python blender/scripts/make_fx_textures.py

All are white with the shape in alpha; assets/data/effects.json gives the colour. fx_smoke and fx_rune are atlases, one frame per particle.
"""
import os

import cv2
import numpy as np

import lib_tex as T

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures")


def grid(n):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    return (x + .5) / n * 2 - 1, (y + .5) / n * 2 - 1


def save(name, a, c=None):
    a = np.clip(a, 0, 1)
    c = np.ones(a.shape + (3,), np.float32) if c is None else c
    T.save_rgba(os.path.join(OUT, name + ".png"), c, a)


def puff(n, seed, wide=1.0):
    """One painted cloud: a soft disc eaten by noise, with a lighter top for the brushed look."""
    x, y = grid(n)
    nz = T.noise(n, 2.6, seed, 1) * .6 + T.noise(n, 2.2, seed + 50, 3) * .4
    r = np.hypot(x, y * wide)
    a = T.smooth(1.0, .0, r + (nz - .5) * .75) * T.smooth(1.0, .55, np.maximum(abs(x), abs(y)))
    shade = np.clip(.74 + .30 * (nz - .5) * 2 - .20 * y, 0, 1)
    return a * (.5 + .5 * nz), np.repeat(shade[..., None], 3, 2)


def atlas(name, cells, cols):
    rows = [np.concatenate([np.dstack([c, a]) for a, c in cells[i:i + cols]], 1) for i in range(0, len(cells), cols)]
    m = np.concatenate(rows, 0)
    save(name, m[..., 3], m[..., :3])


def rune(n, k):
    """Glyphs made of strokes: a stem, branches, a dot."""
    r = np.random.default_rng(40 + k)
    im = np.zeros((n, n), np.uint8)
    p = lambda x, y: (int(n * x), int(n * y))
    w = max(3, n // 16)
    cv2.line(im, p(.5, .16), p(.5, .84), 255, w, cv2.LINE_AA)
    for _ in range(2 + k % 2):
        y, s = r.uniform(.25, .7), r.choice([-1, 1])
        cv2.line(im, p(.5, y), p(.5 + s * r.uniform(.16, .26), y + r.uniform(-.18, .18)), 255, w, cv2.LINE_AA)
    if k % 3 == 0:
        cv2.circle(im, p(.72, .26), w, 255, -1, cv2.LINE_AA)
    if k % 3 == 1:
        cv2.ellipse(im, p(.5, .42), (n // 5, n // 6), 0, 0, 300, 255, w, cv2.LINE_AA)
    a = im.astype(np.float32) / 255
    return np.clip(a + cv2.GaussianBlur(a, (0, 0), n / 18) * .8, 0, 1), np.ones((n, n, 3), np.float32)


if __name__ == "__main__":
    x, y = grid(128)
    r = np.hypot(x, y)
    save("fx_glow", np.exp(-r * r * 26) + .42 * np.exp(-r * r * 6) * T.smooth(1, .5, r))          # hot point in a soft glow
    save("fx_halo", (np.clip(1 - r, 0, 1) ** 2.2))                                                 # only the soft glow
    save("fx_streak", np.exp(-(x * 7) ** 2) * T.smooth(1.0, .2, abs(y)) * T.smooth(1.0, -.6, y))   # spark or drop, head at the top
    ring = np.exp(-((r - .74) / .07) ** 2) + .16 * T.smooth(.8, .1, r) + np.exp(-(((x + .3) ** 2 + (y + .34) ** 2) / .018))
    save("fx_bubble", ring * T.smooth(1.0, .9, r))
    save("fx_ring", np.exp(-((r - .82) / .05) ** 2) + .35 * T.smooth(.3, .84, r) * T.smooth(.9, .82, r))   # shock ring on the floor
    atlas("fx_smoke", [puff(128, 7 + 3 * k) for k in range(4)], 2)
    atlas("fx_mist", [puff(256, 71 + 5 * k, 1.75) for k in range(4)], 2)                            # wide and low
    atlas("fx_rune", [rune(64, k) for k in range(8)], 4)
    print("fx textures:", sorted(f for f in os.listdir(OUT) if f.startswith("fx_")))
