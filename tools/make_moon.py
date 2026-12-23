"""Paints the face of the moon -> assets/textures/moon.png (512 px; RGB = colour, A = the part that is still there).
The First Shooter hit it: a piece at the upper right has broken out, cracks run from the wound. Used by night_sky.gdshader."""
import numpy as np
from PIL import Image, ImageFilter
N, K = 512, 2
M = N * K
rng = np.random.default_rng(5)


def noise(cells, seed):
    r = np.random.default_rng(seed)
    g = r.random((cells + 3, cells + 3))
    t = np.linspace(0, cells, M, endpoint=False)
    i = t.astype(int); f = t - i; u = f * f * (3 - 2 * f)
    a = g[np.ix_(i, i)] * (1 - u)[None] + g[np.ix_(i, i + 1)] * u[None]
    b = g[np.ix_(i + 1, i)] * (1 - u)[None] + g[np.ix_(i + 1, i + 1)] * u[None]
    return a * (1 - u)[:, None] + b * u[:, None]


def fbm(c, seed, o=5):
    return sum(noise(c * 2 ** k, seed + k) * .5 ** (k + 1) for k in range(o))


S = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
y, x = np.mgrid[0:M, 0:M] / (M / 2) - 1
y = -y
r = np.hypot(x, y)
h = np.sqrt(np.clip(1 - r * r, 0, 1))                      # a ball: craters near the rim are narrow
v = .84 + .30 * (fbm(5, 3) - .5) + .34 * (fbm(24, 9, 4) - .5) + .16 * (fbm(90, 19, 2) - .4)
sea = np.zeros_like(v)                                     # the seas, laid out by hand
for cx, cy, a, b, k in ((-.36, .34, .34, .27, 1), (-.02, .42, .22, .17, .8), (-.52, -.06, .30, .34, .95), (-.20, -.22, .22, .16, .8), (.30, .10, .20, .24, .9), (.44, -.18, .15, .20, .75), (.12, .16, .16, .10, .6)):
    d = np.hypot((x - cx) / a, (y - cy) / b) + (fbm(6, int(100 + cx * 50), 6) - .5) * 2.3
    sea = np.maximum(sea, k * (1 - S(.45, 1.15, d)))
v = v * (1 - .44 * sea) + .05 * sea * (fbm(18, 71, 3) - .5)


def crater(cx, cy, s, deep=.30, rays=0):
    global v
    z = np.sqrt(max(.05, 1 - cx * cx - cy * cy))
    a = np.arctan2(cy, cx)
    u, w = (x - cx) * np.cos(a) + (y - cy) * np.sin(a), -(x - cx) * np.sin(a) + (y - cy) * np.cos(a)
    d = np.hypot(u / z, w) / s
    lit = ((x - cx) * -.6 + (y - cy) * .8) / s              # light from the upper left
    v = v - deep * (1 - S(.72, .95, d)) * (.55 + .45 * np.clip(lit + .2, -1, 1)) + deep * .5 * np.exp(-((d - 1.0) / .2) ** 2) * (.55 - .45 * np.clip(lit, -1, 1))
    if rays:
        t = np.arctan2(w, u)
        ray = np.clip(np.sin(t * 7 + 1.3) * .5 + np.sin(t * 11 + s * 90) * .35 + np.sin(t * 17) * .25, 0, 1)
        v = v + rays * ray * np.exp(-d / 5.5) * S(1.0, 1.6, d)


for cx, cy, s, d, q in ((-.12, -.66, .085, .30, .34), (-.62, .12, .05, .26, .26), (-.30, .10, .045, .24, .22), (.10, -.44, .10, .20, 0), (.34, -.52, .08, .22, 0), (.62, -.40, .07, .22, .12), (-.44, -.50, .065, .20, 0), (.0, -.12, .05, .18, 0), (.56, .06, .06, .2, 0)):
    crater(cx, cy, s, d, q)
for _ in range(260):
    a, q = rng.uniform(0, 6.28), np.sqrt(rng.uniform(0, .86))
    crater(q * np.cos(a), q * np.sin(a), rng.uniform(.006, .030) * rng.uniform(.5, 1), rng.uniform(.05, .13))
v = v * (.66 + .34 * h ** .55)                             # darker towards the rim
# the wound
n = (fbm(7, 201, 4) - .5) * .42 + (np.abs(fbm(16, 231, 2) - .4)) * .20
e = (np.hypot((x - .84) / .42, (y - .56) / .56) + n * 1.5) - 1.0
gone = 1 - S(-.015, .015, e)
edge = np.exp(-(np.clip(e, 0, 9) / .035) ** 2) * (1 - gone)
v = v + .30 * edge
for a0, L in ((200, .62), (232, .85), (168, .42), (262, .55)):      # cracks
    px, py, a = .84 + .40 * np.cos(np.radians(a0)), .56 + .53 * np.sin(np.radians(a0)), np.radians(a0)
    for i in range(int(L / .004)):
        a += rng.normal(0, .16)
        a += (np.radians(a0) - a) * .1
        px += .004 * np.cos(a); py += .004 * np.sin(a)
        w = .006 * (1 - i * .004 / L) + .0015
        v = v - .16 * np.exp(-(np.hypot(x - px, y - py) / w) ** 2)
v = np.clip(v, 0, 1.15)
for k, (cx, cy, s) in enumerate(((.63, .58, .05), (.74, .36, .032), (.58, .74, .026))):      # splinters that still hang there
    d = np.hypot((x - cx) / s, (y - cy) / (s * 1.4)) + (fbm(26, 300 + k, 3) - .4) * 2.2
    gone = gone * S(.9, 1.0, d)
c = np.stack([.80 * v + .10 * v * v, .87 * v + .06 * v * v, 1.0 * v], -1)
c[..., 2] += .035 * sea
al = 1 - gone * .94
im = np.clip(np.concatenate([c * .95, al[..., None]], -1) * 255, 0, 255).astype(np.uint8)
Image.fromarray(im, "RGBA").resize((N, N), Image.LANCZOS).save("assets/textures/moon.png")
bg = Image.new("RGBA", (N, N), (20, 26, 60, 255))
p = Image.fromarray(im, "RGBA").resize((N, N), Image.LANCZOS)
mask = Image.fromarray((np.array(p)[..., 3] * (np.hypot(*np.meshgrid(np.linspace(-1, 1, N), np.linspace(-1, 1, N))) < .985)).astype(np.uint8))
bg.paste(p, (0, 0), mask); bg.convert("RGB").save("build/moon_preview.png")
