"""Numpy-painted tileable textures (system Python: numpy + opencv). Every painter returns (color, height, rough, metal).

color  float HxWx3 sRGB 0..1, height HxW 0..1, rough/metal HxW 0..1. All maps wrap seamlessly.
"""
import cv2
import numpy as np

F = np.float32


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], F)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.asarray(t, F)
    if t.ndim == 2 and (np.ndim(a) in (1, 3) or np.ndim(b) in (1, 3)):
        t = t[..., None]
    return a * (1 - t) + b * t


def noise(n, beta=1.8, seed=0, lo=1, hi=None, aspect=(1.0, 1.0)):
    """Tileable 1/f^beta noise squashed to 0..1 around 0.5. aspect < 1 stretches along that axis (y, x)."""
    r = np.random.default_rng(seed)
    m, w = (n, n) if np.isscalar(n) else n
    f = np.fft.rfft2(r.standard_normal((m, w)))
    ky = np.fft.fftfreq(m)[:, None] * m / aspect[0]
    kx = np.fft.rfftfreq(w)[None, :] * w / aspect[1]
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    amp = k ** (-beta)
    amp[k < lo] = 0
    if hi:
        amp *= np.exp(-(k / hi) ** 2)
    amp[0, 0] = 0
    x = np.fft.irfft2(f * amp, s=(m, w))
    x = (x - x.mean()) / (x.std() + 1e-9)
    return (0.5 + 0.5 * np.tanh(x * 0.9)).astype(F)


def warp(img, dx, dy):
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(F)
    return cv2.remap(img.astype(F), ((xx + dx) % w).astype(F), ((yy + dy) % h).astype(F), cv2.INTER_LINEAR,
                     borderMode=cv2.BORDER_WRAP)


def wrapped(fn, img, pad=32):
    """Run a filter that is unaware of wrapping on a padded copy."""
    p = cv2.copyMakeBorder(img.astype(F), pad, pad, pad, pad, cv2.BORDER_WRAP)
    return fn(p)[pad:-pad, pad:-pad]


def blur(img, s):
    return wrapped(lambda p: cv2.GaussianBlur(p, (0, 0), s), img, int(s * 3 + 4))


def kuwahara(img, r=3):
    """Edge-preserving painterly filter: each pixel takes the mean of its calmest quadrant."""
    def f(p):
        k = r + 1
        lum = p.mean(axis=2)
        box = lambda a, ax, ay: cv2.boxFilter(a, -1, (k, k), anchor=(ax, ay), borderType=cv2.BORDER_REFLECT)
        best = out = None
        for ay in (0, r):
            for ax in (0, r):
                m = box(lum, ax, ay)
                v = box(lum * lum, ax, ay) - m * m
                c = box(p, ax, ay)
                if best is None:
                    best, out = v, c
                else:
                    s = v < best
                    best = np.where(s, v, best)
                    out = np.where(s[..., None], c, out)
        return out
    return wrapped(f, img, r * 3 + 4)


def bricks(n, tile_m, rows, wmin, wmax, seed, warp_px=5.0, corner=0.03):
    """Irregular running-bond layout: label map, distance to the block edge (m), 4 randoms per block."""
    r = np.random.default_rng(seed)
    hs = r.uniform(0.75, 1.25, rows)
    hs = np.cumsum(np.concatenate([[0], hs / hs.sum()])) * tile_m
    yy, xx = np.mgrid[0:n, 0:n].astype(F)
    wx = (noise(n, 1.6, seed + 1, 2) - 0.5) * 2 * warp_px
    wy = (noise(n, 1.6, seed + 2, 2) - 0.5) * 2 * warp_px
    X = ((xx + wx) % n) * tile_m / n
    Y = ((yy + wy) % n) * tile_m / n
    lab = np.zeros((n, n), np.int32)
    dist = np.zeros((n, n), F)
    k = 0
    for i in range(rows):
        ws = []
        while sum(ws) < tile_m:
            ws.append(r.uniform(wmin, wmax))
        ws = np.array(ws) * tile_m / sum(ws)
        c0 = np.concatenate([[0], np.cumsum(ws)[:-1]])
        c1 = np.cumsum(ws)
        off = r.uniform(0, tile_m)
        sel = (Y >= hs[i]) & (Y < hs[i + 1] + (1e-6 if i == rows - 1 else 0))
        xs = (X[sel] - off) % tile_m
        idx = np.clip(np.searchsorted(c0, xs, side="right") - 1, 0, len(ws) - 1)
        dx = np.minimum(xs - c0[idx], c1[idx] - xs)
        dy = np.minimum(Y[sel] - hs[i], hs[i + 1] - Y[sel])
        d = np.minimum(dx, dy)
        inc = (dx < corner) & (dy < corner)
        d = np.where(inc, corner - np.hypot(corner - dx, corner - dy), d)
        lab[sel] = k + idx
        dist[sel] = d
        k += len(ws)
    return lab, np.clip(dist, 0, 9), r.uniform(0, 1, (k, 4)).astype(F)


def voronoi(n, tile_m, cells, seed, jitter=0.85, aspect=1.0):
    """Tileable Voronoi cells: labels, distance to the edge (m), 4 randoms per cell."""
    r = np.random.default_rng(seed)
    ny, nx = cells, max(2, int(round(cells / aspect)))
    pts = [((i + 0.5 + r.uniform(-.5, .5) * jitter) / nx, (j + 0.5 + r.uniform(-.5, .5) * jitter) / ny)
           for j in range(ny) for i in range(nx)]
    yy, xx = np.mgrid[0:n, 0:n].astype(F) / n
    xx = xx + (noise(n, 1.7, seed + 5, 2) - 0.5) * 0.05
    yy = yy + (noise(n, 1.7, seed + 6, 2) - 0.5) * 0.05
    f1 = np.full((n, n), 9, F)
    f2 = np.full((n, n), 9, F)
    lab = np.zeros((n, n), np.int32)
    for i, (px, py) in enumerate(pts):
        dx = (xx - F(px) + 0.5) % 1.0 - 0.5
        dy = (yy - F(py) + 0.5) % 1.0 - 0.5
        d = np.sqrt(dx * dx + dy * dy)
        c = d < f1
        f2 = np.where(c, f1, np.minimum(f2, d))
        f1 = np.where(c, d, f1)
        lab[c] = i
    return lab, (f2 - f1) * 0.5 * tile_m, r.uniform(0, 1, (len(pts), 4)).astype(F)


def painted_light(h, k=1.0):
    """Hand-painted form light: lighter top edges, darker bottom edges."""
    gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1)
    return np.clip((gy + gx * 0.35) * k, -1, 1)


def normal(h, strength=6.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    v = np.stack([-gx, gy, np.ones_like(h)], -1)     # OpenGL (+Y up), image row 0 = top
    v /= np.linalg.norm(v, axis=-1, keepdims=True)
    return (v * 0.5 + 0.5).astype(F)


def moss_color(mid, fine):
    return mix(hexc("#1f2716"), hexc("#454f29"), mid) * (0.7 + 0.6 * fine[..., None])


# --------------------------------------------------------------------------- painters
def stone(n, tile_m=2.0, rows=5, wmin=0.38, wmax=0.75, base="#6b6c74", warm="#7c7063", cool="#59647a", mortar="#26262c",
          seed=1, moss=0.0, bevel=0.035, contrast=1.0, crack=0.4):
    lab, d, rnd = bricks(n, tile_m, rows, wmin, wmax, seed)
    big = noise(n, 1.9, seed + 10, 2)
    mid = noise(n, 1.5, seed + 11, 4)
    fine = noise(n, 1.0, seed + 12, 12)
    q = rnd[lab]
    h = smooth(0.004, bevel, d + (mid - 0.5) * 0.02)
    h = h * (0.75 + 0.25 * q[..., 0]) + (mid - 0.5) * 0.22 + (fine - 0.5) * 0.06
    crk = (1 - smooth(0.0, 0.012, np.abs(noise(n, 1.7, seed + 13, 3) - 0.5))) * smooth(0.55, 0.75, noise(n, 1.8, seed + 14, 2)) * crack
    h = np.clip(blur(h - crk * 0.35, 0.8), 0, 1)
    c = hexc(base) * (0.78 + 0.44 * q[..., 1:2])
    c = mix(c, hexc(warm), 0.5 * smooth(0.55, 0.95, q[..., 2]))
    c = mix(c, hexc(cool), 0.5 * smooth(0.55, 0.95, q[..., 3]))
    c = c * (0.8 + 0.4 * mid[..., None]) * (0.92 + 0.16 * fine[..., None])
    c = mix(c, c * 0.62, 0.7 * smooth(0.55, 0.9, big))
    c = c * (1 + np.clip(painted_light(blur(h, 1.5), 5.0 * contrast), -0.45, 0.55)[..., None])
    c = mix(hexc(mortar), c, 0.25 + 0.75 * smooth(0.0, 0.05, d))
    c = mix(c, hexc(mortar) * 0.8, crk * 0.8)
    rough = 0.82 + 0.12 * mid
    if moss > 0:
        m = smooth(1.0 - moss, 1.18 - moss, noise(n, 1.6, seed + 15, 3) + (0.35 - np.clip(d, 0, 0.08) * 4) * 0.5)
        c = mix(c, moss_color(mid, fine), m * 0.92)
        h = np.clip(h + m * 0.12 * fine, 0, 1)
        rough = mix(rough, 0.95, m)
    return kuwahara(np.clip(c, 0, 1), 3), h, np.clip(rough, 0, 1), np.zeros((n, n), F)


def checker(n, tile_m=4.0, k=6, light="#a9a196", dark="#2b2b33", seed=3):
    """Worn black-and-white hall floor."""
    s = tile_m / k
    yy, xx = np.mgrid[0:n, 0:n].astype(F)
    X = ((xx + (noise(n, 1.8, seed, 2) - 0.5) * 4) % n) * tile_m / n
    Y = ((yy + (noise(n, 1.8, seed + 1, 2) - 0.5) * 4) % n) * tile_m / n
    ix, iy = np.floor(X / s).astype(int) % k, np.floor(Y / s).astype(int) % k
    fx, fy = (X / s) % 1, (Y / s) % 1
    d = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy)) * s
    q = np.random.default_rng(seed).uniform(0, 1, (k, k, 4)).astype(F)[iy, ix]
    par = ((ix + iy) % 2).astype(F)
    mid = noise(n, 1.4, seed + 3, 3)
    fine = noise(n, 1.0, seed + 4, 16)
    veins = 1 - smooth(0, 0.03, np.abs(noise(n, 1.6, seed + 5, 3) - 0.5))
    crk = (1 - smooth(0.0, 0.006, np.abs(noise(n, 1.75, seed + 6, 2) - 0.5))) * smooth(0.5, 0.7, noise(n, 1.8, seed + 7, 2))
    c = mix(hexc(dark) * (0.85 + 0.5 * q[..., 1:2]), hexc(light) * (0.82 + 0.3 * q[..., 1:2]), par)
    c = mix(c, c * 1.35 + 0.03, veins * 0.35)
    c = c * (0.78 + 0.4 * mid[..., None]) * (0.94 + 0.12 * fine[..., None])
    c = mix(c, hexc("#3a322c"), 0.45 * smooth(0.6, 0.95, noise(n, 1.9, seed + 8, 2)))
    chips = smooth(0.7, 0.9, noise(n, 1.3, seed + 9, 6)) * smooth(0.05, 0.0, d)
    ed = smooth(0.0, 0.012, d - chips * 0.03)
    c = mix(hexc("#17161a"), c, 0.15 + 0.85 * ed)
    c = mix(c, hexc("#151417"), crk * 0.85)
    h = np.clip(0.55 * ed + 0.2 * q[..., 0] + 0.15 * mid - crk * 0.4, 0, 1)
    c = c * (1 + np.clip(painted_light(blur(h, 1.2), 2.5), -0.3, 0.35)[..., None])
    rough = 0.32 + 0.35 * mid + 0.3 * (1 - ed) + 0.1 * (1 - par)
    return kuwahara(np.clip(c, 0, 1), 3), h, np.clip(rough, 0, 1), np.zeros((n, n), F)


def cobble(n, tile_m=2.0, cells=6, seed=5, base="#6d6a66", dark="#25231f", moss=0.35, leaves=0.0):
    lab, d, rnd = voronoi(n, tile_m, cells, seed)
    q = rnd[lab]
    mid = noise(n, 1.5, seed + 11, 4)
    fine = noise(n, 1.0, seed + 12, 14)
    h = np.clip(np.sqrt(np.clip(d / 0.11, 0, 1)) * (0.7 + 0.3 * q[..., 0]) + (mid - 0.5) * 0.12, 0, 1)
    c = hexc(base) * (0.7 + 0.55 * q[..., 1:2])
    c = mix(c, hexc("#6d5c4c"), 0.6 * smooth(0.5, 0.9, q[..., 2]))
    c = mix(c, hexc("#4e5866"), 0.6 * smooth(0.55, 0.95, q[..., 3]))
    c = c * (0.8 + 0.4 * mid[..., None]) * (0.92 + 0.16 * fine[..., None])
    c = c * (1 + np.clip(painted_light(blur(h, 1.5), 4.0), -0.45, 0.5)[..., None])
    c = mix(hexc(dark), c, 0.15 + 0.85 * smooth(0.0, 0.03, d))
    if moss:
        m = smooth(1 - moss, 1.2 - moss, noise(n, 1.6, seed + 13, 3) + 0.25 - np.clip(d, 0, .1) * 4)
        c = mix(c, moss_color(mid, fine), m * 0.9)
    if leaves:
        c = scatter_leaves(c, leaves, seed + 40)
    return kuwahara(np.clip(c, 0, 1), 3), h, np.clip(0.75 + 0.15 * mid, 0, 1), np.zeros((n, n), F)


def slate(n, tile_m=2.0, rows=8, per=7, seed=7, base="#2b3344"):
    """Overlapping roof slates: rows run down the image, a drip shadow under every row."""
    yy, xx = np.mgrid[0:n, 0:n].astype(F) / n
    xx = xx + (noise(n, 1.7, seed, 2) - 0.5) * 0.012
    yy = (yy + (noise(n, 1.7, seed + 1, 3) - 0.5) * 0.014) % 1
    row = np.floor(yy * rows).astype(int) % rows
    fy = (yy * rows) % 1
    r = np.random.default_rng(seed)
    X = xx * per + (row % 2) * 0.5 + r.uniform(0, 1, rows)[row] * 0.35
    col = np.floor(X).astype(int) % per
    fx = X % 1
    q = r.uniform(0, 1, (rows, per, 4)).astype(F)[row, col]
    mid = noise(n, 1.5, seed + 4, 4)
    fine = noise(n, 1.1, seed + 5, 10, aspect=(0.35, 1))
    bottom = 0.86 + q[..., 0] * 0.12
    dx = np.minimum(fx, 1 - fx)
    edge = smooth(0.0, 0.05, dx) * smooth(1.0, 0.94, fy / bottom)
    h = np.where(fy > bottom, 0.02, edge * (0.35 + 0.65 * fy) * (0.85 + 0.3 * q[..., 1]))
    c = hexc(base) * (0.65 + 0.7 * q[..., 2:3])
    c = mix(c, hexc("#3f4354"), 0.5 * smooth(0.6, 1, q[..., 3]))
    c = mix(c, hexc("#3b3a30"), 0.4 * smooth(0.7, 0.95, noise(n, 1.7, seed + 6, 2)))
    c = c * (0.8 + 0.35 * mid[..., None]) * (0.85 + 0.3 * fine[..., None]) * (0.62 + 0.6 * fy[..., None])
    c = mix(hexc("#0f1119"), c, 0.12 + 0.88 * edge)
    lip = smooth(0.80, 0.93, fy / bottom) * (fy <= bottom) * smooth(0.02, 0.12, dx)
    c = c + lip[..., None] * 0.10
    c = np.where((fy > bottom)[..., None], hexc("#0d0f16"), c)
    return (kuwahara(np.clip(c, 0, 1), 3), np.clip(h, 0, 1).astype(F), np.clip(0.45 + 0.35 * mid, 0, 1),
            np.zeros((n, n), F))


def wood(n, tile_m=2.0, planks=8, seed=9, base="#5c3a25", dark="#21140d", light="#8a5a36", seams=True):
    """Planks and grain running along v (the image vertical)."""
    yy, xx = np.mgrid[0:n, 0:n].astype(F) / n
    r = np.random.default_rng(seed)
    cuts = np.cumsum(np.concatenate([[0], r.uniform(0.75, 1.25, planks)]))
    cuts = cuts / cuts[-1]
    X = (xx + (noise(n, 1.8, seed + 1, 1, aspect=(0.3, 1)) - 0.5) * 0.006) % 1
    i = np.clip(np.searchsorted(cuts, X.ravel(), side="right").reshape(X.shape) - 1, 0, planks - 1)
    d = np.minimum(X - cuts[i], cuts[i + 1] - X) * tile_m
    q = r.uniform(0, 1, (planks, 4)).astype(F)[i]
    g = noise(n, 1.3, seed + 2, 2, aspect=(0.10, 1))
    g2 = noise(n, 0.9, seed + 3, 20, aspect=(0.06, 1))
    g = warp(g, np.zeros_like(X), q[..., 0] * n)
    knots = noise(n, 1.8, seed + 4, 3, aspect=(0.5, 1))
    ring = np.sin((g * 5 + knots * 3) * np.pi * 2) * 0.5 + 0.5
    c = mix(hexc(dark), hexc(base), 0.35 + 0.65 * g)
    c = mix(c, hexc(light), 0.35 * smooth(0.6, 1.0, ring))
    c = c * (0.7 + 0.6 * q[..., 1:2]) * (0.86 + 0.28 * g2[..., None])
    c = mix(c, c * 0.6, 0.6 * smooth(0.7, 0.95, noise(n, 1.9, seed + 5, 2)))
    h = np.clip(0.55 + 0.25 * (g - 0.5) - 0.18 * smooth(0.5, 1, g2) + 0.12 * q[..., 2], 0, 1)
    if seams:
        e = smooth(0.0, 0.016, d)
        h = h * e
        c = mix(hexc(dark) * 0.55, c, 0.1 + 0.9 * e)
        c = c + (smooth(0.03, 0.012, d) * smooth(0.0, 0.012, d) * 0.07)[..., None]
    return kuwahara(np.clip(c, 0, 1), 2), h.astype(F), np.clip(0.62 + 0.25 * g2, 0, 1), np.zeros((n, n), F)


def metal(n, seed=11, base="#2a2c31", hi="#6b6f78", rust=0.35, rustc="#5a3320", gold=False):
    mid = noise(n, 1.5, seed, 3)
    dents = noise(n, 1.9, seed + 1, 5)
    fine = noise(n, 0.8, seed + 2, 20)
    c = mix(hexc(base), hexc(hi), 0.35 * smooth(0.45, 0.95, dents)) * (0.75 + 0.5 * fine[..., None])
    rm = smooth(1 - rust, 1.2 - rust, mid)
    c = mix(c, hexc(rustc) * (0.7 + 0.6 * fine[..., None]), rm * 0.8)
    h = np.clip(0.5 + (dents - 0.5) * 0.7 + (fine - 0.5) * 0.12 - rm * 0.1, 0, 1)
    rough = np.clip(0.38 + 0.25 * mid + 0.3 * rm, 0, 1)
    met = np.clip((0.95 if gold else 0.7) - rm * 0.7, 0, 1).astype(F)
    c = c * (1 + np.clip(painted_light(blur(h, 2), 3), -0.3, 0.3)[..., None])
    return kuwahara(np.clip(c, 0, 1), 2), h, rough, met


def plain_stone(n, seed=13, base="#706c6c"):
    """Carved trim stone without joints: arches, pillars, mullions, stairs."""
    big = noise(n, 1.9, seed, 1)
    mid = noise(n, 1.4, seed + 1, 4)
    fine = noise(n, 0.8, seed + 2, 24)
    pits = smooth(0.8, 0.95, noise(n, 1.0, seed + 3, 12))
    crk = (1 - smooth(0.0, 0.01, np.abs(noise(n, 1.7, seed + 4, 2) - 0.5))) * smooth(0.6, 0.8, noise(n, 1.8, seed + 5, 2))
    c = hexc(base) * (0.80 + 0.20 * big[..., None] + 0.14 * mid[..., None]) * (0.95 + 0.10 * fine[..., None])
    c = mix(c, hexc("#7c6a56"), 0.3 * smooth(0.6, 0.95, big))
    c = mix(c, c * 0.55, np.clip(0.5 * pits + 0.8 * crk, 0, 1))
    h = np.clip(0.5 + (mid - 0.5) * 0.18 - pits * 0.12 - crk * 0.35, 0, 1)
    c = c * (1 + np.clip(painted_light(blur(h, 2.0), 3), -0.3, 0.35)[..., None])
    return kuwahara(np.clip(c, 0, 1), 3), h, np.clip(0.75 + 0.15 * mid, 0, 1), np.zeros((n, n), F)


def rock(n, tile_m=4.0, seed=15, base="#4c5160", moss=0.3):
    """Craggy hill rock with vertical fractures."""
    lab, d, rnd = voronoi(n, tile_m, 5, seed, jitter=0.95, aspect=0.55)
    q = rnd[lab]
    mid = noise(n, 1.6, seed + 1, 3, aspect=(0.5, 1))
    fine = noise(n, 1.1, seed + 2, 10, aspect=(0.6, 1))
    h = np.clip(smooth(0, 0.30, d) * (0.45 + 0.55 * q[..., 0]) + (mid - 0.5) * 0.5 + (fine - 0.5) * 0.15, 0, 1)
    c = hexc(base) * (0.62 + 0.55 * q[..., 1:2]) * (0.7 + 0.6 * mid[..., None]) * (0.88 + 0.24 * fine[..., None])
    c = mix(c, hexc("#5e5348"), 0.45 * smooth(0.55, 0.95, q[..., 2]))
    c = c * (1 + np.clip(painted_light(blur(h, 2.5), 5), -0.5, 0.6)[..., None])
    c = mix(hexc("#14151b"), c, 0.35 + 0.65 * smooth(0, 0.05, d))
    m = smooth(1 - moss, 1.2 - moss, noise(n, 1.7, seed + 6, 2) + (h - 0.5) * 0.2)
    c = mix(c, moss_color(fine, mid), m * 0.9)
    return kuwahara(np.clip(c, 0, 1), 4), h, np.clip(0.8 + 0.12 * mid, 0, 1), np.zeros((n, n), F)


def scatter_leaves(c, density, seed, colors=("#7a2f1a", "#98421c", "#5a2415", "#8a5a22", "#3c1d14")):
    """density = leaves per 100x100 px."""
    n = c.shape[0]
    r = np.random.default_rng(seed)
    out = (np.clip(c, 0, 1) * 255).astype(np.uint8).copy()
    t = np.linspace(-1, 1, 9)
    w = (1 - t * t) * 0.45 * (1 + 0.25 * np.cos(t * 9))
    shape = np.concatenate([np.stack([t, w], -1), np.stack([t[::-1], -w[::-1]], -1)])
    for _ in range(int(density * (n / 100) ** 2)):
        x, y = r.integers(0, n, 2)
        s = r.uniform(0.006, 0.013) * n
        a = r.uniform(0, 2 * np.pi)
        P = shape * s @ np.array([[np.cos(a), np.sin(a)], [-np.sin(a), np.cos(a)]])
        col = tuple(float(v) for v in np.clip(hexc(colors[r.integers(len(colors))]) * r.uniform(0.7, 1.25), 0, 1) * 255)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                Q = P + [x + ox, y + oy]
                if Q[:, 0].max() < 0 or Q[:, 0].min() > n or Q[:, 1].max() < 0 or Q[:, 1].min() > n:
                    continue
                cv2.fillPoly(out, [np.round((Q + [1.5, 2.0]) * 16).astype(np.int32)], (18, 14, 12), cv2.LINE_AA, 4)
                cv2.fillPoly(out, [np.round(Q * 16).astype(np.int32)], col, cv2.LINE_AA, 4)
                cv2.line(out, tuple(np.round(Q[0]).astype(int).tolist()), tuple(np.round(Q[8]).astype(int).tolist()),
                         tuple(v * 0.6 for v in col), 1, cv2.LINE_AA)
    return out.astype(F) / 255


def moss_ground(n, seed=21, base=("#191f14", "#323d20", "#4c552b"), leaves=0.5):
    big = noise(n, 1.8, seed, 2)
    mid = noise(n, 1.3, seed + 1, 5)
    blades = noise(n, 0.7, seed + 2, 30)
    c = mix(hexc(base[0]), hexc(base[1]), smooth(0.15, 0.7, mid))
    c = mix(c, hexc(base[2]), 0.7 * smooth(0.6, 0.95, big * 0.5 + blades * 0.5))
    c = c * (0.75 + 0.5 * blades[..., None])
    c = mix(c, hexc("#2b2417"), 0.7 * smooth(0.75, 0.95, noise(n, 1.7, seed + 3, 3)))
    h = np.clip(0.4 * mid + 0.4 * blades + 0.2 * big, 0, 1)
    c = c * (1 + np.clip(painted_light(blur(h, 1.0), 2.5), -0.35, 0.4)[..., None])
    c = kuwahara(np.clip(c, 0, 1), 3)
    if leaves:
        c = scatter_leaves(c, leaves, seed + 9)
    return c, h, np.full((n, n), 0.92, F), np.zeros((n, n), F)


def dirt(n, seed=31, leaves=0.7):
    big = noise(n, 1.8, seed, 2)
    mid = noise(n, 1.3, seed + 1, 5)
    fine = noise(n, 0.9, seed + 2, 20)
    c = mix(hexc("#2d2219"), hexc("#5a4531"), smooth(0.2, 0.9, big * 0.5 + mid * 0.5))
    c = c * (0.8 + 0.4 * fine[..., None])
    lab, d, rnd = voronoi(n, 2.0, 14, seed + 3)
    q = rnd[lab]
    sh = smooth(0.012, 0.05, d) * (q[..., 0] > 0.72)
    c = mix(c, hexc("#6c6660") * (0.6 + 0.7 * q[..., 1:2]), sh)
    h = np.clip(0.35 + 0.35 * mid + 0.3 * sh, 0, 1)
    c = c * (1 + np.clip(painted_light(blur(h, 1.2), 3), -0.4, 0.45)[..., None])
    c = scatter_leaves(kuwahara(np.clip(c, 0, 1), 3), leaves, seed + 9)
    return c, h.astype(F), np.full((n, n), 0.9, F), np.zeros((n, n), F)


def litter(n, seed=41):
    """Fallen needles and leaves under the trees."""
    c, h, ro, me = moss_ground(n, seed, ("#1b1712", "#352a1c", "#4c3a24"), 0)
    r = np.random.default_rng(seed)
    img = (c * 255).astype(np.uint8).copy()
    cols = [(96, 62, 34), (60, 40, 24), (120, 78, 40), (44, 50, 26)]
    for _ in range(9000):
        x, y, a, L = r.uniform(0, n), r.uniform(0, n), r.uniform(0, np.pi), r.uniform(6, 16)
        col = cols[r.integers(4)]
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                px, py = x + ox, y + oy
                if -20 < px < n + 20 and -20 < py < n + 20:
                    cv2.line(img, (int(px), int(py)), (int(px + np.cos(a) * L), int(py + np.sin(a) * L)), col, 1, cv2.LINE_AA)
    c = scatter_leaves(img.astype(F) / 255, 2.6, seed + 9)
    return kuwahara(c, 2), h, ro, me


# --------------------------------------------------------------------------- glass, carpets, decals
def glass(w, h, tint="#ffb347", deep="#8c3a0a", lead="#0c0a0a", pane=(6, 12), seed=51, style="diamond", glow=1.0):
    """Leaded window glass: colour and emission maps."""
    yy, xx = np.mgrid[0:h, 0:w].astype(F)
    u, v = xx / w, yy / h
    n1 = cv2.resize(noise(256, 1.7, seed, 1), (w, h), interpolation=cv2.INTER_CUBIC)
    a, b = (u * pane[0] + v * pane[1], u * pane[0] - v * pane[1]) if style == "diamond" else (u * pane[0], v * pane[1])
    e = 0.5 - np.maximum(np.abs((a % 1) - 0.5), np.abs((b % 1) - 0.5))
    ids = (np.floor(a).astype(int) * 31 + np.floor(b).astype(int) * 17) % 97
    rv = np.random.default_rng(seed).uniform(0.72, 1.15, 97).astype(F)[ids]
    centre = np.exp(-(((u - 0.5) / 0.55) ** 2 + ((v - 0.62) / 0.55) ** 2))
    g = np.clip((0.25 + 0.75 * centre) * rv * (0.75 + 0.5 * n1), 0, 1.3)
    c = mix(hexc(deep), hexc(tint), np.clip(g, 0, 1)) * (0.6 + 0.6 * np.clip(g, 0, 1.2))[..., None]
    c = c + (smooth(0.12, 0.3, e) * smooth(0.9, 1.2, g) * 0.15)[..., None]
    c = np.clip(mix(c, hexc(lead), smooth(0.055, 0.025, e)), 0, 1)
    return c, np.clip(c * glow, 0, 1)


def ornament(u, v, seed, fold=8, polar=False, n=512):
    """Symmetric 'carpet' pattern field 0..1 made of folded noise."""
    f = noise(n, 1.5, seed, 3)
    if polar:
        t = np.abs(((np.arctan2(v, u) / (2 * np.pi) * fold) % 1) - 0.5) * 2
        mx, my = (t * 0.45 * n) % n, (np.hypot(u, v) * n * 0.9) % n
    else:
        t = np.abs(((u * fold) % 1) - 0.5) * 2
        s = np.abs(((v * fold) % 1) - 0.5) * 2
        mx, my = (t * 0.45 * n) % n, (s * 0.45 * n) % n
    return cv2.remap(f, mx.astype(F), my.astype(F), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)


RED, DEEP, GOLD = "#7a1420", "#3f0a12", "#b98a3c"


def line(x, r0, w):
    return smooth(w, w * 0.4, np.abs(x - r0))


def rug_round(n=1024, seed=61):
    yy, xx = np.mgrid[0:n, 0:n].astype(F)
    u, v = (xx / n - 0.5) * 2, (yy / n - 0.5) * 2
    r, th = np.hypot(u, v), np.arctan2(v, u)
    o1, o2 = ornament(u, v, seed, 12, True), ornament(u, v, seed + 1, 24, True)
    deep, gold = hexc(DEEP), hexc(GOLD)
    c = mix(np.broadcast_to(hexc(RED), (n, n, 3)), deep, smooth(0.5, 0.56, o1))
    c = mix(c, gold, 0.85 * line(o1, 0.62, 0.02) * (r < 0.70))
    c = mix(c, mix(np.broadcast_to(deep, (n, n, 3)), gold, smooth(0.52, 0.56, o2)), smooth(0.71, 0.72, r) * smooth(0.92, 0.91, r))
    c = mix(c, gold, line(r, np.cos(th * 8) * 0.08 + 0.17, 0.014))
    for r0 in (0.30, 0.70, 0.93):
        c = mix(c, gold, line(r, r0, 0.012))
    c = c * (0.88 + 0.12 * np.sin(xx * np.pi * 0.7) * np.sin(yy * np.pi * 0.7))[..., None] * (0.75 + 0.5 * noise(n, 1.7, seed + 3, 2)[..., None])
    c = mix(c, gold * 0.8, smooth(0.955, 0.965, r))
    return np.clip(c, 0, 1), (r < 0.97 + 0.02 * np.sign(np.sin(th * 220))).astype(F)


def rug_runner(w=512, h=1024, seed=71):
    """Carpet runner with side borders, tiles along v."""
    yy, xx = np.mgrid[0:h, 0:w].astype(F)
    u, v = xx / w, yy / h
    o1 = ornament(u - 0.5, v, seed, 2)
    o2 = ornament(u, v * 2, seed + 1, 4)
    deep, gold = hexc(DEEP), hexc(GOLD)
    c = mix(np.broadcast_to(hexc(RED), (h, w, 3)), deep, smooth(0.5, 0.56, o1))
    c = mix(c, gold, 0.8 * line(o1, 0.62, 0.02))
    e = np.minimum(u, 1 - u)
    c = mix(c, mix(np.broadcast_to(deep, (h, w, 3)), gold, smooth(0.5, 0.56, o2)), smooth(0.13, 0.125, e))
    for r0 in (0.02, 0.13):
        c = mix(c, gold, line(e, r0, 0.008))
    c = c * (0.9 + 0.1 * np.sin(xx * 2.2) * np.sin(yy * 2.2))[..., None]
    wear = cv2.resize(noise(512, 1.7, seed + 3, 1), (w, h))
    return np.clip(c * (0.75 + 0.5 * wear[..., None]), 0, 1)


def medallion(n=1024, seed=81):
    """Inlaid compass star of the hall floor, transparent outside the circle."""
    yy, xx = np.mgrid[0:n, 0:n].astype(F)
    u, v = (xx / n - 0.5) * 2, (yy / n - 0.5) * 2
    r, th = np.hypot(u, v), np.arctan2(v, u)
    light, dark, brass = hexc("#a9a196"), hexc("#2b2b33"), hexc("#8a6a34")
    c = np.broadcast_to(light, (n, n, 3)).copy()

    def star(c, k, R, inner, a, b, phase=0.0):
        t = ((th + phase) / (2 * np.pi) * k) % 1
        edge = inner + (R - inner) * (np.abs(t - 0.5) * 2) ** 3
        return mix(c, np.where((t < 0.5)[..., None], a, b), smooth(0.006, -0.006, r - edge))
    c = star(c, 16, 0.80, 0.22, dark, dark * 1.9, np.pi / 16)
    c = star(c, 8, 0.88, 0.20, brass, brass * 0.5)
    c = star(c, 4, 0.90, 0.16, light * 1.05, dark)
    for r0, w, col in ((0.93, 0.016, brass), (0.985, 0.014, dark), (0.13, 0.012, brass)):
        c = mix(c, col, line(r, r0, w))
    c = np.where(((r > 0.945) & (r < 0.972) & ((th / (2 * np.pi) * 48) % 1 < 0.5))[..., None], dark, c)
    mid = noise(n, 1.5, seed, 3)
    crk = (1 - smooth(0.0, 0.006, np.abs(noise(n, 1.75, seed + 1, 2) - 0.5))) * smooth(0.55, 0.7, noise(n, 1.8, seed + 2, 2))
    c = mix(c * (0.7 + 0.5 * mid[..., None]), hexc("#151417"), crk * 0.8)
    return kuwahara(np.clip(c, 0, 1), 2), smooth(1.0, 0.995, r)


def parchment_map(w=1024, h=720, seed=91):
    """Old forest map for the bedroom wall (no text): castle, moat, trees, ring borders, the path."""
    base = mix(np.broadcast_to(hexc("#b89a66"), (h, w, 3)), hexc("#8f7446"), cv2.resize(noise(512, 1.6, seed, 2), (w, h)))
    img = (base * 255).astype(np.uint8).copy()
    ink = (52, 34, 22)
    r = np.random.default_rng(seed)
    cx, cy = int(w * 0.5), int(h * 0.30)
    for R in (150, 260, 380):
        p = lambda a: (int(cx + R * 1.15 * np.cos(a)), int(cy + R * 0.85 * np.sin(a)))
        for k in range(0, 360, 6):
            cv2.line(img, p(np.radians(k)), p(np.radians(k + 3.5)), (110, 44, 26), 2, cv2.LINE_AA)
    for dx, hh in ((-44, 52), (-23, 80), (0, 109), (23, 75), (44, 57)):
        x0, y0 = cx + dx, cy - hh
        cv2.rectangle(img, (x0 - 8, y0), (x0 + 8, cy), ink, 2, cv2.LINE_AA)
        cv2.fillPoly(img, [np.array([[x0 - 12, y0], [x0 + 12, y0], [x0, y0 - 28]])], ink, cv2.LINE_AA)
    cv2.ellipse(img, (cx, cy + 14), (90, 34), 0, 0, 360, ink, 2, cv2.LINE_AA)
    for _ in range(420):
        a, R = r.uniform(0, 2 * np.pi), r.uniform(120, 560)
        x, y = int(cx + R * 1.15 * np.cos(a)), int(cy + R * 0.85 * np.sin(a))
        if not (30 < x < w - 30 and 40 < y < h - 30) or (abs(x - cx) < 26 and y > cy):
            continue
        s = r.uniform(7, 14)
        for j in range(3):
            yb = y - j * s * 0.55
            k = 1 - j * .25
            cv2.fillPoly(img, [np.array([[x - s * k, yb], [x + s * k, yb], [x, yb - s]]).astype(int)], (70, 58, 34), cv2.LINE_AA)
        cv2.line(img, (x, y), (x, int(y + s * 0.5)), ink, 2, cv2.LINE_AA)
    pts = [(cx, cy + 40)]
    for k in range(9):
        pts.append((int(pts[-1][0] + r.uniform(-60, 60)), pts[-1][1] + 42))
    cv2.polylines(img, [np.array(pts)], False, ink, 3, cv2.LINE_AA)
    yy, xx = np.mgrid[0:h, 0:w].astype(F)
    e = np.minimum(np.minimum(xx, w - xx), np.minimum(yy, h - yy))
    nz = cv2.resize(noise(512, 1.5, seed + 1, 3), (w, h))
    c = mix(np.broadcast_to(hexc("#4a3018"), (h, w, 3)), img.astype(F) / 255, 0.35 + 0.65 * smooth(4, 60, e + nz * 20))
    fold = np.abs(((xx / w * 4) % 1) - 0.5)
    c = c * (1 - 0.12 * smooth(0.48, 0.5, fold))[..., None]
    return np.clip(c, 0, 1), (e + nz * 16 > 10).astype(F)


def flame_card(n=256, seed=95, frames=4):
    """Painted flame flipbook (frames side by side), alpha + emission: hot core, orange rim."""
    out = np.zeros((n, n * frames, 4), F)
    yy, xx = np.mgrid[0:n, 0:n].astype(F)
    v = 1 - yy / n
    for f in range(frames):
        nz = noise(n, 1.5, seed + f, 2)
        u = (xx / n - 0.5) + np.sin(v * 4.5 + f * 1.7) * 0.05 * v + (nz - 0.5) * 0.22 * v
        w = 0.20 * np.sqrt(np.clip(v / 0.18, 0, 1)) * np.clip(1 - v / (0.88 + 0.08 * np.sin(f * 2)), 0, 1) ** 0.75
        d = np.abs(u) / (w + 1e-4)
        c = mix(np.broadcast_to(hexc("#ff5a12"), (n, n, 3)), hexc("#ffb23a"), smooth(0.9, 0.3, d))
        c = mix(c, hexc("#fff2c4"), smooth(0.75, 0.15, d) * smooth(0.75, 0.05, v))
        out[:, f * n:(f + 1) * n, :3] = c
        out[:, f * n:(f + 1) * n, 3] = smooth(1.0, 0.65, d) * (v > 0.01)
    return out


def beam_card(w=128, h=512, seed=97):
    """Moonbeam: bright at the window, fading to the floor and to both sides."""
    yy, xx = np.mgrid[0:h, 0:w].astype(F)
    u, v = xx / w, yy / h
    st = cv2.resize(noise((64, 256), 1.2, seed, 2, aspect=(0.08, 1)), (w, h))
    a = smooth(0.0, 0.25, u) * smooth(1.0, 0.75, u) * (1 - v) ** 1.3 * (0.6 + 0.4 * st)
    return np.dstack([np.broadcast_to(hexc("#8fb4ff"), (h, w, 3)), a]).astype(F)


# --------------------------------------------------------------------------- output
def save_rgb(path, c, q=90):
    cv2.imwrite(path, (np.clip(c[..., ::-1], 0, 1) * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, q])


def save_rgba(path, c, a):
    cv2.imwrite(path, (np.clip(np.dstack([c[..., ::-1], a]), 0, 1) * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])


def save_set(folder, name, maps, nstrength=5.0, size=None):
    c, h, ro, me = maps
    orm = np.dstack([np.ones_like(ro), ro, me])
    for suf, im in (("", c), ("_n", normal(h, nstrength)), ("_orm", orm)):
        if size and im.shape[0] != size:
            im = cv2.resize(im.astype(F), (size, size), interpolation=cv2.INTER_AREA)
        save_rgb(f"{folder}/{name}{suf}.jpg", im, 90 if suf == "" else 86)
