"""Castle seen from the forest, main gate, bridge, rock hill -> assets/architecture/*.gltf + previews.

blender -b --factory-startup -P blender/scripts/build_exterior.py -- [--only castle_facade,castle_gate,bridge,castle_hill] [--no-render]
All pieces share the origin of the `outside` level: the threshold of the gate, deck level z = 0 (place them at 0,0,0).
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
from lib_geo import GB, arch_pts, round_pts

OUT = os.path.join(G.ROOT, "assets", "architecture")
PREV = os.path.join(R.PREVIEWS, "exterior")
STONE = "stone_ext"
GATE = (5.4, 4.3, 3.2)       # width, spring height, rise of the main gate arch
rng = random.Random(7)


class Castle:
    """Separate meshes so the game can switch windows and cull: walls, trims+roofs, lit and dark glass."""

    def __init__(self):
        self.w = GB("castle_walls")
        self.r = GB("castle_roofs")
        self.t = GB("castle_trim")
        self.gl = GB("castle_windows_lit")
        self.gd = GB("castle_windows_dark")
        self.all = (self.w, self.r, self.t, self.gl, self.gd)

    def push(self, *a, **k):
        for g in self.all:
            g.push(*a, **k)

    def pop(self):
        for g in self.all:
            g.pop()

    def window(self, x, y, z, w=.9, h=2.2, lit=None, frame=.17):
        """Lancet window on a wall facing -Y at plane y; z = sill."""
        lit = rng.random() < .68 if lit is None else lit
        rise = w * .85
        g = self.gl if lit else self.gd
        for q in (g, self.t):
            q.push((x, 0, 0))
        A.glass(g, w, z, z + h - rise, rise, y - .03, "glass_lit" if lit else "glass_dark", both=False)
        A.arch_frame(self.t, [(w / 2, z)] + arch_pts(w, z + h - rise, rise, 3) + [(-w / 2, z)], frame, y, .14, blocks=False)
        self.t.box((-w / 2 - frame - .05, y - .2, z - .16), (w / 2 + frame + .05, y, z), "stone_trim", skip="Y")
        if w > .7:
            self.t.box((-.035, y - .07, z), (.035, y - .03, z + h - .1), "stone_trim", skip="YzZ")
        for q in (g, self.t):
            q.pop()

    def finial(self, x, y, z, h=1.6):
        self.r.push((x, y, z))
        self.r.lathe([(.07, -.2), (.05, h * .4), (.16, h * .5), (.05, h * .6), (0, h)], "iron", seg=5)
        self.r.pop()

    def tower(self, x, y, z0, z1, r, roof, seg=8, levels=None, faces=(-2, -1, 0, 1, 2), ww=.85, wh=2.1, crown=True, pins=False, rz=0.0,
              skirt=True):
        """Polygonal tower with a corbelled crown and a pointed slate roof."""
        self.push((x, y, 0), rz=rz)
        ph = math.pi / seg - math.pi / 2 + (0 if seg % 2 == 0 else 0)
        cr = r + (.32 if crown else 0)
        prof = [(r * 1.12, z0), (r * 1.06, z0 + 3.5), (r, z0 + 3.9)] if skirt else [(r, z0)]
        prof += [(r, z1 - 2.0), (cr, z1 - 1.35), (cr, z1)]
        self.w.lathe(prof, STONE, seg=seg, phase=ph, smooth=seg > 10)
        for zz, rr in ((z1 - .22, cr + .12), (z1 - 1.5, r + .24), (z0 + (z1 - z0) * .55, r + .12)):
            self.t.lathe([(rr - .12, zz - .16), (rr, zz - .05), (rr, zz + .1), (rr - .14, zz + .18)], "stone_trim", seg=seg, phase=ph, smooth=False)
        if roof:
            e = cr + .38
            self.r.lathe([(e, z1 - .12), (e * .80, z1 + roof * .16), (e * .46, z1 + roof * .5), (0, z1 + roof)], "roof_slate", seg=seg, phase=ph,
                         smooth=False)
            self.r.lathe([(cr - .1, z1 - .1), (e, z1 - .12)], "wood_dark", seg=seg, phase=ph, smooth=False)
            self.finial(0, 0, z1 + roof - .15, max(1.2, roof * .16))
            if pins:
                for k in range(4):
                    a = math.pi / 4 + k * math.pi / 2
                    self.push((cr * 1.0 * math.cos(a), cr * 1.0 * math.sin(a), z1 - 1.6))
                    self.w.lathe([(.12, -.5), (.34, 0), (.34, 2.0)], STONE, seg=6)
                    self.r.lathe([(.46, 1.95), (0, 4.0)], "roof_slate", seg=6, smooth=False)
                    self.finial(0, 0, 3.9, .7)
                    self.pop()
        ap = r * math.cos(math.pi / seg)
        if levels is None:
            levels = [z1 - 4.6 - k * 5.4 for k in range(8) if z1 - 4.6 - k * 5.4 > max(z0 + 4, 9.5)]
        for i, z in enumerate(levels):
            for k in faces:
                if (k + i) % 2 and len(faces) > 1:
                    continue
                self.push(rz=2 * math.pi * k / seg)
                self.window(0, -ap, z, min(ww, ap * .62), wh)
                self.pop()
        self.pop()

    def gable_hall(self, x0, x1, y0, y1, z0, z1, rh, along="x", dormers=0, win=2, wz=None, lit=None):
        """Block with a steep slate roof. Ridge along x: long side faces the viewer; along y: gable faces the viewer."""
        w = self.w
        w.box((x0, y0, z0), (x1, y1, z1), STONE, skip="zZ")
        self.t.box((x0 - .18, y0 - .18, z1 - .35), (x1 + .18, y1 + .18, z1), "stone_trim", skip="z")
        o = .55
        if along == "y":
            xm = (x0 + x1) / 2
            for y, f in ((y0, False), (y1, True)):
                p = [(x0, y, z1), (x1, y, z1), (xm, y, z1 + rh)]
                w.face(p[::-1] if f else p, STONE)
            k = o * rh / (xm - x0)
            L, Rr = [(x0 - o, y1 + .3, z1 - k), (x0 - o, y0 - .3, z1 - k), (xm, y0 - .3, z1 + rh + .05), (xm, y1 + .3, z1 + rh + .05)], \
                [(x1 + o, y0 - .3, z1 - k), (x1 + o, y1 + .3, z1 - k), (xm, y1 + .3, z1 + rh + .05), (xm, y0 - .3, z1 + rh + .05)]
            self.r.face(L, "roof_slate")
            self.r.face(Rr, "roof_slate")
            sl = math.hypot(rh, xm - x0)
            for s in (-1, 1):           # coping on the gable
                e = xm + s * (xm - x0 + .25)
                A.sweep_rect(self.t, [(e, y0 - .1, z1 - .2), (xm, y0 - .1, z1 + rh + .25)], .5, .35, "stone_trim")
            self.finial(xm, y0 - .1, z1 + rh + .45, 1.8)
            n = win
            for i in range(n):
                self.window(x0 + (x1 - x0) * (i + .5) / n, y0, (wz or z1 - 4.2), 1.15, 3.0, lit)
            self.window(xm, y0, z1 + rh * .18, min(1.3, (x1 - x0) * .2), rh * .34, True)
        else:
            ym = (y0 + y1) / 2
            for x, f in ((x1, False), (x0, True)):
                p = [(x, y0, z1), (x, y1, z1), (x, ym, z1 + rh)]
                w.face(p[::-1] if f else p, STONE)
            k = o * rh / (ym - y0)
            self.r.face([(x0 - .3, y0 - o, z1 - k), (x1 + .3, y0 - o, z1 - k), (x1 + .3, ym, z1 + rh), (x0 - .3, ym, z1 + rh)], "roof_slate")
            self.r.face([(x1 + .3, y1 + o, z1 - k), (x0 - .3, y1 + o, z1 - k), (x0 - .3, ym, z1 + rh), (x1 + .3, ym, z1 + rh)], "roof_slate")
            self.r.box((x0 - .3, ym - .14, z1 + rh - .15), (x1 + .3, ym + .14, z1 + rh + .15), "iron", skip="z")
            self.finial(x0 + .2, ym, z1 + rh, 1.6)
            self.finial(x1 - .2, ym, z1 + rh, 1.6)
            for i in range(win):
                self.window(x0 + (x1 - x0) * (i + .5) / win, y0, (wz or z1 - 4.2), 1.1, 2.9, lit)
            for i in range(dormers):
                dx = x0 + (x1 - x0) * (i + .5) / dormers
                zb = z1 + rh * .22
                yb = y0 + (ym - y0) * .22 - .35
                dw, dh = .75, 1.5
                self.push((dx, 0, 0))
                yd = yb + 2.6
                self.w.face([(-dw, yb, zb - .8), (dw, yb, zb - .8), (dw, yb, zb + dh), (0, yb, zb + dh + 1.3), (-dw, yb, zb + dh)], STONE)
                self.w.face([(-dw, yd, zb - .8), (-dw, yb, zb - .8), (-dw, yb, zb + dh), (-dw, yd, zb + dh)], STONE)
                self.w.face([(dw, yb, zb - .8), (dw, yd, zb - .8), (dw, yd, zb + dh), (dw, yb, zb + dh)], STONE)
                self.r.face([(-dw - .2, yd, zb + dh - .3), (-dw - .2, yb - .2, zb + dh - .3), (0, yb - .2, zb + dh + 1.45), (0, yd, zb + dh + 1.45)], "roof_slate")
                self.r.face([(dw + .2, yb - .2, zb + dh - .3), (dw + .2, yd, zb + dh - .3), (0, yd, zb + dh + 1.45), (0, yb - .2, zb + dh + 1.45)], "roof_slate")
                self.window(0, yb, zb - .1, .7, 1.6, True, .1)
                self.finial(0, yb, zb + dh + 1.4, .9)
                self.pop()

    def curtain(self, a, b, z0, z1, t=1.4, slits=True):
        """Straight crenellated wall between two corners; the outside is on the right-hand side of a -> b."""
        ax, ay = a
        bx, by = b
        L = math.hypot(bx - ax, by - ay)
        self.push((ax, ay, 0), rz=math.atan2(by - ay, bx - ax))
        self.w.box((0, 0, z0), (L, t, z1), STONE, skip="zxX", top="floor_flag")
        self.w.face([(0, -.55, z0), (L, -.55, z0), (L, 0, z0 + 3), (0, 0, z0 + 3)], STONE)
        self.t.box((0, -.2, z1 - .55), (L, 0, z1 - .3), "stone_trim", skip="YxX")
        n = int(L / .9)
        for i in range(n):          # machicolation corbels
            x = L * (i + .5) / n
            self.t.box((x - .13, -.32, z1 - .95), (x + .13, 0, z1 - .3), "stone_trim", skip="YZ")
        self.w.box((0, -.36, z1 - .3), (L, .12, z1 + .35), STONE, skip="xX")
        A.crenels(self.w, (0, -.12, z1 + .35), (L, -.12, z1 + .35), STONE, .95, .75, .85, .46)
        if slits:
            for i in range(int(L / 4.5)):
                self.window(L * (i + .5) / max(1, int(L / 4.5)), 0, z1 - 4.2, .38, 1.5, rng.random() < .25, .12)
        for i in range(int(L / 7)):     # buttresses
            x = L * (i + 1) / (int(L / 7) + 1)
            self.w.box((x - .5, -.9, z0), (x + .5, 0, z1 - 3.4), STONE, skip="zYZ")
            self.t.face([(x - .5, -.9, z1 - 3.4), (x + .5, -.9, z1 - 3.4), (x + .5, 0, z1 - 2.2), (x - .5, 0, z1 - 2.2)], "stone_trim")
            self.w.face([(x - .5, 0, z1 - 3.4), (x - .5, -.9, z1 - 3.4), (x - .5, 0, z1 - 2.2)], STONE)
            self.w.face([(x + .5, -.9, z1 - 3.4), (x + .5, 0, z1 - 3.4), (x + .5, 0, z1 - 2.2)], STONE)
        self.pop()

    def fly_bridge(self, a, b, z, w=1.6):
        """Arched walkway between two towers."""
        ax, ay = a
        bx, by = b
        L = math.hypot(bx - ax, by - ay)
        self.push((ax, ay, 0), rz=math.atan2(by - ay, bx - ax))
        g = self.w
        g.push((L / 2, 0, 0))
        A.wall_open(g, -L / 2, L / 2, z - L * .42, z, -w / 2, w / 2, round_pts(L * .82, z - L * .42, 8, rise=L * .33), z - L * .42, STONE, ends=False)
        g.pop()
        A.crenels(g, (0, -w / 2 + .15, z), (L, -w / 2 + .15, z), STONE, .6, .45, .6, .3)
        self.pop()

    def finish(self):
        root = G.empty("castle_facade")
        return root, [g.obj(parent=root) for g in self.all]


def castle_facade():
    c = Castle()
    # curtain wall and corner towers
    W = S.WALL
    for i, (a, b) in enumerate(zip(W, W[1:] + W[:1])):
        if a == (-9, 3):
            continue            # the gatehouse stands here
        back = i >= 8
        c.curtain(a, b, -3, 9.5 if not back else 8.5, slits=not back)
    c.tower(-38, 17, -4, 15.5, 2.5, 8.5, faces=(-1, 0, 1))
    c.tower(-19, 5.5, -4, 14.5, 1.9, 7.5, faces=(0,))
    c.tower(20, 5.5, -4, 14.5, 1.9, 7.5, faces=(0,))
    c.tower(32, 9, -4, 17.5, 2.2, 8.5, faces=(0, 1))
    c.tower(41, 18, -4, 15.5, 2.6, 9.5, faces=(-1, 0, 1))
    c.tower(-38, 34, -4, 13, 2.2, 7, faces=())
    c.tower(41, 34, -4, 13, 2.2, 7, faces=())
    # squat corner house on the left with a hipped roof (as in the art)
    c.push((-30, 9.8, 0), rz=math.radians(-28))
    c.w.box((-3, -3, -4), (3, 3, 13.5), STONE, skip="zZ")
    c.t.box((-3.25, -3.25, 13.1), (3.25, 3.25, 13.5), "stone_trim")
    c.t.box((-3.15, -3.15, 8), (3.15, 3.15, 8.3), "stone_trim")
    for x in (-1.4, 1.4):
        c.window(x, -3, 9.6, .95, 2.2, True)
    c.push(rz=-math.pi / 2)
    c.window(0, -3, 9.6, .95, 2.2, True)
    c.pop()
    e = 3.6
    for k in range(4):
        c.push(rz=k * math.pi / 2)
        c.r.face([(-e, -e, 13.3), (e, -e, 13.3), (.7, 0, 20.5), (-.7, 0, 20.5)] if k % 2 == 0 else [(-e, -e, 13.3), (e, -e, 13.3), (0, -.7, 20.5)], "roof_slate")
        c.push((-3.0, -3.0, 0))
        c.w.lathe([(.15, 11.2), (.55, 12.2), (.55, 15)], STONE, seg=6)
        c.r.lathe([(.75, 14.9), (0, 18)], "roof_slate", seg=6, smooth=False)
        c.finial(0, 0, 17.9, 1)
        c.pop()
        c.pop()
    c.finial(-.6, 0, 20.4, 1.6)
    c.finial(.6, 0, 20.4, 1.6)
    c.pop()

    # ---- gatehouse: a real opening 5.4 m wide, 7.5 m high, the leaves are castle_gate.gltf
    ow, sp, ri = GATE
    pts, big = arch_pts(ow, sp, ri, 10), arch_pts(ow + 1.0, sp, ri + .55, 10)
    H = 13.2
    A.wall_open(c.w, -7, 7, -5, H, .0, .7, [(p[0], p[1]) for p in big], 0, STONE, back=False, ends=False, top=False)
    A.wall_open(c.w, -7, 7, -5, H, .7, 1.8, pts, 0, STONE, back=False, ends=False, top=False)
    A.arch_frame(c.t, [(ow / 2 + .5, 0)] + big + [(-ow / 2 - .5, 0)], .6, 0, .26, seed=21)
    A.arch_frame(c.t, [(ow / 2, 0)] + pts + [(-ow / 2, 0)], .5, .7, .18, seed=22)
    for s in (-1, 1):
        for d, y in ((.35, .35), (.85, -.12)):
            c.t.push((s * (ow / 2 + d + .12), y, 0))
            c.t.lathe([(.2, 0), (.2, .3), (.13, .4), (.13, sp - .3), (.22, sp - .05)], "stone_trim", seg=8)
            c.t.pop()
    c.t.box((-.32, -.42, sp + ri + .5), (.32, 0, sp + ri + 1.5), "stone_trim", skip="Y")     # keystone shield
    c.w.box((-7, 1.8, 0), (-ow / 2 - 1.2, 9, H), STONE, skip="zZyY")
    c.w.box((ow / 2 + 1.2, 1.8, 0), (7, 9, H), STONE, skip="zZyY")
    c.w.face([(-7, 0, H), (7, 0, H), (7, 9, H), (-7, 9, H)], "floor_flag")
    c.t.box((-7, -.28, H - 1.2), (7, 0, H - .9), "stone_trim", skip="YxX")
    for i in range(15):
        x = -6.6 + 13.2 * i / 14
        c.t.box((x - .15, -.42, H - .95), (x + .15, 0, H - .15), "stone_trim", skip="YZ")
    c.w.box((-7, -.46, H - .15), (7, .1, H + .5), STONE, skip="xX")
    A.crenels(c.w, (-6.9, -.2, H + .5), (6.9, -.2, H + .5), STONE, 1.0, .75, .9, .5)
    for x in (-4.5, 4.5):
        c.window(x, 0, 9.6, .7, 1.6, True)
    # gate passage: floor, warm end wall (the hall is another level)
    c.w.face([(-3.4, 1.8, 0), (3.4, 1.8, 0), (3.4, 5.5, 0), (-3.4, 5.5, 0)], "cobble")
    for x, f in ((-3.4, False), (3.4, True)):
        q = [(x, 1.8, 0), (x, 5.5, 0), (x, 5.5, 8), (x, 1.8, 8)]
        c.w.face(q[::-1] if f else q, "stone_wall")
    c.w.face([(-3.4, 5.5, 0), (3.4, 5.5, 0), (3.4, 5.5, 8), (-3.4, 5.5, 8)], "stone_wall")
    c.w.face([(-3.4, 5.5, 8), (3.4, 5.5, 8), (3.4, 1.8, 8), (-3.4, 1.8, 8)], "stone_wall")
    c.w.face([(-ow / 2, -1.2, 0), (ow / 2, -1.2, 0), (ow / 2, 1.8, 0), (-ow / 2, 1.8, 0)], "cobble")
    # gate towers
    for s in (-1, 1):
        c.tower(s * 7.6, 1.2, -5, 15.5, 2.0, 0, faces=(0,), levels=[8.6, 3.2], ww=.6, wh=1.7)
        c.push((s * 7.6, 1.2, 15.5))
        for k in range(8):
            c.push(rz=2 * math.pi * k / 8)
            c.w.box((-.45, -2.32, 0), (.45, -1.9, .95), STONE, skip="z")
            c.t.box((-.5, -2.37, .95), (.5, -1.85, 1.06), "stone_trim", skip="z")
            c.pop()
        c.pop()
    c.tower(-4.7, 7, H, 19, 1.0, 5.5, seg=6, faces=(0,), levels=[15.6], ww=.5, wh=1.5, skirt=False)
    c.tower(4.7, 7, H, 19, 1.0, 5.5, seg=6, faces=(0,), levels=[15.6], ww=.5, wh=1.5, skirt=False)
    c.gable_hall(-6.2, 6.2, 5.5, 15, H - 1, 15.5, 11, "x", dormers=3, win=4, wz=12.9, lit=True)

    # ---- keep behind: three stepped halls
    c.gable_hall(-11, -3, 15, 30, 0, 24, 9.5, "y", win=2, wz=18.5)
    c.gable_hall(-3, 14, 17, 31, 0, 21.5, 11, "x", dormers=3, win=5, wz=16.8)
    c.gable_hall(13, 27, 14, 24, 0, 13.5, 8.5, "x", dormers=2, win=4, wz=9.6)
    c.gable_hall(-26, -11, 13, 24, 0, 14.5, 8.0, "x", dormers=2, win=4, wz=10.4)
    # towers, left to right
    c.tower(-24, 12, -2, 22, 1.9, 10.5, faces=(-1, 0, 1))
    c.tower(-13, 13.5, -2, 29, 2.3, 11, pins=True)
    c.tower(-8.6, 17, 10, 36, 1.8, 11, pins=True, faces=(-1, 0, 1))
    c.tower(-1.5, 24, 10, 45, 2.9, 15, pins=True)
    c.tower(5.5, 21, 14, 31, 1.4, 8.5, seg=6, faces=(0,))
    c.tower(10, 14, -2, 32, 2.3, 14, pins=True)
    c.tower(15.5, 18, 5, 27, 1.5, 9, seg=6, faces=(-1, 0, 1))
    c.tower(32.5, 19, -2, 28, 2.0, 10.5, pins=True, faces=(-1, 0, 1))
    c.tower(37, 27, -2, 23, 1.8, 9, faces=(-1, 0))
    # ---- observatory
    ox, oy, r, zt = 24, 20, 4.6, 38
    c.tower(ox, oy, -2, zt, r, 0, seg=16, levels=[31.5, 24, 16.5], faces=(-3, -2, -1, 0, 1, 2, 3), ww=1.25, wh=3.4)
    c.push((ox, oy, zt))
    c.t.lathe([(r + .3, -1.3), (r + .95, -.5), (r + .95, 0), (r + .2, 0)], "stone_trim", seg=20, smooth=False)
    for k in range(20):
        c.push(rz=2 * math.pi * k / 20)
        c.w.box((-.42, -r - .92, 0), (.42, -r - .6, .8), STONE, skip="z")
        c.pop()
    c.w.lathe([(r - .7, 0), (r - .7, 1.7)], STONE, seg=20)
    c.t.lathe([(r - .55, 1.6), (r - .45, 1.75), (r - .45, 1.95), (r - .7, 2.0)], "brass", seg=20)
    dr = r - .7
    c.r.lathe([(dr * math.cos(a), 1.95 + dr * math.sin(a)) for a in [math.pi / 2 * k / 8 for k in range(8)]] + [(0, 1.95 + dr)], "brass", seg=20)
    for k in range(10):
        a = 2 * math.pi * k / 10
        rr = dr + .03
        A.sweep_rect(c.t, [(rr * math.cos(b) * math.cos(a), rr * math.cos(b) * math.sin(a), 1.95 + rr * math.sin(b)) for b in
                           [math.pi / 2 * j / 6 for j in range(6)]], .14, .1, "iron", caps=False)
    # slit with warm light and the telescope, aimed up to the right
    c.push(rz=math.radians(40))
    n = 6
    for j in range(n):
        b0, b1 = math.pi / 2 * (.12 + .8 * j / n), math.pi / 2 * (.12 + .8 * (j + 1) / n)
        rr = dr + .09
        w = .75
        c.gl.face([(-w, -rr * math.cos(b0), 1.95 + rr * math.sin(b0)), (w, -rr * math.cos(b0), 1.95 + rr * math.sin(b0)),
                   (w, -rr * math.cos(b1), 1.95 + rr * math.sin(b1)), (-w, -rr * math.cos(b1), 1.95 + rr * math.sin(b1))], "glass_lit",
                  uvs=[(0, j / n), (1, j / n), (1, (j + 1) / n), (0, (j + 1) / n)])
    d = np.array([0, -math.cos(math.radians(38)), math.sin(math.radians(38))])
    P = [tuple(np.array([0, 0, 3.6]) + d * k) for k in (2.0, 5.2, 5.25, 7.9, 7.95, 8.5)]
    c.t.tube(P, [.62, .62, .5, .5, .66, .66], "brass", seg=12)
    c.t.tube([P[1], tuple(np.array(P[1]) + d * .3)], [.72, .72], "iron", seg=12)
    c.pop()
    c.pop()
    c.fly_bridge((26.5, 14.2), (32.5, 17.5), 21.5)
    c.fly_bridge((34.4, 20), (39.8, 18.6), 14.2)
    root, obs = c.finish()
    # walk-stoppers: the front only
    for i, (a, b) in enumerate((((-30, 9), (-19, 5.5)), ((-19, 5.5), (-7, 1)), ((7, 1), (20, 5.5)), ((20, 5.5), (32, 9)))):
        g = GB("w")
        L = math.dist(a, b)
        g.push((*a, 0), rz=math.atan2(b[1] - a[1], b[0] - a[0]))
        g.box((0, 0, -4), (L, 1.4, 10), "black")
        g.pop()
        G._col(g, "castle_wall_%d" % i, root)
    for s, nm in ((-1, "l"), (1, "r")):
        a, b = sorted((s * 2.7, s * 9.6))
        G.col_box("gatehouse_" + nm, (a, -.6, -4), (b, 9, 12), parent=root)
    G.col_box("gatehouse_floor", (-3.4, -1.2, -.5), (3.4, 5.5, 0), parent=root)
    G.col_box("gatehouse_back", (-3.4, 5.5, 0), (3.4, 6, 7), parent=root)
    G.col_box("gatehouse_top", (-2.7, 0, 6.6), (2.7, 1.8, 10), parent=root)
    G.lamp("gate_glow", (0, 3.6, 3.2), 170, (1, .58, .24), 14, True, 0, root)
    G.lamp("facade_warm", (0, -4, 9), 60, (1, .6, .3), 14, True, 0, root)
    G.lamp("observatory", (ox + 3, oy - 7, zt + 4), 90, G.WARM, 12, True, 0, root)
    for s, nm in ((-1, "L"), (1, "R")):
        G.empty("MARK_banner_" + nm, (s * 5.0, -.62, 9.0), 0, root)
        G.empty("MARK_torch_" + nm, (s * 4.25, -.30, 2.9), 0, root)
        G.empty("MARK_gargoyle_" + nm, (s * 7.6, -.4, 16.5), 0, root)
    return [root]


def castle_gate():
    """INT_gate: double plank leaves 5.4 m wide in the gatehouse arch; hinge pivots, closed at rotation 0."""
    root = G.empty("INT_gate")
    import build_castle_kit as K
    K.gate_parts(root, *GATE, 1.0, "INT_gate")
    for o in root.children:
        o.name = o.name.replace("INT_gate_", "INT_gateleaf_")
    G.empty("MARK_gate_in", (0, 3.4, 0), 0, root)          # stands inside, looks out
    G.empty("MARK_gate_out", (0, -2.5, 0), 0, root)        # arrives outside, looks at the forest
    G.empty("MARK_felix_gate", (-2.45, -4.0, float(S.deck_z(4)) + 1.0), 0, root)      # on the parapet
    return [root]


def bridge():
    """Stone bridge, two arches, from the gate (y=0) to the forest bank (y=-25); parapets, lantern pillars."""
    root = G.empty("bridge")
    g, t = GB("bridge_stone"), GB("bridge_trim")
    L, hw = S.BRIDGE_LEN, S.BRIDGE_W / 2
    arches = [(7.0, 8.4), (17.4, 8.4)]          # centre, width along the bridge
    sp, ri = -5.4, 4.1
    dz = lambda d: float(S.deck_z(d))
    # local frame: +x runs along the bridge from the gate, -y local = left side seen from the forest... both sides are symmetric
    for q in (g, t):
        q.push(rz=-math.pi / 2)

    def intrados(d):
        for c, w in arches:
            if abs(d - c) < w / 2 - 1e-6:
                return sp + ri * math.sqrt(1 - ((d - c) / (w / 2)) ** 2)
        return -9.0
    D = set([0.0, L])
    for c, w in arches:
        D |= {round(c + w / 2 * math.cos(math.pi * k / 12), 4) for k in range(13)}
    D |= {float(k) for k in range(0, int(L) + 1, 2)}
    D = sorted(D)
    for a, b in zip(D[:-1], D[1:]):
        if b - a < 1e-3:
            continue
        m = (a + b) / 2
        solid = intrados(m) < -8.9
        za, zb = (-9.0, -9.0) if solid else (max(sp, intrados(a)) if intrados(a) > -8.9 else sp, max(sp, intrados(b)) if intrados(b) > -8.9 else sp)
        ta, tb = dz(a) - .02, dz(b) - .02
        g.face([(a, -hw, za), (b, -hw, zb), (b, -hw, tb), (a, -hw, ta)], STONE)
        g.face([(b, hw, zb), (a, hw, za), (a, hw, ta), (b, hw, tb)], STONE)
        if not solid:
            g.face([(a, hw, za), (b, hw, zb), (b, -hw, zb), (a, -hw, za)], "stone_cellar")
    for c, w in arches:             # jambs below the spring line
        for s in (-1, 1):
            x = c + s * w / 2
            q = [(x, -hw, -9), (x, hw, -9), (x, hw, sp), (x, -hw, sp)]
            g.face(q if s < 0 else q[::-1], STONE)
        path = round_pts(w, sp, 12, c, ri)
        A.arch_frame(t, path, .5, -hw, .1, seed=31)
        A.arch_frame(t, path, .5, hw, .1, seed=32, back=True)
    for x in (0, L):
        q = [(x, -hw, -9), (x, hw, -9), (x, hw, dz(x)), (x, -hw, dz(x))]
        g.face(q[::-1] if x == 0 else q, STONE)
    # deck
    n = 25
    cw = hw - .42
    for i in range(n):
        a, b = L * i / n, L * (i + 1) / n
        g.face([(a, -hw, dz(a)), (b, -hw, dz(b)), (b, hw, dz(b)), (a, hw, dz(a))], "cobble")
    # pier cutwaters
    for s in (-1, 1):
        c = (arches[0][0] + arches[1][0]) / 2
        w = (arches[1][0] - arches[0][0]) - arches[0][1]
        tri = [(c - w / 2, s * hw), (c, s * (hw + 1.5)), (c + w / 2, s * hw)]
        if s > 0:
            tri = tri[::-1]
        for zz0, zz1 in ((-9, -2.2),):
            for i in range(2):
                p, q = tri[i], tri[i + 1]
                g.face([(*p, zz0), (*q, zz0), (*q, zz1), (*p, zz1)][::1] if s < 0 else [(*p, zz0), (*q, zz0), (*q, zz1), (*p, zz1)], STONE)
                top = (c, s * hw, -.9)
                t.face([(*p, zz1), (*q, zz1), top], "stone_trim")
    # parapets
    for s in (-1, 1):
        y = s * (hw - .2)
        pts = [(L * i / n, y, dz(L * i / n)) for i in range(n + 1)]
        A.sweep_rect(g, pts, .4, .85, STONE, dz=-.05)
        A.sweep_rect(t, pts, .54, .14, "stone_trim", dz=.8)
        pp = [(x, y, z) for x, y, z in pts]
        A.sweep_rect(t, [(x, y + s * .22, z) for x, y, z in pts], .14, .22, "stone_trim", dz=-.32)
        for k, d in enumerate((.9, 12.2, L - .4)):
            z = dz(d)
            big = .62 if k != 1 else .55
            yy = s * (hw - .1)
            g.box((d - big, yy - big, z - 3.2 if k == 1 else z - 9), (d + big, yy + big, z + 1.35), STONE, skip="zZ")
            t.box((d - big - .1, yy - big - .1, z + 1.35), (d + big + .1, yy + big + .1, z + 1.55), "stone_trim")
            t.box((d - big - .08, yy - big - .08, z - .1), (d + big + .08, yy + big + .08, z + .12), "stone_trim")
            if k == 1:
                t.face([(d - big, yy + s * big, z - 3.2), (d + big, yy + s * big, z - 3.2), (d, yy, z - 4.2)][::(1 if s < 0 else -1)], "stone_trim")
            G.empty("MARK_lantern_%s%d" % ("L" if s > 0 else "R", k), (-yy if False else yy * -1 * -1, -d, z + 1.55), 0, root)
    g.obj(parent=root)
    t.obj(parent=root)
    # collision: deck and parapets
    seg = 10
    F, W = [], []
    for i in range(seg):
        a, b = L * i / seg, L * (i + 1) / seg
        F.append([(-hw, -a, dz(a)), (-hw, -b, dz(b)), (hw, -b, dz(b)), (hw, -a, dz(a))])
        for s in (-1, 1):
            x = s * (hw - .4)
            q = [(x, -a, dz(a)), (x, -b, dz(b)), (x, -b, dz(b) + 1.0), (x, -a, dz(a) + 1.0)]
            W += [q, q[::-1]]
            u = [(s * hw, -a, dz(a) + .94), (s * hw, -b, dz(b) + .94), (x, -b, dz(b) + .94), (x, -a, dz(a) + .94)]
            W.append(u if s < 0 else u[::-1])
    G.col_faces("bridge_deck", F, parent=root)
    G.col_faces("bridge_parapet", W, parent=root)
    for s in (-1, 1):
        for k, d in enumerate((.9, 12.2, L - .4)):
            z = dz(d)
            G.col_box("bridge_pillar_%s%d" % ("l" if s < 0 else "r", k), (s * (hw - .1) - .62, -d - .62, z - 1), (s * (hw - .1) + .62, -d + .62, z + 1.55), parent=root)
    # taller invisible guards so nobody jumps into the moat
    for s in (-1, 1):
        a, b = sorted((s * hw, s * (hw + .3)))
        G.col_box("bridge_guard_%s" % ("l" if s < 0 else "r"), (a, -L, 0), (b, 0, 5), parent=root)
    return [root]


def castle_hill():
    """Rock island under the castle: noisy rings around outside_shape.HILL down to the moat bed, and a flat top."""
    root = G.empty("castle_hill")
    g = GB("castle_rock")
    H = np.vstack([S.HILL, S.HILL[:1]])
    # resample the closed outline
    seg = np.hypot(*np.diff(H, axis=0).T)
    cum = np.concatenate([[0], np.cumsum(seg)])
    n = 150
    u = np.linspace(0, cum[-1], n, endpoint=False)
    P = np.stack([np.interp(u, cum, H[:, k]) for k in (0, 1)], 1)
    Pn = np.roll(P, -1, 0) - np.roll(P, 1, 0)
    N = np.stack([Pn[:, 1], -Pn[:, 0]], 1)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    rows = [(0, -.05), (.7, -.35), (1.3, -1.7), (1.9, -3.1), (2.9, -4.5), (4.6, -6.0), (7.5, -8.9)]
    V = []
    for k, (d, z) in enumerate(rows):
        nx = S.fbm(u + 7.3 * k, np.full(n, k * 3.1), 6, 3, 2) - .5
        bl = S.fbm(np.floor(u / 2.1) * 2.1, np.full(n, k * 1.7), 2.2, 13, 1) - .5
        near = 1 - S.smooth(3.6, 6.0, np.abs(P[:, 0])) * 1.0
        near = np.where(P[:, 1] < 2, near, 0)
        amp = [0, .9, 2.4, 3.6, 4.4, 4.0, 1.5][k] * (1 - near)
        dd = d * (1 - near * .72) + nx * amp + bl * amp * .8
        zz = z + (nx * [0, .3, 1.2, 1.3, 1.0, .6, 0][k] + bl * [0, .1, .6, .7, .4, .3, 0][k]) * (1 - near)
        V.append(np.concatenate([P + N * dd[:, None], zz[:, None]], 1))
    vr = [0, .8, 2.2, 3.8, 5.5, 7.6, 11.2]
    for k in range(len(rows) - 1):
        for i in range(n):
            j = (i + 1) % n
            u0, u1 = u[i] / 7, (u[i] + cum[-1] / n) / 7
            a, b, c, d = V[k + 1][i], V[k + 1][j], V[k][j], V[k][i]
            uv = [(u0, -vr[k + 1] / 7), (u1, -vr[k + 1] / 7), (u1, -vr[k] / 7), (u0, -vr[k] / 7)]
            if (i + k) % 2:
                g.face([a, b, c], "rock_hill", uvs=uv[:3])
                g.face([a, c, d], "rock_hill", uvs=[uv[0], uv[2], uv[3]])
            else:
                g.face([a, b, d], "rock_hill", uvs=[uv[0], uv[1], uv[3]])
                g.face([b, c, d], "rock_hill", uvs=uv[1:])
    g.face([tuple(v) for v in V[0]], "ground_litter")
    g.obj(parent=root)
    G.col_faces("castle_rock_top", [[(-46, 0, -.05), (46, 0, -.05), (46, 20, -.05), (-46, 20, -.05)]], parent=root)
    G.col_faces("castle_rock_side", [[tuple(V[5][i]), tuple(V[5][(i + 3) % n]), tuple(V[0][(i + 3) % n]), tuple(V[0][i])] for i in range(0, n, 3)], parent=root)
    return [root]


def weather(low, high, moss, lo=.55):
    """Dark damp foot, broad stains, a little green near the ground; upper parts lighter."""
    def f(p, n):
        s = S.fbm(p[:, 0] + p[:, 1] * .7, p[:, 2] * 1.6 + p[:, 1] * .3, 7, 41, 3)
        t = S.smooth(low, high, p[:, 2])
        k = (lo + (1 - lo) * t) * (.62 + .62 * s)
        g = (1 - t) * moss * S.smooth(.4, .62, S.fbm(p[:, 0], p[:, 2] + p[:, 1], 4, 51, 2))
        c = np.stack([k * (1 - .45 * g), k * (1 - .12 * g), k * (.93 - .5 * g)], 1)
        return c
    return f


WEATHER = dict(castle_walls=weather(-3, 13, .8), castle_trim=weather(-3, 13, .3, .75), castle_roofs=weather(8, 34, 0, .7),
               bridge_stone=weather(-6, .5, .9, .5), bridge_trim=weather(-6, 0, .5, .7), castle_rock=weather(-6, 0, .7, .5))
BUILD = dict(castle_facade=castle_facade, castle_gate=castle_gate, bridge=bridge, castle_hill=castle_hill)


def main():
    only, rend = G.args()
    sp = os.path.join(G.ROOT, "blender", "exterior_stats.json")
    stats = json.load(open(sp)) if os.path.exists(sp) else {}
    for n in only or list(BUILD):
        G.reset()
        G.MATS.update(stone_ext=2.0, roof_slate=2.0)
        if n == "castle_facade":            # seen from afar: bigger blocks, less visible repeats
            G.MATS.update(stone_ext=4.0, roof_slate=4.0)
        objs = BUILD[n]()
        bpy.context.view_layer.update()
        al = [c for o in objs for c in [o] + list(o.children_recursive)]
        for o in al:
            if o.type == "MESH" and not o.hide_render and o.name in WEATHER:
                G.vcol(o, WEATHER[o.name])
        G.export(os.path.join(OUT, n + ".gltf"), objs)
        G.show_vcol(al)
        vis = [o for o in al if o.type == "MESH" and not o.hide_render]
        lo, hi = R.bounds(vis)
        stats[n] = dict(tris=G.tris(al), size=[round(x, 1) for x in hi - lo], nodes=[o.name for o in al if o.name.startswith(("INT", "MARK", "LIGHT"))])
        print("EXT %-16s tris %6d size %.1f %.1f %.1f %s" % (n, stats[n]["tris"], *(hi - lo), stats[n]["nodes"]))
        if rend:
            R.mood("studio")
            for l in al:
                if l.type == "LIGHT":
                    l.hide_render = True
            R.render(os.path.join(PREV, n + ".png"), vis, res=(960, 640), az={"bridge": 40, "castle_hill": -20}.get(n, -14), el=12, samples=16)
            if n == "castle_facade":
                R.render(os.path.join(PREV, n + "_gate.png"), res=(960, 640), objs=[o for o in vis if False] or vis, az=8, el=2, lens=60,
                         margin=.32, target=__import__("mathutils").Vector((0, 3, 9)))
    json.dump(stats, open(sp, "w"), indent=1)
    print("DONE exterior")


if __name__ == "__main__":
    main()
