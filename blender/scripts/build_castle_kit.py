"""Interior castle kit on a 1 m grid -> assets/architecture/*.gltf + previews.

blender -b --factory-startup -P blender/scripts/build_castle_kit.py -- [--only a,b] [--no-render]

Wall modules: origin = middle of the base on the ROOM-side face; the room is at -Y, the wall fills y 0..0.5.
"""
import json
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
import lib_geo as G
import lib_arch as A
import lib_render as R
from lib_geo import GB, arch_pts, round_pts

OUT = os.path.join(G.ROOT, "assets", "architecture")
PREV = os.path.join(R.PREVIEWS, "kit")
T = 0.5          # wall thickness
KIT = {}


def asset(group, az=-28, el=12, **kw):
    def deco(f):
        KIT[f.__name__] = dict(fn=f, group=group, az=az, el=el, **kw)
        return f
    return deco


def make(name, group, fn, az=-28, el=12, **kw):
    KIT[name] = dict(fn=fn, group=group, az=az, el=el, **kw)


# ---------------------------------------------------------------- walls
def plinth(g, w, h=.28, d=.07, m="stone_trim", x0=None, x1=None):
    a, b = (-w / 2 if x0 is None else x0), (w / 2 if x1 is None else x1)
    g.box((a, -d, 0), (b, 0, h - .06), m, skip="zYxX" if x0 is None and x1 is None else "zY")
    g.face([(a, -d, h - .06), (b, -d, h - .06), (b, 0, h), (a, 0, h)], m)


def wall(name, w, h, m="stone_wall", cornice=False):
    g = GB(name)
    off = ((w / 2) % 2, 0)
    x = w / 2
    g.face([(-x, 0, 0), (x, 0, 0), (x, 0, h), (-x, 0, h)], m, off=off)
    g.face([(x, T, 0), (-x, T, 0), (-x, T, h), (x, T, h)], m, off=off)
    g.face([(-x, 0, h), (x, 0, h), (x, T, h), (-x, T, h)], m)
    g.face([(-x, T, 0), (-x, 0, 0), (-x, 0, h), (-x, T, h)], m)
    g.face([(x, 0, 0), (x, T, 0), (x, T, h), (x, 0, h)], m)
    plinth(g, w)
    if cornice:
        g.box((-x, -.14, h - .2), (x, 0, h), "stone_trim", skip="YxX")
        g.box((-x, -.08, h - .32), (x, 0, h - .2), "stone_trim", skip="YxXZ")
    o = g.obj()
    G.col_box(name, (-x, 0, 0), (x, T, h), parent=o)
    return [o]


def beam(name, w, sill, top, parent, reach=4.2, ang=42):
    """Moonbeam cards: v runs along the beam (1 at the window), falling into the room (-Y)."""
    g = GB(name)
    dz = -reach * math.tan(math.radians(ang)) * .75
    for k in (-.3, 0, .3):
        x = k * w
        g.face([(x, -reach, sill + dz), (x, 0, sill), (x, 0, top - .2), (x, -reach, top - .2 + dz)], "moonbeam",
               uvs=[(0, 0), (0, 1), (1, 1), (1, 0)])
    zm = (sill + top) / 2
    g.face([(-w / 2, -reach, zm + dz), (w / 2, -reach, zm + dz), (w / 2, 0, zm), (-w / 2, 0, zm)], "moonbeam",
           uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    o = g.obj(parent=parent, weld=False)
    return o


def wall_window(name, w=4, h=4, ow=1.4, sill=1.0, spring=2.5, rise=1.05, gl="glass_moon", lights=2, m="stone_wall",
                moon=True, transoms=1):
    g = GB(name)
    A.wall_open(g, -w / 2, w / 2, 0, h, 0, T, arch_pts(ow, spring, rise, 7), sill, m, off=((w / 2) % 2, 0))
    plinth(g, w)
    path = [(ow / 2, sill)] + arch_pts(ow, spring, rise, 7) + [(-ow / 2, sill)]
    A.arch_frame(g, path, .22, 0, .07, seed=3)
    g.box((-ow / 2 - .3, -.14, sill - .16), (ow / 2 + .3, .02, sill), "stone_trim", skip="Y")
    A.tracery(g, ow, sill, spring, rise, .26, lights=lights, transoms=transoms, bar=.07 if ow < 2 else .1)
    A.glass(g, ow, sill, spring, rise, .27, gl)
    o = g.obj()
    G.col_box(name, (-w / 2, 0, 0), (w / 2, T, h), parent=o)
    if moon:
        beam("BEAM_" + name, ow, sill, spring + rise, o, reach=4.2 if h < 5 else 7.5)
        if gl == "glass_moon":
            G.lamp("moon", (0, -.4, spring), 90 if h < 5 else 260, G.MOON, 9 if h < 5 else 16, True, 0, o, spot=75,
                   rot=(math.radians(48), 0, math.radians(180) * 0))
    if gl == "glass_violet":
        G.lamp("violet", (0, -.5, spring - .3), 22, (.6, .3, 1), 4, True, 0, o)
    return [o]


def door_leaf(parent, x, y):
    """The Tripo door leaf as INT_door: pivot on the hinge (left edge seen from the front)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(G.ROOT, "assets", "props", "door_leaf.gltf"))
    new = [o for o in bpy.data.objects if o not in before]
    leaf = next(o for o in new if o.type == "MESH" and "colonly" not in o.name)
    leaf.matrix_world = leaf.matrix_world.copy()
    leaf.parent = None
    bpy.context.view_layer.update()
    leaf.data.transform(leaf.matrix_world)
    leaf.matrix_world.identity()
    xs = [v.co.x for v in leaf.data.vertices]
    from mathutils import Matrix
    leaf.data.transform(Matrix.Translation((-min(xs), 0, .02)))
    for o in new:
        if o != leaf:
            bpy.data.objects.remove(o)
    leaf.name = "INT_door"
    leaf.location = (x, y, 0)
    leaf.parent = parent
    G.col_box("door", (0, -.07, 0), (1.9, .07, 2.9), parent=leaf)
    return leaf


def wall_door(name, w=4, h=4, m="stone_wall", leaf=True):
    g = GB(name)
    if leaf:
        small, big = arch_pts(1.6, 1.75, 1.0, 7), arch_pts(2.06, 1.85, 1.2, 7)
        A.wall_open(g, -w / 2, w / 2, 0, h, 0, .15, small, 0, m, off=((w / 2) % 2, 0), ends=False, top=False)
        A.wall_open(g, -w / 2, w / 2, 0, h, .15, T, big, 0, m, off=((w / 2) % 2, 0))
        ow, path = 1.6, [(.8, 0)] + small + [(-.8, 0)]
        A.arch_frame(g, [(1.03, 0)] + big + [(-1.03, 0)], .2, T, .06, seed=5, back=True)
    else:
        big = arch_pts(2.2, 1.7, 1.45, 8)
        A.wall_open(g, -w / 2, w / 2, 0, h, 0, T, big, 0, m, off=((w / 2) % 2, 0))
        ow, path = 2.2, [(1.1, 0)] + big + [(-1.1, 0)]
        A.arch_frame(g, path, .26, T, .07, seed=6, back=True)
    A.arch_frame(g, path, .28, 0, .10, seed=4)
    hw = ow / 2 + .28
    for s in (-1, 1):      # imposts and keystone
        x = s * (ow / 2 + .14)
        g.box((x - .19, -.15, path[1][1] - .1), (x + .19, 0, path[1][1] + .06), "stone_trim", skip="Y")
    top = max(p[1] for p in path)
    g.box((-.13, -.16, top - .02), (.13, 0, top + .36), "stone_trim", skip="Y")
    plinth(g, w, x0=-w / 2, x1=-hw)
    plinth(g, w, x0=hw, x1=w / 2)
    # threshold
    g.box((-ow / 2, 0, 0), (ow / 2, T, .02), "stone_trim", skip="z")
    o = g.obj()
    G.col_box(name + "_l", (-w / 2, 0, 0), (-ow / 2, T, h), parent=o)
    G.col_box(name + "_r", (ow / 2, 0, 0), (w / 2, T, h), parent=o)
    G.col_box(name + "_t", (-ow / 2, 0, top - .25), (ow / 2, T, h), parent=o)
    if leaf:
        door_leaf(o, -.96, .24)
    G.empty("MARK_door_in", (0, -1.3, 0), 0, o)
    G.empty("MARK_door_out", (0, 1.8, 0), math.pi, o)
    return [o]


def wall_niche(name="wall_niche_4x4", w=4, h=4, m="stone_wall"):
    g = GB(name)
    pts = round_pts(1.7, 2.35, 10)
    A.wall_open(g, -w / 2, w / 2, 0, h, 0, T, pts, 0, m, reveal=m)
    # deep half-round niche behind the wall plane
    n = 8
    r = .85
    for i in range(n):
        a, b = math.pi * i / n, math.pi * (i + 1) / n
        p, q = (r * math.cos(a), T + r * .75 * math.sin(a)), (r * math.cos(b), T + r * .75 * math.sin(b))
        g.face([(q[0], q[1], 0), (p[0], p[1], 0), (p[0], p[1], 2.35), (q[0], q[1], 2.35)][::1], m,
               uvs=[(i * .16 + .16, 0), (i * .16, 0), (i * .16, 1.17), (i * .16 + .16, 1.17)])
        for k in range(4):
            c, d = math.pi / 2 * k / 4, math.pi / 2 * (k + 1) / 4
            Z = lambda e: 2.35 + r * math.sin(e)
            S = lambda pt, e: (pt[0] * math.cos(e), T + (pt[1] - T) * math.cos(e), Z(e))
            f = [S(q, c), S(p, c), S(p, d), S(q, d)]
            if k == 3:
                f = f[:3]
            g.face(f, m)
        g.face([(p[0], p[1], .0), (q[0], q[1], .0), (0, 0, .0)], "stone_trim")
    A.arch_frame(g, [(.85, 0)] + pts + [(-.85, 0)], .26, 0, .09, seed=8)
    plinth(g, w, x0=-w / 2, x1=-1.11)
    plinth(g, w, x0=1.11, x1=w / 2)
    o = g.obj()
    G.col_box(name + "_l", (-w / 2, 0, 0), (-.85, T, h), parent=o)
    G.col_box(name + "_r", (.85, 0, 0), (w / 2, T, h), parent=o)
    G.col_box(name + "_b", (-.85, T, 0), (.85, T + .7, h), parent=o)
    G.empty("MARK_niche", (0, .45, 0), 0, o)
    return [o]


def gate_parts(o, ow, spring, rise, y, name="INT_gate", ajar=0.0):
    """Two procedural leaves with hinges at the jambs; closed at rotation 0."""
    for side, x, nm in ((1, -ow / 2, name + "_L"), (-1, ow / 2, name + "_R")):
        g = GB(nm)
        A.gate_leaf(g, ow / 2, spring, rise, ow, side)
        l = g.obj(nm, loc=(x, y, 0), parent=o)
        a, b = sorted((0, side * ow / 2))
        G.col_box(nm[4:], (a, -.09, 0), (b, .09, spring + rise * .6), parent=l)
        l.rotation_euler.z = side * ajar


def wall_gate(name="wall_gate_8x8", w=8, h=8):
    """The main gate seen from the hall: a 4 m wide double door in a deep moulded arch."""
    g = GB(name)
    ow, sp, ri = 4.0, 3.1, 2.4
    pts = arch_pts(ow, sp, ri, 10)
    big = arch_pts(ow + .5, sp, ri + .3, 10)
    A.wall_open(g, -w / 2, w / 2, 0, h, 0, .3, big, 0, "stone_wall", back=False, ends=False, top=False)
    A.wall_open(g, -w / 2, w / 2, 0, h, .3, 1.0, pts, 0, "stone_wall")
    A.arch_frame(g, [(ow / 2 + .25, 0)] + big + [(-ow / 2 - .25, 0)], .42, 0, .16, seed=11)
    A.arch_frame(g, [(ow / 2, 0)] + pts + [(-ow / 2, 0)], .24, .3, .10, seed=12)
    for s in (-1, 1):
        x = s * (ow / 2 + .46)
        g.push((x, -.1, 0))
        g.box((-.32, -.22, 0), (.32, .1, .35), "stone_trim", skip="zY")
        g.lathe([(.15, .35), (.15, sp - .25)], "stone_trim", seg=8)
        g.box((-.3, -.24, sp - .25), (.3, .1, sp + .05), "stone_trim", skip="Y")
        g.pop()
    g.box((-.24, -.26, sp + ri + .28), (.24, 0, sp + ri + .95), "stone_trim", skip="Y")
    plinth(g, w, .5, .1, x0=-w / 2, x1=-ow / 2 - .8)
    plinth(g, w, .5, .1, x0=ow / 2 + .8, x1=w / 2)
    g.box((-ow / 2, .3, 0), (ow / 2, 1.0, .02), "stone_trim", skip="z")
    g.box((-w / 2, -.16, h - .25), (w / 2, 0, h), "stone_trim", skip="YxX")
    o = g.obj()
    G.col_box(name + "_l", (-w / 2, 0, 0), (-ow / 2, 1, h), parent=o)
    G.col_box(name + "_r", (ow / 2, 0, 0), (w / 2, 1, h), parent=o)
    G.col_box(name + "_t", (-ow / 2, 0, sp + ri - .8), (ow / 2, 1, h), parent=o)
    gate_parts(o, ow, sp, ri, .55)
    G.empty("MARK_gate_in", (0, -2, 0), 0, o)
    G.empty("MARK_gate_out", (0, 2.6, 0), math.pi, o)
    return [o]


for w in (1, 2, 4):
    make("wall_%dx4" % w, "hall", lambda w=w: wall("wall_%dx4" % w, w, 4))
    make("wall_cellar_%dx4" % w, "forge", lambda w=w: wall("wall_cellar_%dx4" % w, w, 4, "stone_cellar"))
make("wall_4x4_cornice", "hall", lambda: wall("wall_4x4_cornice", 4, 4, cornice=True))
make("wall_window_4x4", "hall", lambda: wall_window("wall_window_4x4"))
make("wall_window_violet_4x4", "hall", lambda: wall_window("wall_window_violet_4x4", gl="glass_violet", moon=False))
make("wall_window_lit_4x4", "hall", lambda: wall_window("wall_window_lit_4x4", gl="glass_lit", moon=False))
make("wall_window_tall_4x8", "hall", lambda: wall_window("wall_window_tall_4x8", 4, 8, 2.6, 1.2, 5.0, 2.1, lights=3, transoms=3))
make("wall_window_small_cellar_4x4", "forge", lambda: wall_window("wall_window_small_cellar_4x4", 4, 4, .9, 2.35, 2.95, .6, m="stone_cellar", transoms=0))
make("wall_door_4x4", "hall", lambda: wall_door("wall_door_4x4"))
make("wall_door_cellar_4x4", "forge", lambda: wall_door("wall_door_cellar_4x4", m="stone_cellar"))
make("wall_arch_4x4", "hall", lambda: wall_door("wall_arch_4x4", leaf=False))
make("wall_arch_cellar_4x4", "forge", lambda: wall_door("wall_arch_cellar_4x4", m="stone_cellar", leaf=False))
make("wall_niche_4x4", "hall", wall_niche)
make("wall_gate_8x8", "hall", wall_gate)


@asset("hall", az=-35, el=20)
def door_passage():
    """2 m of dark corridor to put behind an opening door."""
    g = GB("door_passage")
    x, h, d = 1.1, 3.2, 2.4
    m = "stone_cellar"
    g.face([(-x, 0, 0), (x, 0, 0), (x, d, 0), (-x, d, 0)], "floor_flag")
    g.face([(-x, 0, 0), (-x, d, 0), (-x, d, h), (-x, 0, h)], m)
    g.face([(x, d, 0), (x, 0, 0), (x, 0, h), (x, d, h)], m)
    g.face([(-x, d, h), (x, d, h), (x, 0, h), (-x, 0, h)], m)
    g.face([(-x, d, 0), (x, d, 0), (x, d, h), (-x, d, h)], m)
    o = g.obj()
    G.col_box("door_passage_f", (-x, 0, -.3), (x, d, 0), parent=o)
    G.col_box("door_passage_b", (-x, d, 0), (x, d + .2, h), parent=o)
    G.col_box("door_passage_l", (-x - .2, 0, 0), (-x, d, h), parent=o)
    G.col_box("door_passage_r", (x, 0, 0), (x + .2, d, h), parent=o)
    G.lamp("passage", (0, d - .5, 2.4), 14, G.WARM, 3.5, True, 0, o)
    return [o]


# ---------------------------------------------------------------- floors, ceilings
def floor(name, w, d, m, thick=.3):
    g = GB(name)
    g.box((-w / 2, -d / 2, -thick), (w / 2, d / 2, 0), m if m != "floor_checker" else "stone_trim", top=m)
    o = g.obj()
    G.col_box(name, (-w / 2, -d / 2, -thick), (w / 2, d / 2, 0), parent=o)
    return [o]


for nm, m, gr in (("checker", "floor_checker", "hall"), ("flag", "floor_flag", "forge"), ("wood", "wood_plank", "library")):
    make("floor_%s_4x4" % nm, gr, lambda nm=nm, m=m: floor("floor_%s_4x4" % nm, 4, 4, m), el=35)
    make("floor_%s_2x2" % nm, gr, lambda nm=nm, m=m: floor("floor_%s_2x2" % nm, 2, 2, m), el=35)


def flat(name, w, d, m, z=.012):
    g = GB(name)
    g.face([(-w / 2, -d / 2, z), (w / 2, -d / 2, z), (w / 2, d / 2, z), (-w / 2, d / 2, z)], m,
           uvs=[(0, 0), (1, 0), (1, max(1, round(d / (w * 2)))), (0, max(1, round(d / (w * 2))))] if m == "rug_runner"
           else [(0, 0), (1, 0), (1, 1), (0, 1)])
    return [g.obj()]


make("floor_medallion", "hall", lambda: flat("floor_medallion", 5, 5, "floor_medallion", .006), el=60)
make("rug_round", "bedroom", lambda: flat("rug_round", 3.4, 3.4, "rug_round"), el=50)
make("rug_runner_8", "hall", lambda: flat("rug_runner_8", 2, 8, "rug_runner"), el=35)
make("rug_runner_4", "library", lambda: flat("rug_runner_4", 2, 4, "rug_runner"), el=35)


@asset("bedroom", az=-20, el=5)
def map_forest():
    """Parchment map of the forest rings on a wooden board; pivot on the wall plane, centre of the sheet."""
    g = GB("map_forest")
    w, h = 1.8, 1.27
    g.box((-w / 2 - .07, -.04, -h / 2 - .07), (w / 2 + .07, 0, h / 2 + .07), "wood_dark", skip="Y")
    g.face([(-w / 2, -.05, -h / 2), (w / 2, -.05, -h / 2), (w / 2, -.05, h / 2), (-w / 2, -.05, h / 2)], "map_parchment",
           uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    return [g.obj()]


def vault(name, a, rise, m, pointed):
    g = GB(name)
    A.cross_vault(g, a, a, rise, m, pointed=pointed, rib_w=.2 if a < 5 else .28)
    o = g.obj()
    return [o]


make("vault_4x4", "hall", lambda: vault("vault_4x4", 4, 2.4, "stone_wall", True), az=-30, el=-28)
make("vault_6x6", "hall", lambda: vault("vault_6x6", 6, 3.6, "stone_wall", True), az=-30, el=-28)
make("cellar_vault_4x4", "forge", lambda: vault("cellar_vault_4x4", 4, 1.7, "stone_cellar", False), az=-30, el=-28)


@asset("library", az=-30, el=-25)
def ceiling_beams_4x4():
    g = GB("ceiling_beams_4x4")
    g.face([(-2, 2, 0), (2, 2, 0), (2, -2, 0), (-2, -2, 0)], "wood_plank")
    g.face([(-2, -2, .1), (2, -2, .1), (2, 2, .1), (-2, 2, .1)], "wood_plank")
    for x in (-1.5, -.5, .5, 1.5):
        g.box((x - .08, -2, -.2), (x + .08, 2, 0), "wood_dark", skip="ZyY", rot=True)
    for y in (-2, 2):
        a, b = (y, y + .17) if y < 0 else (y - .17, y)
        g.box((-2, a, -.42), (2, b, -.12), "wood_dark", skip="xX", rot=True)
    return [g.obj()]


# ---------------------------------------------------------------- pillars
def pil(name, h, r, m="stone_trim", shafts=True, sq=.95):
    g = GB(name)
    A.pillar(g, h, r, shafts, m, sq=sq)
    o = g.obj()
    G.col_box(name, (-sq / 2, -sq / 2, 0), (sq / 2, sq / 2, h), parent=o)
    return [o]


make("pillar_4", "hall", lambda: pil("pillar_4", 4, .30))
make("pillar_8", "hall", lambda: pil("pillar_8", 8, .42, sq=1.25))


@asset("forge")
def pillar_cellar():
    """Thick round cellar pillar, 2.3 m to the vault spring (cellar_vault_4x4 on top gives 4 m)."""
    g = GB("pillar_cellar")
    h = 2.3
    g.box((-.6, -.6, 0), (.6, .6, .2), "stone_trim", skip="z")
    g.lathe([(.56, .2), (.56, .3), (.46, .42)], "stone_trim", seg=12, smooth=False)
    g.lathe([(.44, .42), (.44, h - .42)], "stone_cellar", seg=12)
    g.lathe([(.44, h - .42), (.5, h - .38), (.62, h - .16)], "stone_trim", seg=12, smooth=False)
    g.box((-.62, -.62, h - .16), (.62, .62, h), "stone_trim")
    o = g.obj()
    G.col_cyl("pillar_cellar", 0, 0, .52, 0, h, parent=o)
    return [o]


@asset("hall")
def pilaster_4():
    """Half column for wall joints; same origin rule as the walls."""
    g = GB("pilaster_4")
    g.box((-.4, -.32, 0), (.4, 0, .5), "stone_trim", skip="zY")
    g.box((-.3, -.22, .5), (.3, 0, 3.6), "stone_wall", skip="zYZ")
    g.push((0, -.22, 0))
    g.lathe([(.13, .5), (.13, 3.6)], "stone_trim", seg=8)
    g.pop()
    g.box((-.36, -.36, 3.6), (.36, 0, 3.75), "stone_trim", skip="Y")
    g.box((-.44, -.42, 3.75), (.44, 0, 4), "stone_trim", skip="Y")
    o = g.obj()
    G.col_box("pilaster_4", (-.4, -.32, 0), (.4, 0, 4), parent=o)
    return [o]


@asset("hall")
def cornice_4():
    g = GB("cornice_4")
    g.box((-2, -.2, -.12), (2, 0, .06), "stone_trim", skip="Y")
    g.box((-2, -.12, -.26), (2, 0, -.12), "stone_trim", skip="YZ")
    for i in range(8):
        x = -1.75 + i * .5
        g.box((x - .08, -.17, -.42), (x + .08, 0, -.26), "stone_trim", skip="Y")
    return [g.obj()]


# ---------------------------------------------------------------- balustrades, galleries
def balus(name, L, stone):
    g = GB(name)
    A.balustrade(g, [(-L / 2, 0, 0), (L / 2, 0, 0)], stone=stone)
    o = g.obj()
    G.col_box(name, (-L / 2, -.12, 0), (L / 2, .12, 1.15), parent=o)
    return [o]


for L in (2, 4):
    make("balustrade_stone_%d" % L, "hall", lambda L=L: balus("balustrade_stone_%d" % L, L, True))
    make("balustrade_wood_%d" % L, "library", lambda L=L: balus("balustrade_wood_%d" % L, L, False))


def gallery(name, L, d=2.0, rail=True, corner=False):
    """Wooden walkway on brackets. Origin: wall plane (y=0), floor level (z=0 = top of the deck); it hangs into the room."""
    g = GB(name)
    x = L / 2
    g.box((-x, -d, -.1), (x, 0, 0), "wood_plank", rot=True)
    g.box((-x, -d - .06, -.34), (x, -d + .1, .02), "wood_dark", rot=True)
    if corner:
        g.box((x - .1, -d, -.34), (x + .06, 0, .02), "wood_dark")
    n = max(2, round(L / 1.0) + 1)
    for i in range(n):
        bx = -x + .12 + (L - .24) * i / (n - 1)
        g.box((bx - .07, -d + .1, -.28), (bx + .07, 0, -.1), "wood_dark", skip="Z")
    for bx in ((-x + .5, x - .5) if L > 2 else (0,)):       # curved brackets
        g.box((bx - .09, -.14, -1.6), (bx + .09, 0, -.28), "wood_dark", skip="Y")
        k6 = [math.pi / 2 * k / 6 for k in range(7)]
        pts = [(bx, -.1 - (d - .35) * (1 - math.cos(a)), -1.55 + 1.3 * math.sin(a)) for a in k6]
        A.bar_path_yz(g, pts, .2, bx - .08, bx + .08, "wood_dark")
    if rail:
        A.balustrade(g, [(-x, -d + .1, 0), (x, -d + .1, 0)], stone=False, posts=(True, corner))
    if corner:
        A.balustrade(g, [(x - .1, -d + .1, 0), (x - .1, -.1, 0)], stone=False, posts=(False, False))
    o = g.obj()
    G.col_box(name, (-x, -d, -.3), (x, 0, 0), parent=o)
    if rail:
        G.col_box(name + "_rail", (-x, -d, 0), (x, -d + .2, 1.15), parent=o)
    if corner:
        G.col_box(name + "_rail2", (x - .2, -d, 0), (x, 0, 1.15), parent=o)
    return [o]


make("gallery_4", "hall", lambda: gallery("gallery_4", 4), el=-12)
make("gallery_2", "hall", lambda: gallery("gallery_2", 2), el=-12)
make("gallery_2_open", "hall", lambda: gallery("gallery_2_open", 2, rail=False), el=12)
make("gallery_end_2", "library", lambda: gallery("gallery_end_2", 2, corner=True), az=30)


@asset("hall", az=-30, el=25)
def gallery_corner_2x2():
    """Fills an inside room corner: walls on +Y and -X sides, walkways continue to +X and -Y. Origin = the room corner."""
    g = GB("gallery_corner_2x2")
    g.box((0, -2, -.1), (2, 0, 0), "wood_plank")
    for i in range(3):
        x = .2 + i * .8
        g.box((x - .07, -2, -.28), (x + .07, 0, -.1), "wood_dark", skip="Z")
    A.post(g, 1.9, -1.9, -.34, 1.45, .18, "wood_dark", "wood_dark", .08)
    o = g.obj()
    G.col_box("gallery_corner_2x2", (0, -2, -.3), (2, 0, 0), parent=o)
    G.col_box("gallery_corner_2x2_post", (1.8, -2, 0), (2, -1.8, 1.15), parent=o)
    return [o]


@asset("library", az=0, el=25)
def gallery_curve_90():
    """Quarter ring walkway: centre at the origin, deck r 3..5 between angle 0 and 90 deg, railing on the inner edge."""
    g = GB("gallery_curve_90")
    n = 9
    P = lambda r, i, z: (r * math.cos(math.pi / 2 * i / n), r * math.sin(math.pi / 2 * i / n), z)
    for i in range(n):
        g.face([P(3, i, 0), P(5, i, 0), P(5, i + 1, 0), P(3, i + 1, 0)], "wood_plank")
        g.face([P(3, i + 1, -.14), P(5, i + 1, -.14), P(5, i, -.14), P(3, i, -.14)], "wood_dark")
        g.face([P(2.94, i + 1, -.34), P(2.94, i, -.34), P(2.94, i, .02), P(2.94, i + 1, .02)], "wood_dark")
        g.face([P(3.08, i, -.34), P(3.08, i + 1, -.34), P(3.08, i + 1, -.14), P(3.08, i, -.14)], "wood_dark")
        g.face([P(2.94, i, .02), P(3.08, i, .02), P(3.08, i + 1, .02), P(2.94, i + 1, .02)], "wood_dark")
        g.face([P(3.08, i + 1, -.34), P(3.08, i, -.34), P(2.94, i, -.34), P(2.94, i + 1, -.34)][::-1], "wood_dark")
    A.balustrade(g, [P(3.08, i, 0) for i in range(n + 1)], stone=False)
    o = g.obj()
    G.col_faces("gallery_curve_90", [[P(3, i, 0), P(5, i, 0), P(5, i + 1, 0), P(3, i + 1, 0)] for i in range(n)], parent=o)
    rail = []
    for i in range(n):
        q = [P(3.08, i + 1, 0), P(3.08, i, 0), P(3.08, i, 1.15), P(3.08, i + 1, 1.15)]
        rail += [q, q[::-1]]
    G.col_faces("gallery_curve_90_rail", rail, parent=o)
    return [o]


# ---------------------------------------------------------------- stairs
def stairs(name, w, rise, run, n, rails=True, solid=True, m="stone_wall"):
    g = GB(name)
    A.straight_stairs(g, w, rise, run, n, solid=solid, side=m)
    if rails:
        for s in (-1, 1):
            x = s * (w / 2 - .14)
            A.balustrade(g, [(x, .1, rise / n * .9), (x, run - .1, rise)], stone=True, posts=(True, True))
    o = g.obj()
    x = w / 2
    s = rise / n
    G.col_faces(name, [[(-x, -.25, 0), (x, -.25, 0), (x, run - .25, rise), (-x, run - .25, rise)],
                       [(-x, run - .25, rise), (x, run - .25, rise), (x, run, rise), (-x, run, rise)],
                       [(-x, run, 0), (-x, 0, 0), (-x, run, rise)], [(x, 0, 0), (x, run, 0), (x, run, rise)],
                       [(x, run, 0), (-x, run, 0), (-x, run, rise), (x, run, rise)]], parent=o)
    if rails:
        for s, nm in ((-1, "l"), (1, "r")):
            a, b = sorted((s * (x - .25), s * (x - .03)))
            q = []
            for xx, fl in ((a, False), (b, True)):
                f = [(xx, 0, 0), (xx, run, rise), (xx, run, rise + 1.1), (xx, 0, 1.2)]
                q.append(f if fl else f[::-1])
            G.col_faces(name + "_rail_" + nm, q, parent=o)
    G.empty("MARK_stair_bottom", (0, -.8, 0), math.pi, o)
    G.empty("MARK_stair_top", (0, run + .8, rise), 0, o)
    return [o]


make("stairs_3x4", "hall", lambda: stairs("stairs_3x4", 3, 4, 6, 22), az=-40, el=18)
make("stairs_3x2", "hall", lambda: stairs("stairs_3x2", 3, 2, 3, 11), az=-40, el=18)
make("stairs_2x4_cellar", "forge", lambda: stairs("stairs_2x4_cellar", 2, 4, 6, 22, rails=False, m="stone_cellar"), az=-40, el=18)


def ring_ramp(name, r0, r1, a0, a1, rise, n, o, rails):
    P = lambda r, i, z: (r * math.cos(a0 + (a1 - a0) * i / n), r * math.sin(a0 + (a1 - a0) * i / n), z)
    f, w = [], []
    for i in range(n):
        z0, z1 = rise * i / n, rise * (i + 1) / n
        # a tight spiral is split into rings: one twisted quad had a triangle of 56 degrees and stopped a walking body
        rs = [r0, r1] if r0 > 1 else [r0, .7, 1.0, 1.3, 1.65, r1]
        for a, b in zip(rs[:-1], rs[1:]):
            f.append([P(a, i, z0), P(b, i, z0), P(b, i + 1, z1), P(a, i + 1, z1)])
        q = [P(r0, i, z0), P(r1, i, z0), P(r1, i + 1, z1), P(r0, i + 1, z1)]
        f.append([(x, y, z - .35) for x, y, z in q][::-1])
        for r in rails:
            v = [P(r, i, z0), P(r, i + 1, z1), P(r, i + 1, z1 + 1.15), P(r, i, z0 + 1.15)]
            w += [v, v[::-1]]
    e = (a1 - a0) / n * .5          # level strip that meets the landing
    Q = lambda r, a: (r * math.cos(a), r * math.sin(a), rise)
    f.append([Q(r0, a1), Q(r1, a1), Q(r1, a1 + e), Q(r0, a1 + e)])
    G.col_faces(name, f, parent=o)
    if w:
        G.col_faces(name + "_rail", w, parent=o)


@asset("hall", az=-60, el=22)
def stairs_spiral():
    """Tower stair: r 0.3..2.0, 330 deg counter-clockwise from +X, 4 m up. Origin = newel axis."""
    g = GB("stairs_spiral")
    a1 = math.radians(330)
    n = 22
    A.curved_stairs(g, .28, 2.0, 0, a1, 4, n, carpet=False, side="stone_trim", th=.3)
    g.lathe([(.36, 0), (.36, .2), (.30, .28), (.30, 4.9), (.38, 5.0), (.38, 5.12)], "stone_trim", seg=10, cap_top=True)
    g.push((0, 0, 5.12))
    g.lathe([(.08, 0), (.17, .12), (.17, .24), (0, .36)], "iron", seg=8)
    g.pop()
    A.balustrade(g, A.curve_line(1.88, math.radians(8), a1, 4 - .09, n, .09), stone=False, posts=(True, True))
    o = g.obj()
    ring_ramp("stairs_spiral", .3, 2.0, -.08, a1 - .08, 4, 22, o, (1.88,))
    G.col_cyl("stairs_spiral_newel", 0, 0, .68, 0, 5, parent=o)        # wider than the post: keeps bodies off the steep inner steps
    G.empty("MARK_stair_bottom", (1.15, -.8, 0), math.pi, o)
    G.empty("MARK_stair_top", (1.15 * math.cos(a1 + .3), 1.15 * math.sin(a1 + .3), 4), a1 + math.pi, o)
    return [o]


def grand(name, sgn):
    g = GB(name)
    a1 = math.radians(100) * sgn
    n = 22
    A.curved_stairs(g, 3.0, 5.4, 0, a1, 4, n, th=.45)
    for r in (3.14, 5.26):
        A.balustrade(g, A.curve_line(r, .02 * sgn, a1, 4 - .1, n, .1), stone=True)
    o = g.obj()
    P = [ring_ramp(name, 3.0, 5.4, -.04 * sgn, a1 - .04 * sgn, 4, 22, o, (3.14, 5.26))]
    if sgn < 0:
        for c in o.children:
            c.data.flip_normals()
    G.empty("MARK_stair_bottom", (4.2, -.8 * sgn, 0), math.pi if sgn > 0 else 0, o)
    G.empty("MARK_stair_top", (4.2 * math.cos(a1 + .2 * sgn), 4.2 * math.sin(a1 + .2 * sgn), 4), a1, o)
    return [o]


make("stairs_grand_left", "hall", lambda: grand("stairs_grand_left", 1), az=-60, el=22)
make("stairs_grand_right", "hall", lambda: grand("stairs_grand_right", -1), az=60, el=22)


# ---------------------------------------------------------------- round tower room (bedroom, 12 sides, apothem 4.5)
R9 = 4.5
SIDE9 = 2 * R9 * math.tan(math.pi / 12)
make("wall_r9_plain", "bedroom", lambda: wall("wall_r9_plain", SIDE9, 4))
make("wall_r9_window", "bedroom", lambda: wall_window("wall_r9_window", SIDE9, 4, 1.3, .8, 2.4, 1.1))


@asset("bedroom")
def wall_r9_door():
    return wall_door("wall_r9_door", SIDE9, 4)


def poly_floor(name, n, ap, m, thick=.3):
    g = GB(name)
    r = ap / math.cos(math.pi / n)
    P = [(r * math.cos(2 * math.pi * (i + .5) / n), r * math.sin(2 * math.pi * (i + .5) / n)) for i in range(n)]
    g.face([(x, y, 0) for x, y in P], m)
    o = g.obj()
    g2 = GB(name)
    g2.prism(P, "z", -thick, 0, "black")
    G._col(g2, name, o)
    return [o]


make("floor_round9", "bedroom", lambda: poly_floor("floor_round9", 12, R9 + .02, "wood_plank"), el=40)


@asset("bedroom", az=0, el=-35)
def roof_round9():
    """Tent ceiling with beams for the round room; sits on 4 m walls (origin at the wall tops)."""
    g = GB("roof_round9")
    r = R9 / math.cos(math.pi / 12)
    n = 12
    H = 3.2
    for i in range(n):
        a, b = 2 * math.pi * (i + .5) / n, 2 * math.pi * (i + 1.5) / n
        pa, pb = (r * math.cos(a), r * math.sin(a), 0), (r * math.cos(b), r * math.sin(b), 0)
        g.face([pb, pa, (0, 0, H)], "wood_plank", uvs=[(1.2, 0), (0, 0), (.6, 2.7)])
        A.sweep_rect(g, [(pa[0] * .99, pa[1] * .99, 0), (0, 0, H)], .18, .22, "wood_dark", dz=-.2)
        A.sweep_rect(g, [(pa[0] * .55, pa[1] * .55, H * .45), (pb[0] * .55, pb[1] * .55, H * .45)], .14, .18, "wood_dark", dz=-.16)
    g.push((0, 0, H - .6))
    g.lathe([(0, 0), (.2, .1), (.2, .6)], "wood_dark", seg=8)
    g.pop()
    return [g.obj()]


# ---------------------------------------------------------------- greenhouse
@asset("greenhouse", az=-20, el=14)
def greenhouse_shell():
    """12-sided iron and glass dome, 14 m across; the door bay is on the -Y side. Low stone wall, gothic iron bays."""
    n, ap = 12, 7.0
    side = 2 * ap * math.tan(math.pi / n)
    root = G.empty("greenhouse_shell")
    g, gg = GB("greenhouse_frame"), GB("greenhouse_glass")
    H = 4.2
    door = 0
    for i in range(n):
        rz = 2 * math.pi * i / n
        for q in (g, gg):
            q.push(rz=rz)
        # wall frame: bay centre at y = -ap, looking out to -Y
        hw = side / 2
        dr = i == door
        if not dr:
            for q in (g,):
                q.box((-hw, -ap - .15, 0), (hw, -ap + .2, .9), "stone_wall", skip="zxX", top="stone_trim")
                q.box((-hw, -ap - .2, .9), (hw, -ap + .25, 1.0), "stone_trim", skip="xX")
        z0 = 0 if dr else 1.0
        for x in ((-hw + .05, hw - .05) if not dr else (-hw + .05, -1.0, 1.0, hw - .05)):
            g.box((x - .05, -ap - .05, z0), (x + .05, -ap + .05, H), "iron", skip="z")
        g.box((-hw, -ap - .07, H - .08), (hw, -ap + .07, H + .08), "iron", skip="xX")
        if not dr:
            for k in (-1, 0, 1):
                x = k * side / 3
                g.push((x, -ap, 0))
                A.bar_path(g, arch_pts(side / 3, 2.7, 1.0, 4), .05, -.03, .03, "iron")
                g.pop()
                if k < 1:
                    x += side / 6
                    g.box((x - .03, -ap - .03, 1), (x + .03, -ap + .03, H), "iron", skip="zZ")
            g.box((-hw, -ap - .025, 1.95), (hw, -ap + .025, 2.0), "iron", skip="xX")
            gg.face([(-hw, -ap, 1), (hw, -ap, 1), (hw, -ap, H), (-hw, -ap, H)], "glass_pane", uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
        else:
            g.push((0, -ap, 0))
            A.bar_path(g, arch_pts(2.0, 2.4, 1.2, 6), .09, -.06, .06, "iron")
            g.pop()
            gg.face([(-hw, -ap, 3.6), (hw, -ap, 3.6), (hw, -ap, H), (-hw, -ap, H)], "glass_pane", uvs=[(0, 0), (1, 0), (1, .3), (0, .3)])
            for s in (-1, 1):
                a, b = sorted((s * 1.0, s * hw))
                g.box((a, -ap - .15, 0), (b, -ap + .2, .9), "stone_wall", top="stone_trim", skip="z")
                gg.face([(a, -ap, .9), (b, -ap, .9), (b, -ap, 3.6), (a, -ap, 3.6)], "glass_pane", uvs=[(0, 0), (.3, 0), (.3, 1), (0, 1)])
        # dome rings and panes
        prev = (ap, H)
        for k in range(1, 6):
            t = math.pi / 2 * k / 6
            cur = (ap * math.cos(t) + (.0), H + 4.6 * math.sin(t))
            w0, w1 = prev[0] * math.tan(math.pi / n), cur[0] * math.tan(math.pi / n)
            q = [(-w0, -prev[0], prev[1]), (w0, -prev[0], prev[1]), (w1, -cur[0], cur[1]), (-w1, -cur[0], cur[1])]
            gg.face(q, "glass_pane", uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
            A.sweep_rect(g, [q[3], q[2]], .06, .07, "iron", dz=-.035, caps=False)
            A.sweep_rect(g, [q[0], q[3]], .09, .11, "iron", dz=-.055, caps=False)
            A.sweep_rect(g, [((q[0][0] + q[1][0]) / 2, q[0][1], q[0][2]), ((q[2][0] + q[3][0]) / 2, q[2][1], q[2][2])], .04, .05,
                         "iron", dz=-.025, caps=False)
            prev = cur
        for q in (g, gg):
            q.pop()
    top = H + 4.6 * math.sin(math.pi / 2 * 5 / 6)
    r = ap * math.cos(math.pi / 2 * 5 / 6) / math.cos(math.pi / n)
    g.push((0, 0, top), rz=math.pi / 12)
    g.lathe([(r + .05, -.08), (r + .05, .1), (r - .2, .15)], "iron", seg=12)
    g.lathe([(r - .1, .1), (r - .15, .8), (r * .4, 1.5), (.08, 2.0), (.05, 2.9), (0, 3.2)], "roof_slate", seg=12, smooth=False)
    g.pop()
    o = g.obj(parent=root)
    gg.obj(parent=root)
    for i in range(n):
        rz = 2 * math.pi * i / n
        c = GB("w")
        c.push(rz=rz)
        if i == door:
            c.box((-side / 2, -ap - .15, 0), (-1, -ap + .2, 5), "black")
            c.box((1, -ap - .15, 0), (side / 2, -ap + .2, 5), "black")
        else:
            c.box((-side / 2, -ap - .15, 0), (side / 2, -ap + .2, 5), "black")
        c.pop()
        G._col(c, "greenhouse_wall_%d" % i, root)
    G.empty("MARK_door_in", (0, -ap + 1.4, 0), math.pi, root)
    G.empty("MARK_door_out", (0, -ap - 1.4, 0), 0, root)
    G.lamp("moon", (0, 0, 7.5), 260, G.MOON, 15, True, 0, root)
    return [root]


make("floor_round14", "greenhouse", lambda: poly_floor("floor_round14", 12, 7.0, "floor_flag"), el=40)


# ---------------------------------------------------------------- small procedural pieces
@asset("library")
def ladder():
    """Library ladder, 3.4 m, leaning to +Y."""
    g = GB("ladder")
    H, lean = 3.4, .75
    for x in (-.24, .24):
        A.sweep_rect(g, [(x, 0, 0), (x, lean, H)], .06, .09, "wood_dark")
    for i in range(10):
        t = (i + .8) / 10.5
        g.tube([(-.24, lean * t, H * t + .04), (.24, lean * t, H * t + .04)], .022, "wood_plank", seg=6)
    for x in (-.24, .24):
        g.tube([(x, lean - .02, H), (x, lean + .08, H + .1), (x, lean + .2, H + .02)], .018, "brass", seg=5)
    o = g.obj()
    G.col_faces("ladder", [[(-.27, 0, 0), (.27, 0, 0), (.27, lean, H), (-.27, lean, H)], [(-.27, lean, H), (.27, lean, H), (.27, 0, 0), (-.27, 0, 0)]], parent=o)
    return [o]


@asset("forge")
def chain_2():
    """2 m hanging chain; pivot at the top. Node ANIM_sway_* may be swung by code."""
    g = GB("ANIM_sway_chain")
    n = 20
    for i in range(n):
        z = -(i + .5) * .1
        pts = []
        for k in range(9):
            a = 2 * math.pi * k / 8
            u, v = .032 * math.cos(a), .062 * math.sin(a)
            pts.append((u, 0, z + v) if i % 2 else (0, u, z + v))
        g.tube(pts, .010, "iron", seg=4, caps=False)
    return [g.obj()]


@asset("forge")
def chain_hook():
    g = GB("ANIM_sway_hook")
    for i in range(12):
        z = -(i + .5) * .1
        g.tube([((.032 * math.cos(2 * math.pi * k / 8), 0, z + .062 * math.sin(2 * math.pi * k / 8)) if i % 2 else
                 (0, .032 * math.cos(2 * math.pi * k / 8), z + .062 * math.sin(2 * math.pi * k / 8))) for k in range(9)], .010, "iron", seg=4, caps=False)
    pts = [(0, 0, -1.2), (0, 0, -1.35)] + [(.09 * math.sin(a), 0, -1.44 - .09 * math.cos(a) + .09) for a in ()] + \
          [(-.09 + .09 * math.cos(a), 0, -1.35 - .11 * math.sin(a)) for a in [math.pi * k / 6 for k in range(1, 7)]] + [(-.19, 0, -1.29)]
    g.tube(pts, [.018] * (len(pts) - 1) + [.004], "iron", seg=6)
    return [g.obj()]


@asset("bedroom")
def rifle_brackets():
    """Two iron hooks on a board for the rifle; pivot on the wall plane. MARK_rifle = where the rifle lies (muzzle to +X)."""
    g = GB("rifle_brackets")
    g.box((-.55, -.04, -.12), (.55, 0, .12), "wood_dark", skip="Y", rot=True)
    for x in (-.4, .4):
        g.box((x - .05, -.06, -.1), (x + .05, -.04, .1), "iron", skip="Y")
        g.tube([(x, -.05, -.05), (x, -.17, -.05), (x, -.21, -.02), (x, -.22, .06)], .016, "iron", seg=6)
    o = g.obj()
    G.empty("MARK_rifle", (0, -.14, 0), 0, o)
    return [o]


@asset("hall")
def pedestal():
    g = GB("pedestal")
    g.box((-.75, -.75, 0), (.75, .75, .16), "stone_trim", skip="z")
    g.box((-.68, -.68, .16), (.68, .68, .26), "stone_trim", skip="z")
    g.box((-.58, -.58, .26), (.58, .58, .95), "stone_wall", skip="zZ")
    g.box((-.68, -.68, .95), (.68, .68, 1.1), "stone_trim")
    o = g.obj()
    G.col_box("pedestal", (-.72, -.72, 0), (.72, .72, 1.1), parent=o)
    G.empty("MARK_pedestal", (0, 0, 1.1), 0, o)
    return [o]


@asset("hall")
def brazier():
    """Iron fire bowl on three legs; the player lights it (INT_light_*). Hide FLAME_/LIGHT_ until lit."""
    g = GB("INT_light_brazier")
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 2
        c, s = math.cos(a), math.sin(a)
        g.tube([(.38 * c, .38 * s, 0), (.26 * c, .26 * s, .3), (.2 * c, .2 * s, .62), (.34 * c, .34 * s, .92)], .024, "iron", seg=6)
    g.push((0, 0, .32))
    g.lathe([(.245, 0), (.265, .02), (.245, .04)], "iron", seg=12)
    g.pop()
    g.lathe([(0, .72), (.2, .74), (.34, .86), (.4, 1.0), (.43, 1.0), (.43, .97)], "iron", seg=14)
    g.lathe([(.4, 1.0), (.33, .9), (0, .9)], "iron", seg=14)
    coal = GB("coals")
    import random
    rnd = random.Random(4)
    for i in range(14):
        a, r = rnd.uniform(0, 6.28), .27 * math.sqrt(rnd.random())
        g.push((r * math.cos(a), r * math.sin(a), .93), rz=a, rx=rnd.uniform(-.5, .5))
        s = rnd.uniform(.05, .09)
        g.box((-s, -s, -s * .7), (s, s, s * .7), "coal")
        g.pop()
    coal.bm.free()
    g.mats = [G.tex_material("M_coal", color=(.02, .015, .015), rough=1) if m == "coal" else m for m in g.mats]
    o = g.obj()
    G.flames("FLAME_brazier", [(0, 0, .92, .95), (.13, .08, .9, .6), (-.12, -.05, .9, .65)], parent=o)
    G.lamp("brazier", (0, 0, 1.45), 130, (1, .55, .22), 10, False, 0, o)
    G.col_cyl("brazier", 0, 0, .42, 0, 1.05, parent=o)
    return [o]


# ---------------------------------------------------------------- added in task3: pieces the level layouts needed
def wall_arch_wide(name, m):
    """4 m wall with a round passage 3.4 m wide and 3.65 m high: the third-person camera fits through."""
    g = GB(name)
    w, h, ow = 4, 4, 3.4
    pts = round_pts(ow, 1.95, 12)
    A.wall_open(g, -w / 2, w / 2, 0, h, 0, T, pts, 0, m, off=((w / 2) % 2, 0))
    path = [(ow / 2, 0)] + pts + [(-ow / 2, 0)]
    A.arch_frame(g, path, .24, 0, .09, seed=14)
    A.arch_frame(g, path, .24, T, .07, seed=15, back=True)
    g.box((-ow / 2, 0, 0), (ow / 2, T, .015), "stone_trim", skip="z")
    o = g.obj()
    G.col_box(name + "_l", (-w / 2, 0, 0), (-ow / 2, T, h), parent=o)
    G.col_box(name + "_r", (ow / 2, 0, 0), (w / 2, T, h), parent=o)
    G.col_box(name + "_t", (-ow / 2, 0, 3.4), (ow / 2, T, h), parent=o)
    return [o]


make("wall_arch_wide_4x4", "hall", lambda: wall_arch_wide("wall_arch_wide_4x4", "stone_wall"))
make("wall_arch_wide_cellar_4x4", "forge", lambda: wall_arch_wide("wall_arch_wide_cellar_4x4", "stone_cellar"))


def vault_ab(name, a, b, rise, m, pointed, n, rib_w):
    g = GB(name)
    A.cross_vault(g, a, b, rise, m, pointed=pointed, rib_w=rib_w, n=n)
    return [g.obj()]


make("vault_24x6", "hall", lambda: vault_ab("vault_24x6", 24, 6, 4.0, "stone_wall", True, 16, .34), az=-30, el=-28)
make("cellar_vault_8x4", "forge", lambda: vault_ab("cellar_vault_8x4", 8, 4, 1.7, "stone_cellar", False, 12, .24), az=-30, el=-28)
make("gallery_1", "hall", lambda: gallery("gallery_1", 1), el=-12)


@asset("hall", az=-30)
def gallery_end_2_left():
    """gallery_end_2 mirrored: the closing rail is on the left (local -X)."""
    objs = gallery("gallery_end_2_left", 2, corner=True)
    from mathutils import Matrix
    for o in [objs[0]] + list(objs[0].children):
        o.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
        o.data.flip_normals()
    return objs


make("stairs_4x2_cellar", "forge", lambda: stairs("stairs_4x2_cellar", 4, 2, 3.5, 12, rails=False, m="stone_cellar"), az=-40, el=18)


@asset("hall", az=-20, el=28)
def hall_landing():
    """Landing between the two grand stairs (centres at x = +-4, y = -0.0 here). Origin = middle of the back edge, floor level;
    it touches the gallery behind it (back edge y = 0) and hangs over the cellar passage. Deck to y = -2.45."""
    g = GB("hall_landing")
    cx, cy = 4.0, -5.4                       # centre of the right staircase; the outer radius touches y = 0
    a = math.radians(100)
    p0 = (cx + 3.0 * math.cos(a), cy + 3.0 * math.sin(a))
    p1 = (cx + 5.4 * math.cos(a), cy + 5.4 * math.sin(a))
    P = [(-p0[0], p0[1]), (p0[0], p0[1]), (p1[0], p1[1]), (cx, 0), (-cx, 0), (-p1[0], p1[1])]
    g.prism(P, "z", -.34, 0, "stone_trim")
    e = .006
    g.face([(x, y, e) for x, y in P], "floor_checker")
    A.balustrade(g, [(-p0[0] + .15, p0[1] + .14, 0), (p0[0] - .15, p0[1] + .14, 0)], stone=True, posts=(False, False))
    for s in (-1, 1):                        # square piers under the front corners, corbelled
        x = s * (p0[0] - .55)
        y = p0[1] + .45
        g.box((x - .42, y - .42, -4), (x + .42, y + .42, -3.6), "stone_trim", skip="z")
        g.box((x - .32, y - .32, -3.6), (x + .32, y + .32, -.75), "stone_wall", skip="zZ")
        g.box((x - .40, y - .40, -.75), (x + .40, y + .40, -.55), "stone_trim")
        g.box((x - .48, y - .48, -.55), (x + .48, y + .48, -.34), "stone_trim", skip="Z")
    o = g.obj()
    G.col_faces("hall_landing", [[(x, y, 0) for x, y in P], [(x, y, -.34) for x, y in P][::-1]], parent=o)
    G.col_box("hall_landing_rail", (-p0[0], p0[1], 0), (p0[0], p0[1] + .25, 1.15), parent=o)
    for s, nm in ((-1, "l"), (1, "r")):
        x = s * (p0[0] - .55)
        G.col_box("hall_landing_pier_" + nm, (x - .4, p0[1] + .05, -4), (x + .4, p0[1] + .85, -.34), parent=o)
    return [o]


@asset("library", az=-60, el=25)
def spiral_landing():
    """Joins the top of stairs_spiral (same origin and yaw, placed at the base + 4 m) to a deck edge at local x = 2."""
    g = GB("spiral_landing")
    a = math.radians(330)
    P = [(.30, 1.0), (.30, -.17), (1.95 * math.cos(a), 1.95 * math.sin(a)), (2.0, -1.0), (2.0, 1.0)]
    g.prism(P, "z", -.14, 0, "wood_dark")
    g.face([(x, y, .004) for x, y in P], "wood_plank")
    A.balustrade(g, [(.42, .92, 0), (1.92, .92, 0)], stone=False, posts=(True, True))
    A.balustrade(g, [(.40, .10, 0), (.40, .85, 0)], stone=False, posts=(False, False))
    o = g.obj()
    G.col_faces("spiral_landing", [[(x, y, 0) for x, y in P], [(x, y, -.14) for x, y in P][::-1]], parent=o)
    G.col_box("spiral_landing_rail", (.3, .84, 0), (2.0, 1.0, 1.15), parent=o)
    G.col_box("spiral_landing_rail2", (.3, .05, 0), (.45, 1.0, 1.15), parent=o)
    return [o]


@asset("forge", az=0, el=30)
def hearth_ring():
    """Low stone ring with embers for the big cauldron (inner radius 1.0)."""
    import random
    rnd = random.Random(9)
    g = GB("hearth_ring")
    n = 16
    for i in range(n):
        a0, a1 = 2 * math.pi * (i + .03) / n, 2 * math.pi * (i + .97) / n
        h = .2 + rnd.uniform(-.02, .03)
        r0, r1 = 1.0 + rnd.uniform(-.03, .03), 1.42 + rnd.uniform(-.04, .04)
        P = [(r0 * math.cos(a0), r0 * math.sin(a0)), (r1 * math.cos(a0), r1 * math.sin(a0)),
             (r1 * math.cos(a1), r1 * math.sin(a1)), (r0 * math.cos(a1), r0 * math.sin(a1))]
        g.prism(P, "z", 0, h, "stone_trim", caps=(True, False))
    g.face([(1.02 * math.cos(2 * math.pi * k / 16), 1.02 * math.sin(2 * math.pi * k / 16), .03) for k in range(16)], "black")
    coal = G.tex_material("M_coal", color=(.02, .015, .015), rough=1)
    ember = G.tex_material("M_ember", color=(.10, .02, .01), rough=1)
    b = G.principled(ember)
    b.inputs["Emission Color"].default_value = (1.0, .22, .03, 1)
    b.inputs["Emission Strength"].default_value = 2.2
    for i in range(60):
        r, a = rnd.uniform(.45, .95), rnd.uniform(0, 6.28)
        g.push((r * math.cos(a), r * math.sin(a), .07), rz=a, rx=rnd.uniform(-.5, .5))
        s = rnd.uniform(.05, .11)
        g.box((-s, -s, -s * .7), (s, s, s * .7), coal if rnd.random() < .6 else ember)
        g.pop()
    o = g.obj()
    G.col_cyl("hearth_ring", 0, 0, 1.42, 0, .2, seg=12, parent=o)
    return [o]


@asset("hall", az=0, el=5)
def rune_seal():
    """Glowing seal in front of a locked door (door 1.6 x 2.75 m). Origin = the wall module's origin; hide it when the door opens."""
    g = GB("ANIM_seal_rune")
    m = G.tex_material("M_rune_seal", color=(.01, .02, .05), rough=1, double=True)
    b = G.principled(m)
    b.inputs["Emission Color"].default_value = (.22, .55, 1.0, 1)
    b.inputs["Emission Strength"].default_value = 3.0
    y, cz = -.17, 1.5
    C = lambda r, k, n, p=0: (r * math.cos(2 * math.pi * k / n + p), cz + r * math.sin(2 * math.pi * k / n + p))
    for r, w in ((.66, .035), (.50, .02)):
        A.bar_path(g, [C(r, k, 28) for k in range(28)][::-1], w, y - .008, y + .008, m, closed=True)
    for sq in (0, 1):                        # eight-pointed star and a crescent moon inside it
        q = [C(.49, k, 4, sq * math.pi / 4) for k in range(4)]
        A.bar_path(g, q[::-1], .022, y - .006, y + .006, m, closed=True)
    A.bar_path(g, [(.19 * math.cos(t), cz + .19 * math.sin(t)) for t in [math.radians(60 + 24 * k) for k in range(11)]][::-1], .03,
               y - .006, y + .006, m)
    A.bar_path(g, [(.09 + .15 * math.cos(t), cz + .15 * math.sin(t)) for t in [math.radians(90 + 18 * k) for k in range(11)]][::-1], .02,
               y - .006, y + .006, m)
    glyph = [[(-.5, -1), (-.5, 1), (.5, .3)], [(0, -1), (0, 1)], [(-.5, 1), (.5, 0), (-.5, -1)], [(-.5, -1), (0, 1), (.5, -1)],
             [(-.5, 1), (.5, 1), (-.5, -1), (.5, -1)], [(.5, 1), (-.4, .2), (.5, -.2), (-.4, -1)]]
    for k in range(12):
        p = 2 * math.pi * k / 12
        cxr, czr = C(.58, k, 12)
        pts = [(cxr + .045 * (u * math.sin(p) + v * math.cos(p) * .8), czr + .045 * (-u * math.cos(p) + v * math.sin(p) * .8))
               for u, v in glyph[k % 6]]
        A.bar_path(g, pts, .012, y - .006, y + .006, m)
    o = g.obj()
    G.lamp("seal", (0, -.55, cz), 16, (.35, .62, 1), 3.5, False, 0, o)
    return [o]


# ---------------------------------------------------------------- stage 2: swamp walks, the ritual circle, the observatory, the mother's room
def boardwalk(name, L, W=1.8, broken=False, rail=True, posts=True):
    """Planks over the swamp along Y, top at z 0.30, posts 2.2 m deep. Origin = middle, ground (water) level = 0."""
    import random
    rnd = random.Random(name)
    g = GB(name)
    n = round(L / .27)
    for i in range(n):
        y = -L / 2 + (i + .5) * L / n
        if broken and (i in (n // 2 - 2, n // 2, n // 2 + 1) or i == n // 2 + 4):
            continue
        w = W / 2 + rnd.uniform(-.10, .12)
        g.push((rnd.uniform(-.05, .05), y, .27 + rnd.uniform(-.012, .012)), rz=rnd.uniform(-.03, .03), rx=rnd.uniform(-.03, .03), ry=rnd.uniform(-.015, .015))
        if broken and abs(i - n / 2) < 5:             # splintered ends
            w0, w1 = (w, w * rnd.uniform(-.1, .5)) if rnd.random() < .5 else (w * rnd.uniform(-.1, .5), w)
        else:
            w0 = w1 = w
        g.box((-w0, -.115, -.03), (w1, .115, .03), "wood_plank", rot=True)
        g.pop()
    for x in (-W / 2 + .25, W / 2 - .25):
        g.box((x - .06, -L / 2, .10), (x + .06, L / 2, .235), "wood_dark", rot=True)
    if posts:
        k = max(2, round(L / 2) + 1)
        for i in range(k):
            y = -L / 2 + .2 + i * (L - .4) / (k - 1)
            for x in (-W / 2 - .02, W / 2 + .02):
                h = rnd.uniform(.38, .5) if not rail or x > 0 else rnd.uniform(1.05, 1.2)
                lean = rnd.uniform(-.05, .05)
                g.tube([(x + lean, y, -2.2), (x, y, .2), (x - lean * .4, y, h)], [.10, .085, .075], "wood_dark", seg=6)
            g.box((-W / 2 - .05, y - .05, .02), (W / 2 + .05, y + .05, .11), "wood_dark", rot=True)
        if rail:
            x = -W / 2 - .02
            pts = [(x, -L / 2 + .2 + t * (L - .4), .98 - .16 * math.sin(math.pi * ((t * (k - 1)) % 1))) for t in [j / 16 for j in range(17)]]
            g.tube(pts, .022, "wood_dark", seg=4)
    o = g.obj()
    G.vcol(o, wet)
    if broken:
        G.col_box(name + "_a", (-W / 2, -L / 2, .0), (W / 2, -.55, .30), parent=o)
        G.col_box(name + "_b", (-W / 2, .85, .0), (W / 2, L / 2, .30), parent=o)
    else:
        G.col_box(name, (-W / 2, -L / 2, .0), (W / 2, L / 2, .30), parent=o)
    if rail:
        G.col_box(name + "_rail", (-W / 2 - .08, -L / 2, .3), (-W / 2 + .02, L / 2, 1.0), parent=o)
    return [o]


def wet(P, N):
    """Old grey wood, green and dark towards the water."""
    import numpy as np
    k = np.clip((P[:, 2] + .5) / .8, 0, 1)[:, None]
    n = .82 + .18 * np.sin(P[:, 1:2] * 7.3 + np.sin(P[:, 0:1] * 5))
    return (np.array([[.20, .27, .18]]) * (1 - k) + np.array([[.56, .66, .60]]) * k) * n


make("boardwalk_4", "swamp", lambda: boardwalk("boardwalk_4", 4), az=35, el=25)
make("boardwalk_2", "swamp", lambda: boardwalk("boardwalk_2", 2, rail=False), az=35, el=25)
make("boardwalk_broken_4", "swamp", lambda: boardwalk("boardwalk_broken_4", 4, broken=True, rail=False), az=35, el=25)


@asset("swamp", az=35, el=30)
def boardwalk_deck():
    """A 3.2 m platform: crossings, corners, a place for a lamp."""
    o = boardwalk("boardwalk_deck", 3.2, W=3.2, rail=False)
    return o


@asset("swamp", az=35, el=25)
def boardwalk_ramp():
    """From the walk (at +Y, top 0.30) down to the ground (at -Y)."""
    g = GB("boardwalk_ramp")
    for i in range(6):
        y = -.8 + (i + .5) * 1.6 / 6
        z = .27 * (i + .5) / 6
        g.push((0, y, z), rx=.165, rz=.02 * (-1) ** i)
        g.box((-.88, -.12, -.03), (.88, .12, .03), "wood_plank", rot=True)
        g.pop()
    o = g.obj()
    G.vcol(o, wet)
    G.col_faces("boardwalk_ramp", [[(-.9, -.85, 0), (.9, -.85, 0), (.9, .8, .30), (-.9, .8, .30)], [(-.9, .8, .30), (.9, .8, .30), (.9, -.85, 0), (-.9, -.85, 0)]], parent=o)
    return [o]


def glow_mat(name, col, k):
    m = G.tex_material(name, color=(.01, .02, .05), rough=1, double=True)
    b = G.principled(m)
    b.inputs["Emission Color"].default_value = (*col, 1)
    b.inputs["Emission Strength"].default_value = k
    return m


@asset("heart,mother", az=0, el=48)
def ritual_circle():
    """Stone disc 5 m with carved rings; ANIM_ritual_ring / _star / _glyphs glow and turn when the ritual runs. MARK_shard_1..4 = sockets of the shards."""
    g = GB("ritual_circle")
    R0 = 2.5
    g.lathe([(R0 + .12, -.3), (R0 + .12, .03), (R0, .10), (R0 - .35, .10), (R0 - .40, .07), (1.62, .07), (1.58, .10), (1.30, .10), (1.26, .07), (0, .07)], "stone_trim", seg=40, smooth=False)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        g.push((2.14 * math.cos(a), 2.14 * math.sin(a), .07), rz=a)
        g.lathe([(.26, 0), (.24, .20), (.15, .26), (.17, .34), (.12, .36), (.09, .30), (0, .30)], "stone_ext", seg=8, smooth=False)
        g.pop()
    o = g.obj()
    for k in range(3):                              # rises in small steps, as the dais under it does
        G.col_cyl("ritual_circle_%d" % k, 0, 0, R0 + .1 - .22 * k, -.3, .03 * (k + 1), seg=20, parent=o)
    m = glow_mat("M_ritual", (.30, .62, 1.0), 2.6)

    def ring(gg, r, w, n=48, z=.112):
        for i in range(n):
            a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
            gg.face([((r - w) * math.cos(a), (r - w) * math.sin(a), z), ((r + w) * math.cos(a), (r + w) * math.sin(a), z),
                     ((r + w) * math.cos(b), (r + w) * math.sin(b), z), ((r - w) * math.cos(b), (r - w) * math.sin(b), z)], m, uvs=[(0, 0)] * 4)

    def line(gg, p, q, w, z=.114):
        d = (Vector(q) - Vector(p)).normalized()
        n = Vector((-d.y, d.x)) * w
        a, b = Vector(p), Vector(q)
        gg.face([(*(a - n), z), (*(b - n), z), (*(b + n), z), (*(a + n), z)], m, uvs=[(0, 0)] * 4)
    P = lambda r, a: (r * math.cos(a), r * math.sin(a))
    g = GB("ANIM_ritual_ring")
    ring(g, 2.36, .018)
    ring(g, 2.30, .008)
    ring(g, 1.44, .014)
    g.obj(parent=o, weld=False)
    g = GB("ANIM_ritual_star")
    for i in range(8):                       # an eight-pointed star, the moon in its middle
        line(g, P(1.98, i * math.pi / 4), P(1.98, (i + 3) * math.pi / 4), .012)
    ring(g, .62, .012, 32)
    for i in range(18):
        t0, t1 = [math.radians(50 + 260 * x / 18) for x in (i, i + 1)]
        w0, w1 = [.17 * math.sin(math.pi * x / 18) ** .8 for x in (i, i + 1)]
        g.face([(*P(.45 - w0, t0), .114), (*P(.45, t0), .114), (*P(.45, t1), .114), (*P(.45 - w1, t1), .114)], m, uvs=[(0, 0)] * 4)
    g.obj(parent=o, weld=False)
    g = GB("ANIM_ritual_glyphs")
    glyph = [[(-.5, -1), (-.5, 1), (.5, .3)], [(0, -1), (0, 1)], [(-.5, 1), (.5, 0), (-.5, -1)], [(-.5, -1), (0, 1), (.5, -1)],
             [(-.5, 1), (.5, 1), (-.5, -1), (.5, -1)], [(.5, 1), (-.4, .2), (.5, -.2), (-.4, -1)]]
    for k in range(20):
        a = 2 * math.pi * k / 20
        pts = [((1.86 + .10 * v) * math.cos(a) + .085 * u * math.sin(a), (1.86 + .10 * v) * math.sin(a) - .085 * u * math.cos(a)) for u, v in glyph[k % 6]]
        for p, q in zip(pts, pts[1:]):
            line(g, p, q, .011)
    g.obj(parent=o, weld=False)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        G.empty("MARK_shard_%d" % (k + 1), (2.14 * math.cos(a), 2.14 * math.sin(a), .42), a, o)
    G.lamp("ritual", (0, 0, .7), 30, (.35, .62, 1), 6, False, 0, o)
    return [o]


@asset("observatory", az=20, el=-14)
def roof_dome9():
    """Dome of the round 9 m rooms with an open slit to the sky (at +Y), on 12 ribs. Origin = floor; it sits on 4 m walls."""
    g = GB("roof_dome9")
    r, z0, seg, rows = 4.5 / math.cos(math.pi / 12) + .1, 4.0, 24, 6
    H = 4.4
    at = lambda i, j, k=1.0: (k * r * math.cos(j * math.pi / 2 / rows) * math.sin(2 * math.pi * i / seg), k * r * math.cos(j * math.pi / 2 / rows) * math.cos(2 * math.pi * i / seg),
                              z0 + k * H * math.sin(j * math.pi / 2 / rows))
    for i in range(seg):
        slit = i in (23, 0)
        for j in range(rows):
            if slit and j < rows - 1:
                continue
            a, b, c, d = at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)
            u = [(i / 2, j / 2), ((i + 1) / 2, j / 2), ((i + 1) / 2, (j + 1) / 2), (i / 2, (j + 1) / 2)]
            if j == rows - 1:
                g.face([a, b, c], "wood_dark", uvs=u[:3])
                g.face([at(i + 1, j, 1.04), at(i, j, 1.04), at(i, j + 1, 1.04)], "roof_slate", uvs=u[:3])
            else:
                g.face([a, b, c, d], "wood_dark", uvs=u)
                g.face([at(i + 1, j, 1.04), at(i, j, 1.04), at(i, j + 1, 1.04), at(i + 1, j + 1, 1.04)], "roof_slate", uvs=[u[1], u[0], u[3], u[2]])
    for i in range(0, seg, 2):
        if i:
            g.tube([at(i, j, .985) for j in range(rows + 1)], .07, "wood_dark", seg=5, caps=False)
    for s in (23, 1):
        g.tube([at(s, j, .99) for j in range(rows)], .09, "brass", seg=6)
    g.tube([at(23, rows - 1, .99), at(0, rows - 1, .99), at(1, rows - 1, .99)], .09, "brass", seg=6)
    for k in range(seg):
        g.tube([at(k, 0, .985), at(k + 1, 0, .985)], .08, "brass", seg=5, caps=False)
    o = g.obj()
    G.lamp("moon", (0, 2.6, 7.0), 240, G.MOON, 15, True, 0, o, spot=70, rot=(math.radians(-28), 0, 0))
    b = GB("BEAM_dome")
    for x in (-.5, 0, .5):
        b.face([(x, -.9, .05), (x, .7, .05), (x, 4.1, 5.4), (x, 1.9, 7.9)], "moonbeam", uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    b.obj(parent=o, weld=False)
    return [o]


@asset("mother,heart", az=30, el=28)
def dais_round():
    """Three round steps, 7 m: under the mother's bed or the ritual circle. Top at 0.45."""
    g = GB("dais_round")
    prof = []
    for k in range(3):
        rr = 3.5 - .45 * k
        prof += [(rr, .15 * k), (rr, .15 * k + .11), (rr - .04, .15 * k + .15)]
    g.lathe([(3.5, -.2)] + prof + [(0, .45)], "stone_trim", seg=32, smooth=False)
    o = g.obj()
    for k in range(9):                              # a slope of small steps: a capsule cannot climb 15 cm at once
        G.col_cyl("dais_%d" % k, 0, 0, 3.80 - .15 * k, -.2, .05 * (k + 1), seg=20, parent=o)
    return [o]


@asset("mother", az=-25, el=14)
def night_veil():
    """Black veil of the darkness over the mother's bed: hangs from a ring at 3.4 m, open to the front (-Y). Goes away with her waking (ANIM_veil)."""
    e = GB("night_veil")
    e.lathe([(1.02, 3.36), (1.06, 3.42), (1.02, 3.48), (.98, 3.42), (1.02, 3.36)], "brass", seg=24)
    o = e.obj()
    g = GB("ANIM_veil")
    m = G.tex_material("M_veil", color=(.012, .010, .022), rough=.9, double=True)
    G.principled(m).inputs["Alpha"].default_value = .82
    m.surface_render_method = "BLENDED"
    n, rows = 60, 8
    hp = lambda i, j: (lambda a, f: ((1.0 + .85 * f ** 1.6 + .07 * math.sin(i * 1.9) * f) * math.sin(a) * (1 + .1 * f), -(1.0 + .55 * f ** 1.6 + .07 * math.sin(i * 1.9) * f) * math.cos(a) + .35 * f, 3.40 * (1 - f) + .03 + .05 * f * math.sin(i * 2.7)))(
        math.radians(42) + math.radians(276) * i / n, j / rows)
    for i in range(n):
        for j in range(rows):
            g.face([hp(i, j + 1), hp(i + 1, j + 1), hp(i + 1, j), hp(i, j)], m, uvs=[(i / n, 0), ((i + 1) / n, 0), ((i + 1) / n, 1), (i / n, 1)], smooth=True)
    g.obj(parent=o)
    return [o]


def main():
    only, rend = G.args()
    names = only or list(KIT)
    os.makedirs(PREV, exist_ok=True)
    spath = os.path.join(G.ROOT, "blender", "kit_stats.json")
    stats = json.load(open(spath)) if os.path.exists(spath) else {}
    for n in names:
        G.reset()
        k = KIT[n]
        objs = k["fn"]()
        bpy.context.view_layer.update()
        al = [c for o in objs for c in [o] + list(o.children_recursive)]
        vis = [o for o in al if o.type == "MESH" and not o.hide_render]
        body = [o for o in vis if not o.name.startswith("BEAM")]
        lo, hi = R.bounds(body)
        G.export(os.path.join(OUT, n + ".gltf"), objs)
        stats[n] = dict(group=k["group"], tris=G.tris(al), size=[round(x, 2) for x in (hi - lo)],
                        nodes=[o.name for o in al if o.name.startswith(("INT", "MARK", "LIGHT", "ANIM", "FLAME", "BEAM"))])
        print("KIT %-30s tris %5d size %.2f %.2f %.2f %s" % (n, stats[n]["tris"], *(hi - lo), stats[n]["nodes"]))
        if rend:
            R.mood("studio")
            for l in al:
                if l.type == "LIGHT":
                    l.hide_render = True
            R.render(os.path.join(PREV, n + ".png"), body, res=(480, 480), az=k["az"], el=k["el"], samples=16)
    json.dump({k: stats[k] for k in KIT if k in stats}, open(spath, "w"), indent=1)
    print("DONE kit", len(names))


if __name__ == "__main__":
    main()
