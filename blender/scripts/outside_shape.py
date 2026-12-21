"""Shared shape of the `outside` level (Blender coordinates, metres). Pure numpy: usable in and out of Blender.

Origin = threshold of the castle gate, deck level z = 0. The castle is at +Y, the bridge runs to -Y, the forest is beyond.
"""
import numpy as np

WATER_Z = -5.0
BED_Z = -8.5
BRIDGE_LEN = 25.0        # from y = 0 to y = -25
BRIDGE_W = 5.2
BANK_Z = -0.5            # ground at the forest end of the bridge
X0, X1, Y0, Y1 = -65.0, 65.0, -105.0, 55.0       # terrain rectangle

# castle rock outline (top edge), counter-clockwise from above, starting right of the gate
HILL = np.array([(5, -1.2), (12, -.5), (22, 1.5), (31, 5), (41, 11), (47, 20), (48, 32), (40, 42), (20, 47), (0, 48), (-20, 47),
                 (-38, 42), (-45, 32), (-44, 20), (-38, 11), (-29, 5), (-20, 1.5), (-12, -.5), (-5, -1.2)], float)
# curtain wall corners (towers stand here)
WALL = [(-38, 34), (-38, 17), (-30, 9), (-19, 5.5), (-9, 3), (9, 3), (20, 5.5), (32, 9), (41, 18), (41, 34), (20, 42), (-20, 42)]

PATH = np.array([(0, -24), (-1, -30), (-5, -38), (-2, -47), (6, -54), (7, -63), (-1, -71), (-9, -79), (-6, -90), (2, -99), (3, -106)], float)
BRANCHES = [np.array([(6, -54), (15, -56), (27, -52), (36, -44)], float),
            np.array([(-2, -47), (-14, -50), (-27, -54), (-37, -62)], float),
            np.array([(-1, -71), (12, -77), (26, -84)], float)]
# clearings: x, y, radius, name
CLEAR = [(0, -31, 8, "bridgehead"), (36, -43, 9, "east"), (-38, -63, 10, "west"), (29, -86, 11, "bear"), (-8, -79, 7, "cross")]


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _hash(ix, iy, seed):
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 144665) & 0x7FFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def vnoise(x, y, scale, seed=0):
    """Value noise 0..1, feature size = scale metres."""
    x, y = np.asarray(x, float) / scale, np.asarray(y, float) / scale
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix, y - iy
    u, v = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    h = lambda a, b: _hash(ix + a, iy + b, seed)
    return (h(0, 0) * (1 - u) + h(1, 0) * u) * (1 - v) + (h(0, 1) * (1 - u) + h(1, 1) * u) * v


def fbm(x, y, scale, seed=0, octaves=3):
    s, a, t = 0, 1.0, 0
    for k in range(octaves):
        s = s + a * vnoise(x, y, scale / 2 ** k, seed + k * 7)
        t += a
        a *= .5
    return s / t


def dist_poly(x, y, P, closed=False):
    """Distance to a polyline."""
    x, y = np.asarray(x, float), np.asarray(y, float)
    Q = np.vstack([P, P[:1]]) if closed else P
    d = np.full(np.broadcast(x, y).shape, 1e9)
    for (ax, ay), (bx, by) in zip(Q[:-1], Q[1:]):
        vx, vy = bx - ax, by - ay
        t = np.clip(((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy), 0, 1)
        d = np.minimum(d, np.hypot(x - ax - t * vx, y - ay - t * vy))
    return d


def inside(x, y, P):
    x, y = np.asarray(x, float), np.asarray(y, float)
    c = np.zeros(np.broadcast(x, y).shape, bool)
    for (ax, ay), (bx, by) in zip(P, np.roll(P, -1, 0)):
        m = (ay > y) != (by > y)
        c ^= m & (x < (bx - ax) * (y - ay) / np.where(by == ay, 1e-9, by - ay) + ax)
    return c


def hill_dist(x, y):
    """Signed distance to the castle rock outline (negative inside)."""
    d = dist_poly(x, y, HILL, True)
    return np.where(inside(x, y, HILL), -d, d)


def moat_edge(x, y):
    """Distance outside the rock at which the far bank starts (varies so that the shore is not a parallel curve)."""
    n = fbm(x, y, 22, 5, 2) - .5
    ax = np.abs(np.asarray(x, float))
    return 23.0 - 11.5 * smooth(28, 52, ax) + n * 7 * smooth(5, 16, ax)


def path_dist(x, y):
    d = dist_poly(x, y, PATH)
    for b in BRANCHES:
        d = np.minimum(d, dist_poly(x, y, b) + .5)
    return d


def clear_mask(x, y, grow=0.0):
    m = 0
    for cx, cy, r, _ in CLEAR:
        m = np.maximum(m, 1 - smooth(r * .7 + grow, r + 3 + grow, np.hypot(np.asarray(x, float) - cx, np.asarray(y, float) - cy)))
    return m


def ground(x, y):
    """Terrain height."""
    x, y = np.asarray(x, float), np.asarray(y, float)
    pd = path_dist(x, y)
    cl = clear_mask(x, y)
    far = 1 - smooth(-45, -28, y)
    hills = (fbm(x, y, 30, 11, 3) - .42) * 7.5 * (.35 + .65 * far)
    bumps = (fbm(x, y, 7, 31, 2) - .5) * .9
    flat = np.maximum((1 - smooth(2.0, 9.0, pd)) * .85, cl * .8)
    h = BANK_Z + hills * (1 - flat) + bumps * (1 - np.maximum(1 - smooth(1.2, 3.5, pd), cl * .7)) - .12 * (1 - smooth(.8, 2.2, pd))
    # raised rim = natural border
    ex = np.maximum(smooth(51, 62, np.abs(x)), (1 - smooth(-103, -95, y)) * (1 - (1 - smooth(5, 12, np.abs(x - 2.5)))))
    h = h + ex * (4.0 + 3.5 * vnoise(x, y, 9, 77))
    # flat landing at the bridge
    land = (1 - smooth(4.5, 8.5, np.abs(x))) * (1 - smooth(4, 10, np.abs(y + 28)))
    h = h * (1 - land) + BANK_Z * land
    # moat
    s = moat_edge(x, y) - hill_dist(x, y)           # > 0 in the moat, metres from the bank
    k = smooth(-1.5, 6.5, s + (vnoise(x, y, 4, 9) - .5) * 1.6 * smooth(4, 7, np.abs(x)))
    bridge_wall = (1 - smooth(3.2, 5.0, np.abs(x)))
    k = np.where(np.abs(x) < 5, k * (1 - bridge_wall) + smooth(-.3, 1.6, -24.6 - y + 2 * (y + 24.6)) * bridge_wall, k)
    return h * (1 - k) + BED_Z * k


def deck_z(d):
    """Bridge deck height at distance d from the gate."""
    t = np.clip(np.asarray(d, float) / BRIDGE_LEN, 0, 1)
    return .45 * np.sin(np.pi * t) + BANK_Z * t
