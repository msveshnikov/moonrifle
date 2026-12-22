"""Raw Tripo GLBs -> game props: orient (front -Y), scale, decimate, JPEG textures, emission, flames, lights, collision.

blender -b --factory-startup -P blender/scripts/build_tripo_props.py -- [--only a,b] [--no-render]
Writes assets/props/<name>.gltf + textures/, blender/props.blend, renders/previews/props/<name>.png, props_stats.json
"""
import json
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
import build_selena as bs
import lib_geo as G
import lib_render as R

RAW = os.path.join(G.ROOT, "blender", "tripo", "raw", "props")
OUT = os.path.join(G.ROOT, "assets", "props")
TEX = os.path.join(OUT, "textures")
PREV = os.path.join(R.PREVIEWS, "props")

# hue ranges for emission masks (0..1)
CYAN, BLUE, ORANGE, RED, PURPLE = (0.45, 0.60), (0.48, 0.66), (0.01, 0.17), (0.95, 1.06), (0.68, 0.86)

# name: raw, size=(axis, metres), yaw (deg, on top of +X -> -Y), tris, tex, pivot base|wall|top, squash (depth factor),
#   col: box | none | trunk | hull | parts [(lo, hi) in fractions of the bounds] | cyl
#   emis: [(hue range, min sat, min val, (zlo, zhi) fraction, gain)], estr strength
#   flame: dict(zmin, r, size, max) auto-found candle tips | at: [(fx, fy, fz, size)] fractions of the bounds
#   light: [(kind, fx, fy, fz, watts, radius, bake, colour)]
P = {
    # ---- hall and bedroom
    "bed": dict(size=("d", 2.55), tris=8000, tex=2048, group="bedroom", col=[(0, 0, 0, 1, 1, .34), (0, .92, .3, 1, 1, .8)]),
    "wardrobe": dict(raw="wardrobe_wide", size=("h", 2.5), group="bedroom"),
    "wardrobe_narrow": dict(raw="wardrobe", size=("h", 2.4), group="bedroom"),
    "desk": dict(size=("h", 1.3), group="bedroom", flame=dict(zmin=.86, r=.05, size=.12, max=2, wax=1),
                 light=[("candle", .2, .4, 1.08, 26, 4.5, True, G.WARM)]),
    "chair": dict(size=("h", 1.3), group="bedroom"),
    "nightstand": dict(size=("h", .68), group="bedroom"),
    "candle_trio": dict(size=("h", .42), group="bedroom", col="none", flame=dict(zmin=.7, r=.25, size=.11, max=3, wax=1),
                        light=[("candle", .5, .5, 1.25, 30, 5, True, G.WARM)]),
    "chest": dict(size=("w", 1.0), group="bedroom"),
    "fireplace": dict(size=("h", 2.7), tex=2048, tris=8000, group="bedroom", col="box",
                      at=[(.44, .30, .13, .5), (.56, .32, .13, .42)], light=[("fire", .5, .02, .2, 110, 8, False, (1, .5, .2))]),
    "chandelier": dict(size=("h", 1.9), group="hall", pivot="top", col="none", flame=dict(zmin=.2, zmax=.5, r=.17, size=.15, max=8, wax=1),
                       light=[("chandelier", .5, .5, .3, 160, 13, True, G.WARM)]),
    "candelabrum": dict(size=("h", 1.8), group="hall", col="cyl", flame=dict(zmin=.68, r=.22, size=.15, max=5, wax=1),
                        light=[("candle", .5, .5, 1.05, 60, 7, True, G.WARM)]),
    "fireplace_grand": dict(size=("h", 4.6), tex=2048, tris=8000, group="hall",
                            at=[(.42, .32, .14, .75), (.52, .34, .14, .95), (.60, .32, .14, .65)],
                            light=[("fire", .5, .0, .2, 220, 12, False, (1, .5, .2))]),
    "armor_stand": dict(size=("h", 2.15), tris=6000, group="hall", col="cyl"),
    "armchair": dict(size=("h", 1.35), group="hall"),
    "banner": dict(size=("h", 4.2), group="hall,exterior", pivot="walltop", col="none"),
    "portrait_lord": dict(size=("h", 1.7), group="hall", pivot="wall", col="none", squash=.32, back=1),
    "portrait_lady": dict(size=("h", 1.6), group="hall", pivot="wall", col="none", squash=.35),
    "portrait_mage": dict(size=("h", 1.7), group="hall", pivot="wall", col="none", squash=.32,
                          emis=[(CYAN, .35, .5, (.2, .8), 1.0)], estr=1.5),
    "wall_torch": dict(raw="wall_torch2", size=("h", .75), yaw=-80, group="hall,forge", pivot="wall", col="none",
                       at=[(.5, .30, .84, .5)], light=[("torch", .5, .1, 1.1, 75, 8, True, (1, .55, .22))]),
    "wall_torch_angled": dict(raw="wall_torch", size=("h", .7), yaw=92, group="forge", pivot="wall", col="none",
                              at=[(.5, .1, .8, .45)], light=[("torch", .5, .0, 1.1, 75, 8, True, (1, .55, .22))]),
    "wall_sconce": dict(size=("h", .6), yaw=-53, group="hall,library", pivot="wall", col="none",
                        flame=dict(zmin=.8, r=.2, size=.13, max=1, wax=1),
                        light=[("candle", .5, .3, 1.15, 32, 5.5, True, G.WARM)]),
    "door_leaf": dict(size=("h", 2.95), group="hall", squash=.22, col="box", width=1.92),
    "gargoyle": dict(size=("h", 1.5), group="exterior", tex=1024),
    # ---- forge
    "cauldron": dict(size=("h", 1.1), tex=2048, tris=4000, group="forge", col="cyl",
                     emis=[(ORANGE, .55, .45, (0, .36), 1.0), (BLUE, .12, .55, (.86, 1), .8)], estr=2.2,
                     at=[(.36, .22, .1, .3), (.52, .17, .1, .34), (.66, .22, .1, .3), (.2, .5, .1, .28), (.8, .5, .1, .28)],
                     light=[("cauldron_fire", .5, -.12, .2, 90, 7, False, (1, .45, .15)),
                            ("cauldron_brew", .5, .5, 1.25, 28, 4, False, (.45, .8, 1))]),
    "anvil": dict(size=("h", .95), tex=2048, tris=4000, group="forge", emis=[(CYAN, .5, .4, (0, 1), 1.0)], estr=2.5,
                  light=[("rune", .5, -.2, .55, 8, 2.5, False, (.3, .8, 1))]),
    "bullet_rack": dict(size=("w", .7), group="forge", col="none", emis=[((0, 1.0), .45, .62, (.3, .8), .8)], estr=1.1),
    "potion_shelf": dict(size=("h", 2.0), group="forge", tris=8000, emis=[((.22, .97), .45, .4, (.05, .9), .8)], estr=.8),
    "trophy_shelf": dict(size=("h", 2.0), group="forge", tris=8000),
    "forge_table": dict(size=("w", 2.0), hz=1.2, group="forge", tris=6000, emis=[(CYAN, .5, .4, (.8, 1), .9)], estr=1.2),
    "workbench": dict(size=("h", 1.75), group="forge,greenhouse", tris=6000),
    "table": dict(size=("w", 1.9), hz=.82, group="forge"),
    "barrel": dict(size=("h", 1.0), group="forge", col="cyl"),
    "crystal_cluster": dict(size=("h", .55), group="forge", col="none", tex=512, emis=[(RED, .5, .45, (.2, 1), .9)], estr=1.8,
                            light=[("crystal", .5, .5, .7, 6, 2.5, True, (1, .25, .15))]),
    # ---- greenhouse
    "fire_plant": dict(size=("h", 1.0), group="greenhouse", col="cyl", emis=[((.02, .17), .7, .75, (.55, 1), 1.0)], estr=2.4,
                       light=[("fireflower", .5, .4, 1.0, 14, 3, True, (1, .5, .15))]),
    "burst_pod": dict(size=("h", 1.15), group="greenhouse", col="cyl", emis=[((.72, .93), .2, .72, (.3, 1), 1.0)], estr=1.8,
                      light=[("burstpod", .5, .3, .7, 10, 3, True, (.7, .4, 1))]),
    "fountain": dict(size=("h", 2.7), group="greenhouse", tris=7000, col="cyl"),
    "planter_box": dict(size=("w", 1.9), group="greenhouse"),
    "clay_pots": dict(size=("w", 1.0), group="greenhouse", col="none"),
    "ivy_hanging": dict(size=("w", 2.4), tris=2600, group="greenhouse,exterior,library", pivot="walltop", col="none", double=1),
    "lantern_hanging": dict(size=("h", .95), group="greenhouse,forge,hall", pivot="top", col="none",
                            emis=[(ORANGE, .35, .6, (.1, .65), 1.0)], estr=3.0,
                            light=[("lantern", .5, .5, .3, 55, 7.5, True, G.WARM)]),
    # ---- library
    "bookcase_wide": dict(size=("h", 3.2), group="library", tris=7000),
    "bookshelf": dict(size=("h", 2.6), group="library", tris=6000),
    "lectern": dict(size=("h", 1.35), group="library", emis=[(CYAN, .25, .5, (.7, 1), .8)], estr=1.0),
    "rune_bench": dict(size=("h", 1.0), group="library", tris=6000, emis=[(BLUE, .5, .5, (0, 1), 1.0)], estr=2.0,
                       light=[("rune", .5, .3, 1.25, 12, 3, False, (.35, .7, 1))]),
    "armillary": dict(size=("h", 1.35), group="library,hall", col="cyl"),
    "bust": dict(size=("h", 1.9), group="library"),
    "book_pile": dict(size=("h", .72), group="library"),
    "library_clutter": dict(size=("w", .75), group="library", col="none"),
    "candles_melted": dict(size=("h", .4), group="library,exterior", col="none", tex=512, flame=dict(zmin=.55, r=.12, size=.12, max=5),
                           light=[("candle", .5, .5, 1.3, 26, 4.5, True, G.WARM)]),
    # ---- outside
    "lantern_post": dict(raw="lantern", size=("h", 2.5), group="exterior", col="cyl_thin", emis=[((.03, .17), .3, .5, (.66, .86), 1.0)],
                         estr=3.0, light=[("lantern", .5, .5, .77, 70, 9, True, G.WARM)]),
    "lantern_pillar": dict(raw="lantern", size=("h", 1.25), group="exterior", col="none", cut=.665, emis=[((.03, .17), .3, .5, (0, 1), 1.0)],
                           estr=3.0, light=[("lantern", .5, .5, .5, 80, 10, True, G.WARM)]),
    "tree_fir_low": dict(raw="tree_fir_tall", size=("h", 16.0), tris=1100, tex=512, group="forest", col="none", hsv=(-.03, .7, .8), double=1),
    "tree_pine_low": dict(raw="tree_pine", size=("h", 13.0), tris=1100, tex=512, group="forest", col="none", hsv=(.075, .62, .62), double=1),
    "tree_oak": dict(size=("h", 10.0), tris=6000, group="forest", col="trunk", slab=1),
    "tree_oak_mossy": dict(raw="tree_oak2", size=("h", 11.5), tris=6000, group="forest", col="trunk"),
    "tree_oak_red": dict(size=("h", 9.5), tris=6000, group="forest", col="trunk", double=1),
    "tree_pine": dict(size=("h", 13.0), tris=6000, group="forest", col="trunk", hsv=(.075, .62, .62)),
    "tree_fir": dict(raw="tree_fir_tall", size=("h", 16.0), tris=6000, group="forest", col="trunk", hsv=(-.03, .7, .8), double=1),
    "tree_dead": dict(size=("h", 7.5), rough=.7, tris=6000, group="forest", col="trunk"),
    "fern": dict(size=("w", 1.3), tris=1800, group="forest", col="none", double=1),
    "fern_red": dict(raw="fern", size=("w", 1.2), tris=1800, group="forest", col="none", double=1, hue_set=-.02),
    "bush": dict(raw="fern_bush", size=("w", 1.7), tris=2400, group="forest", col="none", double=1, hsv=(0, .9, 1.7)),
    "rock_moss": dict(size=("w", 2.1), rough=.8, tris=3000, group="forest", col="hull"),
    "cliff_rock": dict(size=("h", 7.0), tris=4000, group="exterior", col="hull", hsv=(-.02, .30, .80), rough=.82),
    "log": dict(size=("w", 4.0), tris=4000, group="forest", col="hull"),
    # ---- stage 2: the thicket (ring 2)
    "giant_tree": dict(weld=1, size=("h", 17.0), tris=8000, tex=2048, group="thicket", col="mesh", col_tris=500, hsv=(0, .70, .80), rough=.75),
    "root_bridge": dict(weld=1, size=("w", 11.0), tris=5000, tex=1024, group="thicket", col="mesh", col_tris=400, hsv=(0, .75, .85), rough=.75, squash=1.15),
    "mushroom_giant": dict(weld=1, size=("h", 3.6), tris=4000, group="thicket", col="mesh", col_tris=220, emis=[((.62, .80), .30, .42, (.42, .97), .55), ((.50, .64), .2, .5, (.1, .7), .9)], estr=1.1,
                           light=[("mushroom", .5, .3, .45, 26, 6, True, (.45, .55, 1))]),
    "mushroom_small": dict(weld=1, size=("w", 1.5), tris=2500, tex=512, group="thicket", col="none", emis=[((.45, .60), .2, .45, (.35, 1), 1.0)], estr=1.5,
                           light=[("mushroom", .5, .3, .9, 8, 3, True, (.35, .8, 1))]),
    "forester_hut": dict(weld=1, size=("h", 7.2), tris=8000, tex=2048, group="thicket", col="mesh", col_tris=420, hsv=(0, .78, .82), emis=[((.04, .17), .5, .62, (.12, .75), 1.0)], estr=2.4,
                         light=[("window", .72, -.10, .45, 60, 8, True, G.WARM)]),
    "root_barrier": dict(weld=1, size=("w", 5.0), tris=6000, group="thicket", col="box", hsv=(0, .8, .8), rough=.7),
    "hollow_log": dict(weld=1, size=("d", 5.5), tris=5000, group="thicket", col="mesh", col_tris=420, hsv=(0, .75, .85), rough=.75),
    # ---- the swamp (ring 3)
    "sunken_house": dict(weld=1, size=("h", 7.0), tris=8000, tex=2048, group="swamp", col="mesh", col_tris=420, hsv=(.01, .62, .72), rough=.6, tilt=(-7, 9), sink=.9),
    "sunken_belfry": dict(weld=1, size=("h", 8.0), tris=6000, group="swamp", col="mesh", col_tris=300, hsv=(0, .72, .78), cut=.075, tilt=(5, -6), sink=.5),
    "reeds": dict(weld=1, size=("h", 2.1), tris=1800, tex=512, group="swamp", col="none", double=1, hsv=(-.01, .75, .72)),
    "willow_dead": dict(weld=1, size=("h", 9.5), tris=7000, group="swamp", col="trunk", double=1, hsv=(0, .60, .80), rough=.7),
    "boat_wreck": dict(weld=1, size=("d", 4.2), tris=4000, group="swamp", col="mesh", col_tris=200, hsv=(0, .8, .85), emis=[((.05, .17), .4, .55, (.62, 1), 1.0)], estr=2.5,
                       light=[("lantern", .5, .75, .85, 30, 6, True, G.WARM)]),
    "skull_lantern": dict(weld=1, size=("h", 2.6), tris=4000, group="swamp,thicket", col="cyl_thin", hsv=(0, .82, .9), emis=[((.15, .40), .12, .5, (.42, .72), 1.0)], estr=2.2,
                          light=[("lantern", .82, .35, .52, 45, 7.5, True, (.72, 1, .45))]),
    # ---- the Heart (ring 4)
    "standing_stone": dict(weld=1, size=("h", 4.6), tris=4000, group="heart", col="hull", emis=[((.40, .62), .10, .48, (.2, 1), 1.0)], estr=2.2, hsv=(0, .7, .85),
                           light=[("rune", .5, -.5, .75, 14, 5, True, (.4, .8, 1))]),
    "stone_gate": dict(weld=1, size=("h", 5.6), tris=5000, group="heart", col="mesh", col_tris=300, hsv=(0, .55, .78)),
    "ruin_wall": dict(weld=1, size=("w", 7.0), tris=6000, group="heart", col="mesh", col_tris=260, hsv=(0, .7, .9)),
    "ruin_arch": dict(weld=1, size=("h", 8.5), tris=7000, group="heart", col="mesh", col_tris=420, hsv=(0, .7, .9)),
    "gravestone": dict(weld=1, size=("h", 1.35), tris=1500, tex=1024, group="heart", hsv=(0, .8, .9)),
    "grave_angel": dict(weld=1, size=("h", 3.4), tris=5000, group="heart", col="cyl", hsv=(0, .5, .85)),
    "tomb": dict(weld=1, size=("d", 2.3), tris=4000, group="heart", hsv=(0, .7, .9)),
    # ---- new rooms of the castle
    "telescope": dict(weld=1, size=("h", 3.4), tris=8000, tex=2048, group="observatory", col="cyl", hsv=(0, .88, .92)),
    "weapon_rack": dict(weld=1, size=("w", 1.9), tris=7000, group="armoury", yaw=90, hsv=(0, .85, .92)),
    "jacket_stand": dict(weld=1, size=("h", 1.95), tris=5000, group="armoury", col="cyl"),
    "sword_bench": dict(weld=1, size=("w", 2.3), tris=6500, group="armoury,forge", yaw=90, hsv=(0, .85, .9), emis=[((.47, .62), .5, .5, (.3, .75), 1.0)], estr=2.0,
                        light=[("rune", .3, .4, .75, 8, 2.5, True, (.35, .7, 1))]),
    "training_dummy": dict(weld=1, size=("h", 1.95), tris=5000, group="armoury", col="cyl_thin", hsv=(0, .85, .95)),
    "potion_table": dict(weld=1, size=("h", 2.0), tris=8000, tex=2048, group="alchemy", yaw=90, hsv=(0, .88, .95), emis=[((.22, .66), .5, .5, (.4, .72), .8), ((.95, 1.03), .7, .5, (.42, .60), .7)], estr=1.0,
                         light=[("brew", .5, .2, .7, 12, 3, True, (.5, .8, 1))]),
    "mother_bed": dict(weld=1, size=("d", 2.5), tris=8000, tex=2048, group="mother", col=[(0, 0, 0, 1, 1, .46), (0, .88, .3, 1, 1, .9)], hsv=(0, .85, .85)),
    "portrait_frame": dict(weld=1, size=("h", 1.7), tris=3500, group="hall,mother", pivot="wall", col="none", squash=.7),
    "crystal_orb": dict(weld=1, size=("h", .75), tris=4000, group="observatory,mother", col="none", emis=[((.50, .70), .4, .25, (.3, 1), .9)], estr=1.6,
                        light=[("orb", .5, .5, .65, 16, 4, False, (.35, .6, 1))]),
    "moon_shard": dict(weld=1, size=("h", .5), tris=2500, group="heart,mother", col="none", emis=[((.45, .62), .25, .4, (0, 1), 1.0)], estr=2.6,
                       light=[("shard", .5, .5, .5, 18, 4, False, (.5, .8, 1))]),
}


def rgb2hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx, mn = a[..., :3].max(-1), a[..., :3].min(-1)
    d = mx - mn + 1e-9
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
    return h, np.where(mx > 0, (mx - mn) / (mx + 1e-9), 0), mx


def hsv2rgb(h, s, v):
    i = np.floor(h * 6)
    f = h * 6 - i
    p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    i = i.astype(int) % 6
    ch = lambda *a: np.choose(i, a)
    return np.stack([ch(v, q, p, p, t, v), ch(t, v, v, q, p, p), ch(p, p, t, v, v, q)], -1)


def pixels(im):
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def save_jpg(a, path, size, q=88):
    h, w = a.shape[:2]
    im = bpy.data.images.new("tmp_save", w, h, alpha=False)
    a = a.copy()
    a[..., 3] = 1
    im.pixels.foreach_set(np.clip(a, 0, 1).astype(np.float32).ravel())
    if w != size:
        im.scale(size, max(1, round(h * size / w)))
    im.filepath_raw = path
    im.file_format = "JPEG"
    im.save(quality=q)
    bpy.data.images.remove(im)


def uv_mask(me, faces, res):
    """Raster of the UV triangles of the given faces."""
    M = np.zeros((res, res), bool)
    uv = me.uv_layers.active.data
    for f in faces:
        L = list(f.loop_indices)
        for k in range(1, len(L) - 1):
            t = np.array([uv[L[0]].uv, uv[L[k]].uv, uv[L[k + 1]].uv]) * res
            x0, y0 = np.floor(t.min(0)).astype(int) - 1
            x1, y1 = np.ceil(t.max(0)).astype(int) + 1
            x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, res), min(y1, res)
            if x1 <= x0 or y1 <= y0:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
            e = [(t[(i + 1) % 3][0] - t[i][0]) * (Y - t[i][1]) - (t[(i + 1) % 3][1] - t[i][1]) * (X - t[i][0]) for i in range(3)]
            m = ((e[0] >= -1) & (e[1] >= -1) & (e[2] >= -1)) | ((e[0] <= 1) & (e[1] <= 1) & (e[2] <= 1))
            M[y0:y1, x0:x1] |= m
    return M


def candle_tips(me, base, c, lo, hi):
    """Local maxima of the mesh above zmin (fraction), optionally only wax-coloured vertices."""
    H = hi.z - lo.z
    co = np.array([v.co for v in me.vertices])
    keep = (co[:, 2] > lo.z + c["zmin"] * H) & (co[:, 2] < lo.z + c.get("zmax", 1.01) * H)
    if c.get("wax"):
        h, w = base.shape[:2]
        wax = np.zeros(len(co), bool)
        uv = me.uv_layers.active.data
        for l in me.loops:
            u = uv[l.index].uv
            p = base[int(u[1] * h) % h, int(u[0] * w) % w]
            wax[l.vertex_index] |= bool(p[:3].min() > .28 and p[:3].max() > .55)
        keep &= wax
    idx = np.where(keep)[0]
    idx = idx[np.argsort(-co[idx, 2])]
    tips = []
    r = c["r"] * max(hi.x - lo.x, hi.y - lo.y)
    for i in idx:
        if all(math.hypot(co[i][0] - t[0], co[i][1] - t[1]) > r for t in tips):
            tips.append(co[i])
        if len(tips) >= c["max"]:
            break
    return [(t[0], t[1], t[2] - .015, c["size"]) for t in tips]


def build(name, c):
    bpy.ops.import_scene.gltf(filepath=os.path.join(RAW, c.get("raw", name) + ".glb"))
    new = list(bpy.context.selected_objects)
    ms = [o for o in new if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ms[0]
    if len(ms) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    W = ob.matrix_world.copy()
    ob.parent = None
    ob.matrix_world = Matrix.Identity(4)
    me = ob.data
    me.transform(Matrix.Rotation(math.radians(-90 + c.get("yaw", 0)), 4, "Z") @ W)
    for o in new:
        if o != ob and o.name in bpy.data.objects:
            bpy.data.objects.remove(o)
    ob.name = me.name = name

    def bb():
        a = np.array([v.co for v in me.vertices])
        return Vector(a.min(0)), Vector(a.max(0))
    lo, hi = bb()
    # source textures
    m = me.materials[0]
    im = {}
    for n in m.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            k = n.image.name.split(".")[0]
            im["rm" if k.endswith("_rm") else "n" if k.endswith("_normal") else "base"] = n.image
    base = pixels(im["base"])
    if c.get("slab"):       # tree_oak stands on a square slab: keep only a round mossy mound under the roots
        bm = bmesh.new()
        bm.from_mesh(me)
        H = hi.z - lo.z
        cx, cy = (lo.x + hi.x) / 2, (lo.y + hi.y) / 2
        kill = [v for v in bm.verts if v.co.z < lo.z + .13 * H and math.hypot(v.co.x - cx, v.co.y - cy) > .30 * (hi.x - lo.x)]
        bmesh.ops.delete(bm, geom=kill, context="VERTS")
        bm.to_mesh(me)
        bm.free()
        z = np.array([v.co.z for v in me.vertices])
        lo = Vector((lo.x, lo.y, lo.z + .035 * H))
    if "cut" in c:          # keep only the part above this fraction of the height
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, lo.z + c["cut"] * (hi.z - lo.z)),
                               plane_no=(0, 0, 1), clear_inner=True)
        bm.to_mesh(me)
        bm.free()
        lo, hi = bb()
    # scale
    ax, val = c["size"]
    d = hi - lo
    s = val / {"h": d.z, "w": d.x, "d": d.y}[ax]
    sx = c["width"] / d.x if "width" in c else s
    ctr = (lo + hi) / 2
    me.transform(Matrix.Diagonal((sx, s * c.get("squash", 1), c["hz"] / d.z if "hz" in c else s, 1)) @ Matrix.Translation((-ctr.x, -ctr.y, -lo.z)))
    lo, hi = bb()
    piv = c.get("pivot", "base")
    off = {"base": (0, 0, 0), "wall": (0, -hi.y, -(lo.z + hi.z) / 2), "walltop": (0, -hi.y, -hi.z), "top": (0, 0, -hi.z)}[piv]
    if c.get("slab"):
        off = (0, 0, 0)
    me.transform(Matrix.Translation(off))
    if "tilt" in c:         # drowned houses lean; sink = how deep the lowest corner goes under the ground
        rx, ry = map(math.radians, c["tilt"])
        me.transform(Matrix.Translation((0, 0, -c.get("sink", 0))) @ Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(ry, 4, "Y"))
    # decimate
    budget = c.get("tris", 4000)
    t0 = G.tris([ob])
    if t0 > budget:
        if c.get("weld"):   # welds the UV seams first and keeps the shading of the full mesh (stage 2)
            bs.decimate(ob, budget)
        else:
            md = ob.modifiers.new("dec", "DECIMATE")
            md.ratio = budget / t0 * .995
            bpy.ops.object.modifier_apply(modifier=md.name)
        me = ob.data
    lo, hi = bb()
    D = hi - lo
    fr = lambda fx, fy, fz: (lo.x + fx * D.x, lo.y + fy * D.y, lo.z + fz * D.z)
    # textures
    os.makedirs(TEX, exist_ok=True)
    size = min(c.get("tex", 1024), im["base"].size[0])
    tp = lambda suf: os.path.join(TEX, name + suf + ".jpg")
    h, sa, v = rgb2hsv(base)
    b2 = base
    if "hsv" in c or "hue_set" in c:
        if "hsv" in c:
            dh, ks, kv = c["hsv"]
            rgb = hsv2rgb((h + dh) % 1, np.clip(sa * ks, 0, 1), np.clip(v * kv, 0, 1))
        else:
            rgb = hsv2rgb((c["hue_set"] + .07 * v) % 1, np.clip(sa * 1.1, 0, 1), np.clip(v * 1.35, 0, 1))
        b2 = np.concatenate([rgb, base[..., 3:]], -1)
    save_jpg(b2, tp(""), size)
    save_jpg(pixels(im["n"]), tp("_n"), min(1024, size))
    rm = pixels(im["rm"])
    if "rough" in c:        # Tripo makes some rock and bark too glossy
        rm[..., 1] = np.maximum(rm[..., 1], c["rough"])
        rm[..., 2] = 0
    save_jpg(rm, tp("_orm"), 512)
    if "emis" in c:
        res = base.shape[0]
        E = np.zeros_like(base)
        for (h0, h1), smin, vmin, (z0, z1), gain in c["emis"]:
            fs = [f for f in me.polygons if lo.z + z0 * D.z <= f.center.z <= lo.z + z1 * D.z]
            hh = np.where(h < h1 - 1, h + 1, h) if h1 > 1 else h
            mk = (hh >= h0) & (hh <= h1) & (sa >= smin) & (v >= vmin) & uv_mask(me, fs, res)
            E[mk, :3] = np.maximum(E[mk, :3], base[mk, :3] * gain)
        save_jpg(E, tp("_e"), 512)
    mt = G.tex_material("P_" + name, tp(""), tp("_n"), tp("_orm"), tp("_e") if "emis" in c else None, c.get("estr", 1.0),
                        double=bool(c.get("double")))
    me.materials.clear()
    me.materials.append(mt)
    for i in im.values():
        bpy.data.images.remove(i)
    bpy.data.materials.remove(m)
    objs = [ob]
    if c.get("back"):       # canvas behind the figure
        g = G.GB(name + "_canvas")
        y = lo.y + .9 * D.y
        x0, x1, z0, z1 = lo.x + .07 * D.x, hi.x - .07 * D.x, lo.z + .05 * D.z, hi.z - .05 * D.z
        g.face([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], "canvas_dark", uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
        g.mats = [G.tex_material("M_canvas_dark", color=(.028, .02, .016), rough=.8)]
        g.obj(parent=ob)
    # flames
    fl = []
    if "flame" in c:
        fl = candle_tips(me, base, c["flame"], lo, hi)
    for fx, fy, fz, sz in c.get("at", []):
        fl.append((*fr(fx, fy, fz), sz))
    if fl:
        G.flames("FLAME_" + name, fl, parent=ob)
    for i, (k, fx, fy, fz, w, r, bake, col) in enumerate(c.get("light", [])):
        G.lamp(k, fr(fx, fy, fz), w, col, r, bake, i, parent=ob)
    # collision
    col = c.get("col", "box")
    if isinstance(col, list):
        for i, b in enumerate(col):
            G.col_box("%s_%d" % (name, i), fr(*b[:3]), fr(*b[3:]), parent=ob)
    elif col == "box":
        G.col_box(name, lo, hi, parent=ob)
    elif col in ("cyl", "cyl_thin"):
        r = .14 if col == "cyl_thin" else .46 * min(D.x, D.y)
        if name == "armillary" or name == "candelabrum":
            r = .22
        G.col_cyl(name, (lo.x + hi.x) / 2, (lo.y + hi.y) / 2, r, lo.z, hi.z, parent=ob)
    elif col == "trunk":
        a = np.array([v.co for v in me.vertices])
        b = a[(a[:, 2] > .02 * D.z) & (a[:, 2] < max(2.0, .18 * D.z)) & (np.hypot(a[:, 0] - np.median(a[a[:, 2] < .1 * D.z, 0]),
                                                                     a[:, 1] - np.median(a[a[:, 2] < .1 * D.z, 1])) < .22 * D.z)]
        cx, cy = np.median(b[:, 0]), np.median(b[:, 1])
        r = float(np.percentile(np.hypot(b[:, 0] - cx, b[:, 1] - cy), 45))
        G.col_cyl(name, cx, cy, max(.25, min(r, 1.6)), lo.z - .5, 4.0, parent=ob)
        c["_trunk"] = (round(float(cx), 2), round(float(cy), 2), round(r, 2))
    elif col == "mesh":     # a rough copy: the hero can go through the arch, over the bridge and into the log
        hm = me.copy()
        hm.name = name + "-colonly"
        hm.materials.clear()
        ho = bpy.data.objects.new(name + "-colonly", hm)
        bpy.context.scene.collection.objects.link(ho)
        ho.parent = ob
        ho.display_type = "WIRE"
        ho.hide_render = True
        w = ho.modifiers.new("w", "WELD")
        w.merge_threshold = .02
        md = ho.modifiers.new("d", "DECIMATE")
        md.ratio = min(1, c.get("col_tris", 300) / G.tris([ob]))
        bpy.context.view_layer.objects.active = ho
        for x in ("w", "d"):
            bpy.ops.object.modifier_apply(modifier=x)
        bpy.context.view_layer.objects.active = ob
    elif col == "hull":
        bm = bmesh.new()
        bm.from_mesh(me)
        r = bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=[v for v in set(r["geom_interior"]) if isinstance(v, bmesh.types.BMVert)], context="VERTS")
        hm = bpy.data.meshes.new(name + "-colonly")
        bm.to_mesh(hm)
        bm.free()
        ho = bpy.data.objects.new(name + "-colonly", hm)
        bpy.context.scene.collection.objects.link(ho)
        ho.parent = ob
        hm.materials.clear()
        md = ho.modifiers.new("d", "DECIMATE")
        md.ratio = min(1, 90 / max(1, G.tris([ob]) and len(hm.polygons)))
        ho.display_type = "WIRE"
        ho.hide_render = True
    G.export(os.path.join(OUT, name + ".gltf"), objs)
    st = dict(raw=c.get("raw", name), tris=G.tris([ob]), size=[round(x, 2) for x in D], pivot=piv, group=c["group"], tex=size,
              flames=len(fl), lights=[l.name.split(".")[0] for l in ob.children_recursive if l.type == "LIGHT"],
              col=col if isinstance(col, str) else "boxes")
    print("PROP %-18s tris %5d (raw %5d) size %.2f %.2f %.2f flames %d %s" % (name, st["tris"], t0, *D, len(fl), c.get("_trunk", "")))
    return ob, st


def main():
    only, rend = G.args()
    names = only or list(P)
    spath = os.path.join(G.ROOT, "blender", "props_stats.json")
    stats = json.load(open(spath)) if os.path.exists(spath) else {}
    for n in names:         # one asset per scene: clean names and little memory
        G.reset()
        ob, st = build(n, dict(P[n]))
        stats[n] = st
        if rend:
            R.mood("studio")
            for l in ob.children_recursive:
                if l.type == "LIGHT":
                    l.hide_render = True
            R.render(os.path.join(PREV, n + ".png"), [ob] + [o for o in ob.children if o.type == "MESH" and not o.hide_render],
                     res=(480, 480), az=-28, el=14, samples=16)
    json.dump({k: stats[k] for k in P if k in stats}, open(spath, "w"), indent=1)
    print("DONE props", len(names))


main()
