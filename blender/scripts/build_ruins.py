"""The first castle behind the great circle of ring 4, a ruin seen from the front -> assets/architecture/first_castle.gltf + preview.

blender -b --factory-startup -P blender/scripts/build_ruins.py -- [--no-render]
After concept/locations/heart_night.png: broken wall tops, a round tower with battlements, a gable with tall Gothic windows, some of them empty so
that the sky shines through, a stair turret with half a spire. Front = -Y, the origin lies on the ground in the middle. The left third stays low:
the moon stands there. Nobody can walk up to it, so there is no collision and hardly any back.
"""
import json
import math
import os
import random
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
import lib_geo as G
import lib_arch as A
import lib_render as R
import outside_shape as S
from lib_geo import GB, arch_pts

NAME = "first_castle"
STONE, TRIM = "stone_ext", "stone_trim"
rng = random.Random(44)


class Ruin:
    def __init__(s):
        s.w, s.t, s.gl, s.r = GB("ruin_walls"), GB("ruin_trim"), GB("ruin_glass"), GB("ruin_rubble")
        s.all = (s.w, s.t, s.gl, s.r)

    def push(s, *a, **k):
        for g in s.all:
            g.push(*a, **k)

    def pop(s):
        for g in s.all:
            g.pop()

    # ---------------------------------------------------------------- the broken edge of a wall
    def ragged(s, x0, x1, y0, y1, z, prof, step=(.38, .85), jag=.5, course=.34):
        """Blocks from z up to prof(x), like masonry that fell course by course."""
        x = x0
        last = None
        while x < x1 - .05:
            w = min(rng.uniform(*step), x1 - x)
            if x1 - x - w < .25:
                w = x1 - x
            h = prof(x + w / 2) + rng.uniform(-jag, jag)
            if last is not None and rng.random() < .3:
                h = last
            h = z + max(0.0, round((h - z) / course) * course)
            last = h
            if h > z + .05:
                d = rng.uniform(-.05, .05)
                a, b = y0 + d, y1 + rng.uniform(-.05, .05)
                if h - z > 1.2 and rng.random() < .55:            # the uppermost block has slipped a little or is half gone
                    k = course * rng.randint(1, 2)
                    s.w.box((x, a, z), (x + w, b, h - k), STONE, skip="z")
                    c = rng.uniform(.0, w * .35)
                    s.w.box((x + c * rng.randint(0, 1), a + rng.uniform(-.06, .1), h - k), (x + w - c * rng.randint(0, 1), b - rng.uniform(.0, .3), h), STONE, skip="z")
                else:
                    s.w.box((x, a, z), (x + w, b, h), STONE, skip="z")
            x += w

    def frame(s, w, sill, spring, rise, y, lit, tr=0, broken=False):
        """The stone frame of a lancet and what is left inside: light, tracery or nothing."""
        path = [(w / 2, sill)] + arch_pts(w, spring, rise, 5) + [(-w / 2, sill)]
        if broken:
            path = path[:rng.randint(3, 6)] if rng.random() < .5 else path[-rng.randint(3, 6):]
        A.arch_frame(s.t, path, .24, y, .13, seed=rng.randint(0, 999))
        if not broken:
            s.t.box((-w / 2 - .34, y - .22, sill - .2), (w / 2 + .34, y + .1, sill), TRIM, skip="Y")
        if lit and not broken:
            A.glass(s.gl, w, sill, spring, rise, y + .42, "glass_lit", both=False)
        if tr and not broken:
            A.tracery(s.t, w, sill, spring, rise, y + .25, .14, lights=2, bar=.10, transoms=tr - 1, rose=w > 1.8)

    def wall(s, x0, x1, y, th, z0, bays, prof, jag=.5, plinth=True, strings=()):
        """bays: (centre, width, sill, spring, rise, lit, tracery). Bays whose arch is higher than the wall are broken open."""
        edges = [x0]
        for a, b in zip(bays[:-1], bays[1:]):
            edges.append((a[0] + a[1] / 2 + b[0] - b[1] / 2) / 2)
        edges.append(x1)
        if not bays:
            low = min(prof(x0 + (x1 - x0) * i / 8) for i in range(9)) - jag - .4
            s.w.box((x0, y, z0), (x1, y + th, max(z0 + .5, low)), STONE, skip="z")
            s.ragged(x0, x1, y, y + th, max(z0 + .5, low), prof, jag=jag)
        for (c, w, sill, spring, rise, lit, tr), a, b in zip(bays, edges[:-1], edges[1:]):
            top = spring + rise
            whole = prof(c) > top + .45
            if whole:
                zt = top + .3
                s.w.push((c, 0, 0))
                A.wall_open(s.w, a - c, b - c, z0, zt, y, y + th, arch_pts(w, spring, rise, 5), sill, STONE, off=(c, 0))
                s.w.pop()
                s.ragged(a, b, y, y + th, zt, prof, jag=jag)
            else:                                                     # the arch has come down: two jambs of different height
                s.w.box((a, y, z0), (b, y + th, sill), STONE, skip="z")
                s.ragged(a, c - w / 2, y, y + th, sill, lambda x: min(prof(x) + .6, top), step=(.5, .9), jag=jag)
                s.ragged(c + w / 2, b, y, y + th, sill, lambda x: min(prof(x) - .5, top), step=(.5, .9), jag=jag)
            for q in s.all:
                q.push((c, 0, 0))
            if whole or prof(c) > spring:
                s.frame(w, sill, spring, rise, y, lit, tr, broken=not whole)
            for q in s.all:
                q.pop()
        if plinth:
            s.t.box((x0, y - .16, z0), (x1, y, z0 + .5), TRIM, skip="zY")
        for z, a, b in strings:
            s.t.box((a, y - .12, z), (b, y + .02, z + .2), TRIM, skip="Y")

    def buttress(s, x, y, z0, h, w=.9, d=1.1):
        for k, (dd, hh) in enumerate(((d, h * .45), (d * .7, h * .75), (d * .4, h))):
            s.w.box((x - w / 2, y - dd, z0), (x + w / 2, y, hh), STONE, skip="zY")
            s.t.face([(x - w / 2 - .06, y - dd - .06, hh), (x + w / 2 + .06, y - dd - .06, hh), (x + w / 2 + .06, y - dd * .55, hh + .5), (x - w / 2 - .06, y - dd * .55, hh + .5)], TRIM)

    # ---------------------------------------------------------------- towers
    def tower(s, x, y, r, z0, z1, seg=18, crown=True, wins=(), bite=None, back=True):
        """Round tower. bite = (angle, width, depth): there the upper part has fallen out. wins = (angle, sill, lit, w, h)."""
        s.push((x, y, 0))
        ang = [-math.pi / 2 + 2 * math.pi * (i + .5) / seg for i in range(seg)]
        side = 2 * r * math.tan(math.pi / seg) + .02
        body = z1 - (1.5 if crown else 0)
        for i, a in enumerate(ang):
            d = math.degrees((a + math.pi / 2 + math.pi) % (2 * math.pi) - math.pi)      # 0 = the front
            if abs(d) > 125 and not (back and bite):
                continue
            top = body
            if bite:
                e = abs((d - bite[0] + 180) % 360 - 180)
                top -= bite[2] * max(0.0, 1 - (e / bite[1]) ** 2)
            top += 0 if crown and top >= body else rng.uniform(-.7, .4)
            s.push(rz=a + math.pi / 2)
            win = [w for w in wins if round((w[0] - 180 / seg) / (360 / seg)) == round((d - 180 / seg) / (360 / seg))]
            z = z0
            for (_a, sill, lit, w, h) in sorted(win, key=lambda q: q[1]):
                if sill + h > top - .3:
                    continue
                rise = w * .95
                A.wall_open(s.w, -side / 2, side / 2, z, sill + h + .25, -r, -r + .8, arch_pts(w, sill + h - rise, rise, 4), sill, STONE, ends=False, back=False, top=False, off=(i * side, 0))
                s.frame(w, sill, sill + h - rise, rise, -r, lit)
                z = sill + h + .25
            if top > z:
                s.w.box((-side / 2, -r, z), (side / 2, -r + .8, top), STONE, skip="zxX" if crown and top >= body else "z")
            if crown and top >= body:                                 # corbels, the wider parapet, merlons
                s.t.box((-side * .2, -r - .42, body - .75), (side * .2, -r, body - .05), TRIM, skip="YZ")
                s.t.face([(-side * .2, -r - .42, body - .75), (-side * .2, -r, body - 1.5), (side * .2, -r, body - 1.5), (side * .2, -r - .42, body - .75)], TRIM)
                k = (r + .45) / r
                s.w.box((-side * k / 2, -r - .45, body - .05), (side * k / 2, -r + .15, body + .85), STONE, skip="")
                gone = rng.random() < .22
                if i % 2 == 0 and not gone:
                    hh = rng.choice((.95, .95, .6))
                    s.w.box((-side * k * .48, -r - .47, body + .85), (side * k * .48, -r + .1, body + .85 + hh), STONE, skip="z")
                    if hh > .9:
                        s.t.box((-side * k * .52, -r - .53, body + .85 + hh), (side * k * .52, -r + .16, body + 1.0 + hh), TRIM, skip="")
            s.pop()
        for z in ((z0 + (z1 - z0) * .42), (z0 + (z1 - z0) * .70)):
            if not bite or z < body - bite[2] - .5:
                s.t.lathe([(r - .05, z - .16), (r + .14, z - .04), (r + .14, z + .1), (r - .05, z + .2)], TRIM, seg=seg, phase=ang[0] - math.pi / seg, smooth=False)
        s.t.lathe([(r + .5, z0), (r + .42, z0 + 1.2), (r - .05, z0 + 1.7)], TRIM, seg=seg, phase=ang[0] - math.pi / seg, smooth=False)
        s.pop()

    def turret(s, x, y, r, z0, z1, spire, cut=1.0):
        """Slender stair turret with eight sides; cut < 1 = only a part of the spire still stands."""
        s.push((x, y, 0))
        ph = math.pi / 8 - math.pi / 2
        s.w.lathe([(r * 1.1, z0), (r, z0 + 2), (r, z1)], STONE, seg=8, phase=ph, smooth=False)
        for z in (z0 + (z1 - z0) * .5, z1 - .1):
            s.t.lathe([(r, z - .15), (r + .16, z), (r + .16, z + .15), (r, z + .25)], TRIM, seg=8, phase=ph, smooth=False)
        n = 5
        prof = [(r * .96 * (1 - k / n), z1 + .2 + spire * k / n) for k in range(n + 1)]
        prof = prof[:max(2, int(round(n * cut)) + 1)]
        s.w.lathe(prof, STONE, seg=8, phase=ph, smooth=False, cap_top=cut < 1)
        for k in range(8):                                            # small gables round the foot of the spire
            if rng.random() < .75:
                s.push(rz=k * math.pi / 4)
                s.t.face([(-r * .36, -r * .98, z1 + .2), (r * .36, -r * .98, z1 + .2), (0, -r * .90, z1 + 1.25)], TRIM)
                s.pop()
        ap = r * math.cos(math.pi / 8)
        for k, z in ((0, z1 - 2.4), (1, z1 - 2.4), (-1, z1 - 2.4), (0, z1 - 6.2)):
            s.push(rz=k * math.pi / 4)
            s.t.push((0, 0, 0))
            A.arch_frame(s.t, [(.2, z)] + arch_pts(.4, z + 1.0, .45, 3) + [(-.2, z)], .1, -ap, .08, blocks=False)
            A.glass(s.gl, .4, z, z + 1.0, .45, -ap - .02, "glass_lit" if k == 0 else "black", both=False)
            s.t.pop()
            s.pop()
        s.pop()

    def rubble(s, x0, x1, y, n, size=(.3, .9)):
        for _ in range(n):
            x, yy = rng.uniform(x0, x1), y - abs(rng.gauss(0, 1.1))
            a, b, c = (rng.uniform(*size) for _ in range(3))
            s.r.push((x, yy, rng.uniform(-.1, .15)), rz=rng.uniform(0, 6), rx=rng.uniform(-.5, .5), ry=rng.uniform(-.5, .5))
            s.r.box((-a / 2, -b / 2, -c * .3), (a / 2, b / 2, c * .5), STONE)
            s.r.pop()


def lerp(*pts):
    xs, zs = zip(*pts)
    return lambda x: float(np.interp(x, xs, zs))


def build():
    c = Ruin()
    B = -2.5                                                          # foundations: the ground behind the circle is not level
    # far behind: what is left of the keep, tall and thin, sky through its windows
    c.wall(6.5, 23.0, 7.5, .8, B, [(9.0, 1.7, 8.6, 11.4, 1.7, False, 1), (12.6, 1.7, 8.6, 11.4, 1.7, False, 0), (19.8, 1.7, 8.6, 11.4, 1.7, True, 1)],
           lerp((6.5, 9.5), (8, 14.2), (10.5, 15.2), (14, 13.2), (16, 11), (18, 14.6), (21, 15.6), (23, 10)), jag=.6, plinth=False)
    # left: a stump of a tower and a low wall; the moon stands above it
    c.tower(-24.5, 2.0, 3.5, B, 10.2, seg=14, crown=False, bite=(35, 95, 6.0), wins=((-13, 3.2, True, .8, 2.0), (39, 2.6, True, .7, 1.7), (-39, 5.6, False, .7, 1.7)))
    c.wall(-21.5, -8.0, 2.2, .9, B, [(-18.8, 1.5, 1.4, 3.3, 1.5, False, 0), (-15.2, 1.5, 1.4, 3.3, 1.5, True, 1), (-11.4, 1.5, 1.4, 3.3, 1.5, False, 0)],
           lerp((-21.5, 6.6), (-19, 6.2), (-17, 5.4), (-14, 5.8), (-12.4, 4.6), (-10, 3.2), (-8, 1.6)), jag=.45, strings=((.9, -21.5, -9.5),))
    c.buttress(-17.0, 2.2, B, 4.4)
    c.buttress(-13.3, 2.2, B, 4.0)
    c.wall(-8.0, 2.4, 2.6, .8, B, [], lerp((-8, 1.4), (-5, .6), (-2, 1.6), (0, 2.6), (2.4, 4.4)), jag=.4)
    # the great hall: a gable with three tall windows, two of them still lit from within
    c.wall(2.4, 13.4, 1.2, 1.1, B, [(4.6, 1.25, 1.6, 5.2, 1.5, True, 1), (7.9, 2.3, 1.6, 6.6, 2.4, True, 2), (11.2, 1.25, 1.6, 5.2, 1.5, True, 1)],
           lerp((2.4, 8.0), (4.0, 9.4), (5.6, 11.4), (7.0, 13.6), (7.9, 14.0), (8.6, 12.2), (10.0, 11.0), (11.6, 9.2), (13.4, 7.6)), jag=.45, strings=((1.0, 2.4, 13.4), (9.5, 4.4, 11.0)))
    c.buttress(6.0, 1.2, B, 8.6)
    c.buttress(9.9, 1.2, B, 8.2)
    c.turret(2.3, 1.4, 1.05, B, 11.6, 5.4)
    c.turret(13.6, 1.4, .95, B, 9.6, 4.6, cut=.55)
    # the round tower
    c.tower(18.4, 2.6, 4.3, B, 18.2, seg=18, bite=(78, 34, 3.6),
            wins=((0, 12.4, True, .95, 2.5), (-40, 12.4, True, .95, 2.5), (40, 12.4, True, .95, 2.5), (-20, 7.2, False, .85, 2.2), (20, 7.2, True, .85, 2.2), (0, 2.6, True, 1.1, 2.8), (-60, 6.4, True, .8, 2.0)))
    # right: a church wall with big empty windows, falling away
    c.wall(22.0, 36.0, 3.6, .9, B, [(24.6, 1.9, 2.0, 5.2, 1.9, False, 2), (28.2, 1.9, 2.0, 5.2, 1.9, False, 0), (31.8, 1.9, 2.0, 5.2, 1.9, True, 1)],
           lerp((22, 11.0), (24, 10.0), (26, 8.6), (27.4, 9.4), (28.6, 6.6), (30, 7.6), (32.5, 8.8), (34.4, 5.4), (36, 3.0)), jag=.55, strings=((1.4, 22, 35),))
    for x, h in ((26.4, 7.4), (30.0, 6.2), (33.7, 5.8)):
        c.buttress(x, 3.6, B, h)
    c.turret(36.2, 3.4, 1.2, B, 7.2, 4.0, cut=.35)
    c.rubble(-27, 37, .6, 90)
    c.rubble(-9, 2, 1.8, 24, (.5, 1.3))
    root = G.empty(NAME)
    return [root] + [g.obj(parent=root) for g in c.all]


def look(p, n):
    """Damp and mossy at the foot, pale where the wind reaches, broad stains, soot above nothing."""
    s = S.fbm(p[:, 0] + p[:, 1] * .7, p[:, 2] * 1.4, 6, 41, 3)
    f = S.fbm(p[:, 0] * 1.3, p[:, 2] + p[:, 1], 1.6, 77, 2)
    t = S.smooth(-1.5, 12, p[:, 2])
    k = (.50 + .42 * t) * (.58 + .55 * s) * (.80 + .36 * f)
    g = np.clip((1 - t) * 1.1 + .55 * S.smooth(.5, .9, n[:, 2]), 0, 1) * S.smooth(.42, .62, S.fbm(p[:, 0], p[:, 2] + p[:, 1], 3.2, 51, 2))
    return np.stack([k * (1 - .42 * g), k * (1 - .08 * g), k * (.96 - .48 * g)], 1)


def main():
    _, rend = G.args()
    G.reset()
    G.MATS.update(stone_ext=2.6)
    objs = build()
    bpy.context.view_layer.update()
    al = [objs[0]] + list(objs[0].children_recursive)
    for o in al:
        if o.type == "MESH" and o.name != "ruin_glass":
            G.vcol(o, look)
    G.export(os.path.join(G.ROOT, "assets", "architecture", NAME + ".gltf"), [objs[0]])
    G.show_vcol(al)
    vis = [o for o in al if o.type == "MESH"]
    lo, hi = R.bounds(vis)
    p = os.path.join(G.ROOT, "blender", "kit_stats.json")
    d = json.load(open(p))
    d[NAME] = dict(group="heart", tris=G.tris(al), size=[round(x, 2) for x in hi - lo], nodes=[])
    json.dump(d, open(p, "w"), indent=1)
    print("RUIN tris", d[NAME]["tris"], "size", d[NAME]["size"])
    if rend:
        R.mood("studio")
        R.render(os.path.join(R.PREVIEWS, "kit", NAME + ".png"), vis, res=(1440, 640), az=0, el=4, samples=16)


if __name__ == "__main__":
    main()
