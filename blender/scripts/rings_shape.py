"""Shape of the rings 2 to 4 (Godot coordinates x, z; y up). Pure numpy: ring_terrain.py (Blender), rings_layout.py and rings_population.py use it.

A hero enters at (0, 0) and looks to +z: there are the moon, the landmark and at the far end the arena of the boss. +x is on his left hand.
"""
import numpy as np
from outside_shape import smooth, vnoise, fbm, dist_poly

CELL = 1.25
CHUNK = 28                    # cells


class Ring:
    def __init__(s, id, X, Z, play, path, branches, clear, seed, hills, rim=5.0, stones=.35, water=None, ridge=None, bare=1.0):
        s.id, s.X, s.Z, s.play = id, X, Z, play
        s.path = np.array(path, float)
        s.branches = [np.array(b, float) for b in branches]
        s.clear, s.seed, s.hills, s.rim, s.stones, s.water, s.ridge, s.bare = clear, seed, hills, rim, stones, water, ridge, bare

    def path_dist(s, x, z):
        d = dist_poly(x, z, s.path)
        for b in s.branches:
            d = np.minimum(d, dist_poly(x, z, b) + .4)
        return d

    def clear_mask(s, x, z, grow=0.0):
        m = 0
        for cx, cz, r, _ in s.clear:
            m = np.maximum(m, 1 - smooth(r * .75 + grow, r + 3 + grow, np.hypot(np.asarray(x, float) - cx, np.asarray(z, float) - cz)))
        return m

    def edge(s, x, z):
        """Metres inside the play rectangle (negative outside)."""
        x0, x1, z0, z1 = s.play
        return np.minimum(np.minimum(np.asarray(x, float) - x0, x1 - np.asarray(x, float)), np.minimum(np.asarray(z, float) - z0, z1 - np.asarray(z, float)))

    def ground(s, x, z):
        x, z = np.asarray(x, float), np.asarray(z, float)
        pd, cl = s.path_dist(x, z), s.clear_mask(x, z)
        if s.water is not None:
            return s._swamp(x, z, pd, cl)
        flat = np.maximum((1 - smooth(2.2, 8.5, pd)) * .93, cl * .94)
        h = (fbm(x, z, 26, s.seed, 3) - .40) * s.hills * (1 - flat)
        h = h + (fbm(x, z, 6, s.seed + 20, 2) - .5) * .9 * (1 - np.maximum(1 - smooth(1.3, 4, pd), cl * .85)) - .10 * (1 - smooth(.8, 2.2, pd))
        if s.ridge:                                 # a bank before the arena with one gap
            rz, gx, w = s.ridge
            h = h + 3.2 * (1 - smooth(1.5, 5.5, np.abs(z - rz + (vnoise(x, z, 9, s.seed + 50) - .5) * 3))) * smooth(w, w + 3.5, np.abs(x - gx))
        out = 1 - smooth(-1.0, 7.5, s.edge(x, z))
        out = out * smooth(3.0, 8.0, np.hypot(x, np.minimum(z, 2)))                      # the way in stays low
        return h + out * (s.rim + 3.0 * vnoise(x, z, 8, s.seed + 40))

    def _swamp(s, x, z, pd, cl):
        """Water stands at s.water. Ground under -0.25 is mire and slows, under -1.0 it swallows."""
        n = fbm(x, z, 13, s.seed, 3)
        deep = smooth(.50, .60, fbm(x, z, 22, s.seed + 9, 2)) * smooth(5.0, 8.0, pd)
        h = -.52 - 1.35 * deep + (fbm(x, z, 5, s.seed + 20, 2) - .5) * .25
        isle = smooth(.56, .66, n) * smooth(3.0, 6.0, pd)
        h = h * (1 - isle) + (.30 + .7 * (n - .6) * 4) * isle
        h = h * (1 - cl) + (.28 + (fbm(x, z, 6, s.seed + 3, 2) - .5) * .25) * cl
        d = np.hypot(np.asarray(x, float) - s.pool[0], np.asarray(z, float) - s.pool[1])      # the pool of the boss: water to the ankles, deep all around
        k = smooth(s.pool[2] + 1.0, s.pool[2] + 3.0, d) * (1 - smooth(s.pool[2] + 6.0, s.pool[2] + 9.0, d))
        h = h * (1 - k) - 1.6 * k
        k = 1 - smooth(s.pool[2] - .5, s.pool[2] + 1.8, d)
        h = h * (1 - k) + (-.17 + (fbm(x, z, 3.5, s.seed + 7, 2) - .5) * .14) * k
        for P, w, hh in s.dry:                      # causeways and firm paths
            k = 1 - smooth(w, w + 2.2, dist_poly(x, z, P))
            h = h * (1 - k) + (hh + (fbm(x, z, 4, s.seed + 5, 2) - .5) * .12) * k
        out = 1 - smooth(-1.0, 8.0, s.edge(x, z))
        return h + out * (s.rim + 2.5 * vnoise(x, z, 8, s.seed + 40))

    def splat(s, x, z, h, ny):
        """R dirt, G needles and leaves, B stones; the rest is moss."""
        n = fbm(x, z, 5, s.seed + 61, 3)
        pd = s.path_dist(x, z)
        path = 1 - smooth(1.0, 2.7, pd + (n - .5) * 2.2)
        path = np.maximum(path, s.clear_mask(x, z, -2) * smooth(.42, .60, fbm(x, z, 6, s.seed + 71, 2)) * .85)
        litter = smooth(.42, .64, fbm(x, z, 9, s.seed + 81, 3))
        rock = (1 - smooth(.66, .84, ny)) * s.bare * smooth(.35, .6, fbm(x, z, 7, s.seed + 33, 2) + .5 * s.bare - .2)
        litter = np.maximum(litter, (1 - smooth(.70, .90, ny)) * .8)
        slabs = (1 - smooth(.9, 1.9, pd + (n - .5) * 1.8)) * smooth(.30, .52, vnoise(x, z, 5, s.seed + 91) + s.stones - .2)
        rock = np.maximum(rock, slabs)
        for cx, cz, r, name in s.clear:
            if name in ("arena", "circle"):
                rock = np.maximum(rock, (1 - smooth(r * .35, r * .8, np.hypot(x - cx, z - cz) + (n - .5) * 5)) * (.55 + .45 * s.stones))
        if s.water is not None:
            mud = 1 - smooth(-.35, .12, h + (n - .5) * .3)
            path = np.maximum(path, mud)
            rock = rock * (1 - mud)
        path = path * (1 - rock)
        return np.stack([path, np.clip(litter, 0, 1) * (1 - rock) * (1 - path), rock], -1)


# ---------------------------------------------------------------- 2, the thicket
R2 = Ring("ring2", (-55, 55), (-15, 137.5), (-45, 45, -4, 128),
          path=[(0, -12), (0, 0), (1.5, 9), (1.0, 18), (-2.0, 27), (-1.5, 37), (1, 47), (0, 56), (4, 68), (0, 78), (-2, 87), (0, 96), (0, 110)],
          branches=[[(1, 18), (7, 22), (12, 26)],                                                                  # to the hut
                    [(-2, 27), (-14, 31), (-27, 40), (-34, 52), (-31, 66), (-20, 78), (-2, 87)],                  # west: owls, then the stag
                    [(0, 56), (14, 53), (28, 56), (35, 68), (26, 80), (12, 86), (-2, 87)],                        # east: lynxes
                    [(7, 22), (14, 21.5), (19, 27), (24, 33), (34, 42), (28, 56)]],                                                     # behind the hut: the short way burnt free
          clear=[(0, 1, 6, "entry"), (13.5, 27, 5.5, "hut"), (0, 56, 9, "glade"), (-33, 52, 9, "owl"), (-29, 69, 8, "stag"), (31, 60, 9, "lynx"), (35, 41, 5, "secret"),
                 (-2, 87, 6, "cross"), (0, 111, 14, "arena")], seed=211, hills=7.0, stones=.45, ridge=(95.5, 0, 3.0), bare=.10)

# ---------------------------------------------------------------- 3, the swamp
R3 = Ring("ring3", (-60, 60), (-15, 137.5), (-50, 50, -4, 128),
          path=[(0, -12), (0, 0), (0, 8), (0, 26), (-6, 36), (-6, 47), (4, 58), (4, 76), (-2, 88), (0, 98), (0, 111)],
          branches=[[(-6, 36), (-22, 38), (-34, 48), (-34, 64), (-20, 76), (-2, 88)],
                    [(4, 58), (20, 58), (34, 64), (32, 80), (16, 88), (-2, 88)],
                    [(0, 26), (18, 28), (32, 38), (20, 58)]],
          clear=[(0, 0, 7, "entry"), (-5, 51, 6, "village"), (-34, 56, 8, "west"), (34, 70, 8, "east"), (31, 37, 5, "secret"), (-2, 88, 6, "cross")],
          seed=317, hills=1.0, rim=4.0, stones=.1, water=-.05)
R3.pool = (0, 111, 12.5)
R3.dry = [([(0, -14), (0, 8.2)], 2.6, .24), ([(-.6, 25.6), (1.6, 26.6)], 2.2, .24), ([(-6, 45.8), (-5, 52), (4, 58), (4, 63)], 2.0, .24), ([(4, 76.8), (-2, 88), (0, 99.5)], 2.0, .24),
          ([(-21.5, 38), (-34, 48), (-34, 64), (-20, 76), (-2, 88)], 1.7, .22),                       # west: a dam
          ([(4, 58), (20, 58), (32, 63)], 1.7, .22), ([(33, 74), (32, 80), (16, 88), (-2, 88)], 1.7, .22),   # east: a dam with a ford in it
          ([(17, 28), (31, 37), (30, 43)], 1.8, .24), ([(22, 54), (20, 58)], 1.7, .22),                       # the hidden island and its ford
          ([(0, 122.5), (0, 140)], 2.2, .24),
          ([(-10.6, 22.4), (-9.4, 21.6)], 1.3, .06), ([(20, 63.4), (21, 64.4)], 1.2, .06)]                     # the mossy seats of the toads

# ---------------------------------------------------------------- 4, the Heart
R4 = Ring("ring4", (-50, 50), (-15, 122.5), (-41, 41, -4, 114),
          path=[(0, -12), (0, 0), (1, 10), (-2, 22), (0, 34), (0, 46), (0, 60), (-2, 74), (0, 86), (0, 98)],
          branches=[[(-2, 22), (-16, 26), (-27, 36), (-27, 52), (-14, 60), (0, 60)],
                    [(-2, 22), (14, 24), (27, 33), (29, 50), (15, 60), (0, 60)],
                    [(-27, 52), (-30, 66), (-20, 78), (-2, 74)]],
          clear=[(0, 0, 6, "entry"), (0, 41, 13, "circle"), (-28, 44, 8, "graves"), (28, 42, 8, "ruins"), (-29, 67, 5, "secret"), (0, 62, 5, "steps"), (0, 98, 13, "arena")],
          seed=433, hills=5.0, rim=5.0, stones=.8, ridge=(83, 0, 3.0))

RINGS = {r.id: r for r in (R2, R3, R4)}
