"""The levels of stage 1 -> assets/levels/<id>_layout.json (Godot coordinates: x right, y up, z = -blender y).

python blender/scripts/build_levels.py [ids]          (system Python + numpy; Blender is not needed)

The layout is code: change a number here, run it, look at tools/level_check/run.sh. The format is described in decisions.md
("Task 3"). scripts/level_builder.gd builds a level from the JSON in Godot, build_level_blends.py does the same in Blender.
"""
import json
import math
import os
import random
import sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import outside_shape as S

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "levels")
KITS = {f[:-5] for f in os.listdir(os.path.join(ROOT, "assets", "architecture")) if f.endswith(".gltf")}
PROPS = {f[:-5] for f in os.listdir(os.path.join(ROOT, "assets", "props")) if f.endswith(".gltf")}
WARM_AMB, MOON_AMB = [.62, .50, .46], [.36, .43, .74]


def fwd(yaw, d=1.0, side=0.0):
    """Offset d metres along the front (+Z) of something turned by yaw, and `side` metres along its local +X."""
    a = math.radians(yaw)
    return d * math.sin(a) + side * math.cos(a), d * math.cos(a) - side * math.sin(a)


class Level:
    def __init__(self, id, title, **kw):
        self.d = dict(id=id, title=title, format=1, note="Godot coordinates, metres. yaw = degrees around +Y, front = +Z at yaw 0.")
        self.d.update(kw)
        self.inst, self.marks, self.doors, self.stations, self.groups, self.areas, self.cols, self.cams = [], [], [], [], {}, [], [], []
        self.fx = []

    def put(self, asset, x, y, z, yaw=0.0, s=1.0, group="dressing", **kw):
        """kw: id, light (group of the light: always | base | INT_light_*), no_light, pitch"""
        assert asset in KITS or asset in PROPS, asset
        i = dict(asset=asset, lib="architecture" if asset in KITS else "props", pos=[round(x, 3), round(y, 3), round(z, 3)],
                 yaw=round(yaw % 360, 2))
        if s != 1.0:
            i["scale"] = round(s, 3)
        i["group"] = group
        i.update({k: v for k, v in kw.items() if v is not None})
        self.inst.append(i)
        return i

    def K(self, asset, x, y, z, yaw=0.0, **kw):
        return self.put(asset, x, y, z, yaw, group="structure", **kw)

    def mark(self, name, x, y, z, yaw=0.0, **kw):
        self.marks.append(dict(name=name, pos=[round(x, 3), round(y, 3), round(z, 3)], yaw=round(yaw % 360, 1), **kw))

    def door(self, target, asset, x, y, z, yaw, locked=False, cost=None, sealed=False, spawn_d=1.7, passage=True, kind="door", name=None, **kw):
        """A door module in the wall. Target = level id, or None for a sealed door that waits for a later room."""
        nm = "INT_door_" + (name or target)
        self.K(asset, x, y, z, yaw, id=nm, **kw)
        if passage:
            dx, dz = fwd(yaw, -.5)
            self.K("door_passage", x + dx, y, z + dz, yaw, no_light=True)
        d = dict(name=nm, target=target, kind=kind, instance=nm, pos=[round(x, 3), y, round(z, 3)], yaw=yaw % 360, locked=locked)
        if cost:
            d["cost"] = cost
        if sealed:
            d["sealed"] = True
        if locked:
            self.put("rune_seal", x, y, z, yaw, group="seal", id=nm + "_seal", light="always", range=2.2)
            d["seal"] = nm + "_seal"
        sx, sz = fwd(yaw, spawn_d)
        if target:
            self.mark("MARK_spawn_from_" + target, x + sx, y, z + sz, yaw)
            d["spawn"] = "MARK_spawn_from_" + target
        d["use"] = [round(x + fwd(yaw, 1.1)[0], 3), y, round(z + fwd(yaw, 1.1)[1], 3)]
        d["use_radius"] = 1.6
        self.doors.append(d)

    def station(self, kind, inst_id, x, y, z, yaw, **kw):
        self.stations.append(dict(name="INT_station_" + kind, instance=inst_id, pos=[round(x, 3), round(y, 3), round(z, 3)], yaw=round(yaw % 360, 1), **kw))

    def circle(self, x, z, gz, yaw=0.0, k=.46):
        """The moon stone: sleeps until the ring is cleared, then it carries the hero home or to another cleared ring."""
        self.put("standing_stone", x, gz(x, z) - .1, z, yaw, group="secret", id="moon_stone", light="base", s=k)
        a = math.radians(yaw)
        sx, sz = x + 1.5 * math.sin(a), z + 1.5 * math.cos(a)
        self.station("circle", "moon_stone", x, gz(x, z), z, yaw, radius=1.9, stand=[round(sx, 2), gz(sx, sz), round(sz, 2)], stand_yaw=round((yaw + 180) % 360, 1))
        sx, sz = x + 2.3 * math.sin(a), z + 2.3 * math.cos(a)
        self.mark("MARK_circle", sx, gz(sx, sz) + .1, sz, yaw)

    def light_group(self, n, x, y, z, yaw=0.0, **kw):
        name = "INT_light_%s_%d" % (self.d["id"], n)
        self.groups[name] = dict(name=name, pos=[round(x, 3), round(y, 3), round(z, 3)], yaw=round(yaw % 360, 1), **kw)
        return name

    def cam(self, name, concept, pos, target, fov, **kw):
        self.cams.append(dict(name=name, concept=concept, pos=pos, target=target, fov=fov, **kw))

    def col(self, name, lo, hi):
        """Invisible box (camera and body collision)."""
        self.cols.append(dict(name=name, min=lo, max=hi))

    def save(self, presets, default):
        for g in self.groups.values():
            g["instances"] = sum(1 for i in self.inst if i.get("light") == g["name"])
            assert g["instances"], g
        d = self.d
        d["markers"], d["doors"], d["stations"], d["lights"] = self.marks, self.doors, self.stations, list(self.groups.values())
        d["areas"], d["colliders"], d["fx"], d["cameras"] = self.areas, self.cols, self.fx, self.cams
        d["lighting"] = dict(default=default, presets=presets)
        d["instances"] = self.inst
        p = os.path.join(OUT, d["id"] + "_layout.json")
        rows = ("instances", "markers", "doors", "stations", "lights", "areas", "colliders", "cameras", "fx")
        with open(p, "w") as f:
            f.write("{\n")
            ks = list(d)
            for n, k in enumerate(ks):
                e = ",\n" if n < len(ks) - 1 else "\n"
                if k in rows and d[k]:
                    f.write(' "%s": [\n  ' % k + ",\n  ".join(json.dumps(i) for i in d[k]) + "\n ]" + e)
                else:
                    f.write(' "%s": ' % k + json.dumps(d[k], indent=1 if k == "lighting" else None).replace("\n", "\n ") + e)
            f.write("}\n")
        json.load(open(p))
        print("LEVEL %-10s %4d instances %2d markers %d doors %d stations %d light groups" % (d["id"], len(self.inst), len(self.marks), len(self.doors), len(self.stations), len(self.groups)))


def room_presets(night, dark=None, lit=None):
    """Three presets of an interior. gain = factor on the raw glTF light energy per class of light."""
    base = dict(lit="base", background=[.012, .018, .05], ambient=MOON_AMB, ambient_energy=.32, exposure=1.0, warm=[1.0, .80, .60], glow=.45, saturation=1.08,
                contrast=1.06, beams=.30, gain=dict(fire=1.5, candle=1.5, moon=1.6, magic=1.6))
    n = {**base, **night}
    d = {**n, **dict(lit="none", ambient=[.26, .36, .74], ambient_energy=n["ambient_energy"] * 1.05, beams=.34, saturation=.92,
                     gain={**n["gain"], "moon": n["gain"]["moon"] * 1.25}), **(dark or {})}
    l = {**n, **dict(lit="all", ambient=WARM_AMB, ambient_energy=n["ambient_energy"] * 1.35, beams=.24, saturation=1.12), **(lit or {})}
    return dict(night=n, dark_room=d, lit_room=l)


# ================================================================ great hall, 24 x 30 x 12 m
def hall():
    L = Level("hall", "Great hall", rect=dict(x=[-12, 12], z=[-23.5, 15]), size=[24, 30, 12], kill_y=-6.0, music="castle", high_y=7.9, light_range=.8)
    K, P = L.K, L.put
    # floor
    for x in range(-10, 11, 4):
        for z in range(-13, 12, 4):
            K("floor_checker_4x4", x, 0, z)
    for x in range(-11, 12, 2):
        K("floor_checker_2x2", x, 0, 14)
    K("floor_medallion", 0, 0, 3)
    K("rug_runner_8", 0, 0, 10)
    K("rug_runner_8", 0, 0, -5)
    K("rug_runner_4", 0, 0, -11)
    # ---- north wall (z -15): bedroom door on the landing, cellar arch below
    for x in (-11, 11):
        for y in (0, 4, 8):
            K("wall_2x4", x, y, -15)
    for s in (-1, 1):
        K("wall_4x4", 4 * s, 0, -15)
        K("wall_4x4", 8 * s, 0, -15)
        K("wall_4x4_cornice", 4 * s, 4, -15)
        K("wall_window_violet_4x4", 8 * s, 4, -15, light="always")
        K("wall_window_4x4", 4 * s, 8, -15, light="always", no_light=True)
        K("wall_4x4", 8 * s, 8, -15)
    K("wall_window_4x4", 0, 8, -15, light="always")
    K("wall_arch_wide_4x4", 0, 0, -15)
    L.door("bedroom", "wall_door_4x4", 0, 4, -15, 0, spawn_d=1.6)
    # ---- the way down: 2 m of stairs to the forge door
    K("stairs_4x2_cellar", 0, -2, -19, 180)
    K("floor_flag_4x4", 0, -2, -21)
    for s in (-1, 1):
        for z in (-17.5, -21.5):
            for y in (-2, 2):
                K("wall_cellar_4x4", 2 * s, y, z, -90 * s)
    for z in (-17.5, -21.5):
        K("cellar_vault_4x4", 0, 2.1, z)
    K("wall_cellar_4x4", 0, 2, -23)
    L.door("forge", "wall_door_cellar_4x4", 0, -2, -23, 0)
    P("lantern_hanging", 0, 3.45, -17.4, light="base", s=1.3)
    for s in (-1, 1):
        P("wall_torch", 1.55 * s, .1, -22.98, 0, light="base", no_light=s > 0 or None)
    P("barrel", -1.4, -2, -20.0, 30)
    # ---- south wall (z 15): the main gate
    L.door("outside", "wall_gate_8x8", 0, 0, 15, 180, spawn_d=2.6, passage=False, kind="gate")
    K("wall_window_4x4", -2, 8, 15, 180, light="always")
    K("wall_window_4x4", 2, 8, 15, 180, light="always")
    for s in (-1, 1):
        K("wall_niche_4x4", 6 * s, 0, 15, 180)
        P("armor_stand", 6 * s, 0, 15.3, 180, s=1.0)
        K("wall_window_tall_4x8", 6 * s, 4, 15, 180, light="always")
        for y in (0, 4, 8):
            K("wall_4x4", 10 * s, y, 15, 180)
        P("portrait_lord" if s > 0 else "portrait_lady", 10 * s, 5.2, 14.96, 180, s=2.0)
        P("banner", 3.9 * s, 8.2, 14.82, 180, s=1.0)
        P("wall_torch", 3.35 * s, 2.7, 14.86, 180, s=1.3, light="base")
        P("candelabrum", 4.2 * s, 0, 13.7, 180, light="base", no_light=True)
        K("pedestal", 9.9 * s, 0, 13.4, 180 + 30 * s)
        P("armor_stand", 9.9 * s, 1.1, 13.4, 180 + 30 * s, s=1.1)
    # the gate is 1 m thick: a dark porch behind the leaves
    L.col("gate_back", [-2.2, 0, 16.1], [2.2, 6, 16.4])
    # ---- long walls: five bays of 6 m
    W = {   # bay z -> (ground, first floor, upper) ; west
        -12: ("wall_4x4", None, "wall_window_4x4"), -6: ("wall_4x4", None, "wall_window_4x4"),
        0: ("wall_4x4", "wall_4x4", "wall_window_4x4"), 6: ("wall_4x4", "wall_window_tall_4x8", None), 12: ("wall_4x4", "wall_window_tall_4x8", None)}
    E = {-12: ("wall_4x4", "wall_window_violet_4x4", "wall_window_lit_4x4"), -6: ("wall_window_violet_4x4", None, "wall_window_lit_4x4"),
         0: (None, None, "wall_window_violet_4x4"), 6: ("wall_window_lit_4x4", "wall_4x4", "wall_window_lit_4x4"),
         12: ("wall_niche_4x4", "wall_window_violet_4x4", "wall_window_lit_4x4")}
    for sx, rows in ((-1, W), (1, E)):
        yaw = -90 * sx
        for z, r in rows.items():
            for k, a in enumerate(r):
                if a:
                    # one moon light per bay is enough: the lower window of a bay carries it
                    K(a, 12 * sx, 4 * k, z, yaw, light="always", no_light=True if (k == 2 and sx < 0 and z != 0) or (a == "wall_window_violet_4x4" and k == 0) else None)
                for dz in (-2.5, 2.5):
                    K("wall_1x4", 12 * sx, 4 * k, z + dz, yaw)
        for z in (-9, -3, 3, 9):
            for y in (0, 4):
                K("pilaster_4", 12 * sx, y, z, yaw)
    for z in range(-12, 13, 6):
        K("vault_24x6", 0, 8, z)
    L.door("greenhouse", "wall_door_4x4", 12, 0, 0, -90, locked=True, cost=dict(essence_moon=3))
    L.door("library", "wall_door_4x4", 12, 4, 0, -90, spawn_d=1.0, locked=True, cost=dict(essence_moon=5, trophy_any=4))
    L.door("observatory", "wall_door_4x4", -12, 4, -6, 90, spawn_d=1.0, locked=True, cost=dict(essence_moon=6))
    L.door("armory", "wall_door_4x4", 12, 4, -6, -90, spawn_d=1.0, locked=True, cost=dict(essence_moon=5, trophy_any=6))
    L.door("gallery", "wall_door_4x4", -12, 4, -12, 90, spawn_d=1.0)
    L.doors[-1].update(needs="outside", closed="gallery_sleeps")
    # ---- stairs, landing, galleries at 4 m
    K("stairs_grand_left", 4, 0, -7.6)
    K("stairs_grand_right", -4, 0, -7.6, 180)
    K("hall_landing", 0, 4, -13)
    K("gallery_corner_2x2", -12, 4, -15)
    K("gallery_corner_2x2", 12, 4, -15, -90)
    for s in (-1, 1):
        K("gallery_4", 8 * s, 4, -15)
        K("gallery_2", 5 * s, 4, -15)
        for x in (1, 3):
            K("gallery_2_open", x * s, 4, -15)
    for a, z in (("gallery_1", -12.5), ("gallery_4", -10), ("gallery_4", -6), ("gallery_2", -3), ("gallery_4", 0), ("gallery_2", 3), ("gallery_4", 6), ("gallery_end_2", 9)):
        K(a, 12, 4, z, -90)
    for a, z in (("gallery_1", -12.5), ("gallery_4", -10), ("gallery_4", -6), ("gallery_end_2_left", -3)):
        K(a, -12, 4, z, 90)
    # ---- light
    for i, z in enumerate((-4.6, 2.2, 9.0)):
        P("chandelier", 0, 11.75, z, 40 * i, s=2.1, light="base", gain=3.8, range=14)
    P("chandelier", 7.4, 9.9, 3.2, 20, s=1.5, light="base", gain=2.5, range=9)
    P("chandelier", -7.4, 9.9, -4.2, 70, s=1.5, light="base", gain=2.5, range=9)
    for x, z in ((7.4, 3.2), (-7.4, -4.2)):
        K("chain_2", x, 11.85, z)
    P("fireplace_grand", -10.68, 0, 0, 90, light="base")
    for z in (-9, -3, 3, 9):
        P("wall_sconce", 11.64, 2.25, z, -90, light="base", range=3.3, no_light=z in (-9, 9) or None)
        P("wall_sconce", -11.64, 2.25, z, 90, light="base", range=3.3, no_light=z in (-3, 3) or None)
    for z in (-3, 3):
        P("wall_sconce", 11.64, 6.1, z, -90, light="base", range=3.3)
    P("wall_sconce", -11.64, 6.1, -9, 90, light="base", range=3.3)
    for s in (-1, 1):
        P("wall_sconce", 1.5 * s, 6.0, -14.98, 0, light="base", range=3.3, no_light=s > 0 or None)
    for n, (x, z) in enumerate(((-5.4, 9.2), (5.4, 9.2), (-6.0, -5.6), (6.0, -5.6)), 1):
        g = L.light_group(n, x, 1.0, z, title="brazier")
        K("brazier", x, 0, z, 0, light=g)
    # ---- dressing
    K("rug_round", -7.3, .002, 0, s=1.35)
    P("armchair", -7.5, 0, 1.75, -115)
    P("armchair", -7.5, 0, -1.75, -65)
    for z in (-2.75, 2.75):
        P("candelabrum", -10.6, 0, z, 90, light="base", no_light=z > 0 or None)
    P("banner", -11.85, 9.7, 0, 90, s=1.25)
    P("bookshelf", -11.55, 0, -6, 90)
    P("table", -10.6, 0, 6.2, 90)
    P("candle_trio", -10.6, .82, 6.7, 90, light="base")
    P("book_pile", -10.7, .82, 5.7, 40, s=.6)
    P("chair", -9.3, 0, 6.3, -80)
    P("armillary", -9.6, 0, 4.0, 30, s=1.15)
    P("portrait_lord", -11.95, 2.6, 6, 90, s=1.25)
    P("portrait_mage", -11.95, 2.5, 12, 90, s=1.5)
    P("chest", -11.3, 0, 11.2, 90)
    P("portrait_lady", 11.95, 6.1, 6, -90, s=1.2)
    P("portrait_mage", 4, 6.2, -14.95, 0, s=1.3)
    P("portrait_lord", -4, 6.2, -14.95, 0, s=1.3)
    P("banner", 11.62, 10.6, 3, -90, s=1.0)
    P("banner", 11.62, 10.6, -3, -90, s=1.0)
    P("banner", 11.62, 10.6, 9, -90, s=1.0)
    P("banner", -11.62, 10.6, -9, 90, s=1.0)
    P("armor_stand", 12.3, 0, 12, -90)
    P("bookshelf", 11.55, 0, 7.0 + .9, -90)
    P("armchair", 10.4, 0, 4.6, -60)
    P("bust", 11.2, 0, -3.2 + .9, -90, s=.95)
    P("planter_box", 11.4, 0, 9.9, -90)
    P("fern", 10.9, 0, 10.9, 10, s=1.2)
    P("barrel", -10.9, 0, -10.6, 0)
    P("barrel", -9.9, 0, -11.6, 60)
    P("barrel", 10.9, 0, -11.2, 20)
    P("clay_pots", 10.8, 0, -9.6, -60)
    P("ivy_hanging", 11.9, 11.2, 12, -90, s=1.2)
    P("ivy_hanging", -11.9, 4.0, 14.2, 90, s=1.1)
    # ---- markers
    L.mark("MARK_spawn", 0, 0, 12.2, 180)
    L.mark("MARK_felix_hall", 2.2, 0, 5.2, 200)
    L.mark("MARK_felix_hall_walk_1", 3.6, 0, 6.6, 200)
    L.mark("MARK_felix_hall_walk_2", -5.0, 0, 3.2, 270)
    L.mark("MARK_felix_hall_walk_3", -6.6, 0, 0, 270, note="on the rug before the fire")
    L.col("ceiling", [-12, 12, -15], [12, 12.4, 15])
    L.cam("concept", "great_hall_night", [10.7, 5.6, 6.6], [-7.0, 4.1, .4], 88)
    L.cam("from_gate", None, [0, 2.6, 13.2], [0, 3.4, -8], 72)
    L.cam("landing", None, [0, 6.2, -12.4], [-1.5, 2.6, 6], 78)
    L.cam("cellar", None, [0, 1.9, -9.6], [0, -.6, -22], 60, presets=["night"])
    n = dict(ambient=[.38, .40, .68], ambient_energy=.34, gain=dict(fire=2.4, candle=2.0, moon=2.0, magic=1.8))
    L.save(room_presets(n, dict(ambient_energy=.55)), "night")


# ================================================================ bedroom, round, 9 m
def bedroom():
    L = Level("bedroom", "Selena's bedroom", rect=dict(x=[-4.6, 4.6], z=[-4.6, 4.6]), size=[9, 9, 7], kill_y=-4.0, music="castle")
    K, P = L.K, L.put

    def at(yaw, inset, side=0.0):
        """Point `inset` metres in front of the wall with this yaw."""
        dx, dz = fwd(yaw, -(4.5 - inset), side)
        return dx, dz
    K("floor_round9", 0, 0, 0)
    K("roof_round9", 0, 4, 0)
    kinds = {0: "wall_r9_window", 30: "wall_r9_window", 120: "wall_r9_window"}
    for i in range(12):
        yaw = i * 30
        x, z = at(yaw, 0)
        if yaw == 270:
            L.door("hall", "wall_r9_door", x, 0, z, yaw, spawn_d=1.5)
        else:
            K(kinds.get(yaw, "wall_r9_plain"), x, 0, z, yaw, light="always" if yaw in kinds else None)
    K("rug_round", .9, .003, 1.0, s=1.12)
    bx, bz = at(60, 1.36)
    P("bed", bx, 0, bz, 60, id="bed")
    # near side of the bed
    nx, nz = at(92, .55)
    g1 = L.light_group(1, nx, .7, nz, 92, title="candles by the bed")
    P("nightstand", nx, 0, nz, 92)
    P("candle_trio", nx, .68, nz, 92, light="base", s=1.2)
    P("chest", *(lambda p: (p[0], 0, p[1]))(at(122, .75)), 110)
    P("candelabrum", *(lambda p: (p[0], 0, p[1]))(at(8, .62, -.75)), 0, light=g1, no_light=True)
    x, z = at(0, .72, .55)
    P("armillary", x, 0, z, 20, s=.95)
    # desk and the map
    x, z = at(330, .58)
    P("desk", x, 0, z, 330, light="base", s=1.12)
    x, z = at(330, 1.35, -.1)
    P("chair", x, 0, z, 150 + 25)
    x, z = at(330, .02)
    K("map_forest", x, 2.35, z, 330)
    # wardrobe with the rifle rack above
    x, z = at(300, .42)
    P("wardrobe", x, 0, z, 300)
    x, z = at(300, .02)
    K("rifle_brackets", x, 3.15, z, 300, s=1.25)
    # fire
    x, z = at(238, .92)
    P("fireplace", x, 0, z, 238, light="base")
    x, z = at(212, 1.15, .1)
    P("armchair", x, 0, z, 280)
    x, z = at(150, .36)
    P("wardrobe_narrow", x, 0, z, 150)
    x, z = at(180, .03)
    P("portrait_lady", x, 2.3, z, 180)
    x, z = at(345, .16)
    P("banner", x, 3.7, z, 345, s=.56)
    x, z = at(45, .16)
    P("banner", x, 3.7, z, 45, s=.56)
    g2 = L.light_group(2, 1.9, 1.6, 3.35, 200, title="candelabrum")
    P("candelabrum", 1.95, 0, 3.5, 200, light=g2)
    K("chain_2", 0, 6.55, 0)
    P("chandelier", .1, 5.55, .1, 15, s=1.12, light="base")
    P("crystal_cluster", *(lambda p: (p[0], 2.52, p[1]))(at(238, .75, -.2)), 20, s=.9, light="always")
    # markers
    sx, sz = bx + fwd(60, .55, 1.62)[0], bz + fwd(60, .55, 1.62)[1]
    L.mark("MARK_respawn", sx, 0, sz, 150, note="stands up on the window side of the bed", bed="bed")
    L.mark("MARK_spawn", *(lambda p: (p[0], 0, p[1]))(at(270, 1.5)), 270)
    fx, fz = bx + fwd(60, .55, .32)[0], bz + fwd(60, .55, .32)[1]
    L.mark("MARK_felix_bed", fx, .92, fz, 95, note="on the blanket", surface="bed")
    L.mark("MARK_felix_bedside", sx + .75, 0, sz + .55, 300, note="after a death: beside her, 'Again?'")
    x, z = at(300, .16)
    L.mark("MARK_rifle", x, 3.15, z, 300)
    L.col("ceiling", [-4.6, 5.6, -4.6], [4.6, 6.0, 4.6])
    L.cam("concept", "bedroom", [-.35, 2.05, 4.05], [.1, 1.4, -2.0], 90)
    L.cam("from_bed", None, [-.7, 2.1, -3.7], [1.3, 1.0, 1.6], 84)
    n = dict(ambient=[.40, .41, .66], ambient_energy=.32, beams=.17, gain=dict(fire=.8, candle=1.2, moon=2.0, magic=1.5))
    L.save(room_presets(n, dict(ambient_energy=.55, beams=.20), dict(beams=.14)), "night")


# ================================================================ forge, 16 x 12 m, a nave 8 m wide between two aisles
def forge():
    L = Level("forge", "Alchemical forge", rect=dict(x=[-8, 8], z=[-14.5, 6]), size=[16, 12, 4], kill_y=-4.0, music="castle", light_range=.78)
    K, P = L.K, L.put
    for x in (-6, -2, 2, 6):
        for z in (-4, 0, 4):
            K("floor_flag_4x4", x, 0, z)
    for z in (-4, 0, 4):
        K("cellar_vault_8x4", 0, 2.3, z)
        for s in (-1, 1):
            K("cellar_vault_4x4", 6 * s, 2.3, z)
            if (s, z) != (-1, 4):
                K("wall_cellar_4x4", 8 * s, 0, z, -90 * s)
    L.door("potions", "wall_door_cellar_4x4", -8, 0, 4, 90, spawn_d=1.6, locked=True, cost=dict(essence_moon=4))
    for x in (-4, 4):
        for z in (-2, 2):
            K("pillar_cellar", x, 0, z)
    for x in (-6, -2, 2, 6):
        K("wall_cellar_4x4", x, 0, 6, 180)
    K("wall_cellar_4x4", -6, 0, -6)
    K("wall_cellar_4x4", -2, 0, -6)
    K("wall_window_small_cellar_4x4", 2, 0, -6, light="always")
    # stairs to the hall door, behind a wide arch
    K("wall_arch_wide_cellar_4x4", 6, 0, -6)
    K("wall_cellar_4x4", 6, 4, -6)
    K("stairs_4x2_cellar", 6, 0, -6.5)
    K("floor_flag_4x4", 6, 2, -12)
    for z in (-8.5, -12.5):
        K("cellar_vault_4x4", 6, 4.3, z)
        for s in (-1, 1):
            for y in (0, 4):
                K("wall_cellar_4x4", 6 + 2 * s, y, z, -90 * s)
    L.door("hall", "wall_door_cellar_4x4", 6, 2, -14, 0)
    for s in (-1, 1):
        P("wall_torch", 6 + 1.5 * s, 4.1, -13.98, 0, light="base", s=1.15, no_light=s > 0 or None)
    P("banner", 4.16, 5.6, -11.8, 90, s=.75)
    # ---- the two stations
    K("hearth_ring", 0, 0, -1.7, 0, s=1.22)
    P("cauldron", 0, .1, -1.7, 0, s=1.5, light="always", id="cauldron")
    L.station("cauldron", "cauldron", 0, 0, .45, 180, radius=1.8, stand=[0, 0, .75], stand_yaw=180, fx=[0, 1.75, -1.7])
    P("anvil", 3.0, 0, 2.7, -28, s=1.2, light="always", id="anvil", range=1.9)
    ax, az = fwd(-28, 1.15)
    L.station("anvil", "anvil", 3.0 + ax, 0, 2.7 + az, 152, radius=1.8, stand=[round(3.0 + ax, 3), 0, round(2.7 + az, 3)], stand_yaw=152, fx=[3.0, 1.15, 2.7])
    # ---- left: trophies and ingredients
    P("trophy_shelf", -7.6, 0, -4.2, 90, s=1.1, id="trophy_shelf_1")
    P("trophy_shelf", -7.6, 0, -.6, 90, s=1.1, id="trophy_shelf_2")
    P("potion_shelf", -7.55, 0, 1.55, 90, s=1.0)
    P("potion_shelf", -5.9, 0, -5.55, 0, s=1.1)
    P("potion_shelf", -2.4, 0, -5.55, 0, s=1.15)
    P("chest", -4.35, 0, -5.4, 10, s=.9)
    P("crystal_cluster", -4.35, .71, -5.4, 30, light="always")
    P("crystal_cluster", -7.45, 1.95, 1.5, 60, s=1.0, light="always")
    # a work table in the foreground with the ammunition
    P("forge_table", -2.9, 0, 3.9, 160)
    P("table", -5.2, 0, .5, 90, s=.95)
    P("bullet_rack", -5.15, .78, .1, 90, s=1.25, id="bullet_rack")
    P("bullet_rack", -5.15, .78, .95, 90, s=1.1)
    P("lantern_hanging", -2.4, 3.65, 3.2, 20, light="base", range=5.0)
    P("barrel", -5.3, 0, 5.4, 0)
    P("barrel", -4.4, 0, 5.45, 70, s=.9)
    # ---- right
    P("workbench", 7.25, 0, -1.6, -90)
    P("table", 7.1, 0, 1.6, -90)
    P("crystal_cluster", 7.2, .82, 2.1, 0, s=1.2, light="always")
    P("candle_trio", 7.1, .82, 1.3, -90, light="base", no_light=True)
    P("barrel", 7.3, 0, 4.0, 15)
    P("barrel", 7.2, 0, 5.2, 50)
    P("barrel", 6.2, 0, 5.3, 80, s=.85)
    P("armillary", 3.35, 0, -4.9, 10, s=1.3)
    P("bookshelf", 1.0, 0, 5.6, 180)
    P("banner", 3.95, 3.35, -5.86, 0, s=.62)
    P("wall_torch", 7.98, 3.6, -8.6, -90, light="base", s=1.1, range=4.5)
    for x, z, yaw in ((-3.5, -2, 90), (3.5, -2, -90), (-3.5, 2, 90)):
        P("wall_torch_angled", x, 1.35, z, yaw, light="base", range=4.4, no_light=x < 0 < z or None)
    P("wall_torch", 7.98, 2.0, .1, -90, light="base", range=5.0)
    P("wall_torch", -7.98, 2.1, -2.4, 90, light="base", range=5.0)
    P("wall_torch", -.4, 2.0, 5.98, 180, light="base", no_light=True)
    g1 = L.light_group(1, 5.4, 1, 3.4, -90, title="brazier")
    K("brazier", 5.6, 0, 3.5, light=g1, range=4.4)
    g2 = L.light_group(2, -5.6, 1, -2.9, 90, title="brazier")
    K("brazier", -5.7, 0, -2.4, light=g2, range=4.4)
    for x, z, a in ((-1.5, -3.0, "chain_hook"), (1.3, -3.4, "chain_2"), (-.9, .1, "chain_hook"), (2.2, -.6, "chain_hook")):
        K(a, x, 3.85 if abs(x) < 2 else 3.7, z)
    L.mark("MARK_spawn", 6, 2, -12.3, 0)
    L.mark("MARK_felix_forge", 7.1, 2, -10.7, -15, note="top of the stairs")
    L.mark("MARK_bullet_rack", -4.0, 0, .5, 270)
    L.mark("MARK_trophy_shelf_1", -6.4, 0, -4.2, 270)
    L.mark("MARK_trophy_shelf_2", -6.4, 0, -.6, 270)
    L.col("ceiling", [-8, 4.0, -6], [8, 4.3, 6])
    L.col("ceiling_stairs", [4, 6.0, -14.5], [8, 6.3, -6.5])
    L.cam("concept", "forge_basement", [-2.3, 2.0, 5.6], [2.0, 1.3, -4.4], 80)
    L.cam("from_stairs", None, [6.6, 3.9, -10.6], [3.9, .4, 1.0], 78)
    n = dict(ambient=[.42, .40, .56], ambient_energy=.30, gain=dict(fire=1.15, candle=1.3, moon=2.6, magic=1.9))
    L.save(room_presets(n), "night")


# ================================================================ greenhouse, round, 14 m
def greenhouse():
    L = Level("greenhouse", "Greenhouse", rect=dict(x=[-7.2, 7.2], z=[-7.2, 7.2]), size=[14, 14, 11], kill_y=-4.0, music="castle", light_range=.85)
    K, P = L.K, L.put

    def at(a, r):
        """Polar: a = degrees, 0 = back (-Z), positive to the right."""
        return r * math.sin(math.radians(a)), -r * math.cos(math.radians(a))
    K("floor_round14", 0, 0, 0)
    K("greenhouse_shell", 0, 0, 0, light="always")
    # the leaf in the glass bay
    P("door_leaf", 0, .02, 6.98, 180, s=1.0, id="INT_door_hall")
    L.doors.append(dict(name="INT_door_hall", target="hall", kind="fade", instance="INT_door_hall", pos=[0, 0, 7], yaw=180, locked=False,
                        spawn="MARK_spawn_from_hall", use=[0, 0, 5.9], use_radius=1.6))
    L.mark("MARK_spawn_from_hall", 0, 0, 5.2, 180)
    L.mark("MARK_spawn", 0, 0, 5.2, 180)
    K("rug_round", -.3, .003, 2.9, s=1.15)
    P("fountain", 1.0, 0, -1.7, 0, s=1.15)
    g1 = L.light_group(1, -4.3, 1.2, 1.0, 90, title="lantern over the workbench")
    g2 = L.light_group(2, 4.9, 1.2, .6, -90, title="candelabrum")
    g3 = L.light_group(3, -.8, 1.0, -5.0, 0, title="brazier")
    # ---- left half: the bench, the fire flowers
    P("workbench", -5.55, 0, 1.3, 100, s=1.05)
    P("table", -5.3, 0, -.75, 82, s=1.0)
    P("clay_pots", -5.35, .82, -.5, 82, s=.8)
    P("candle_trio", -5.0, .82, -1.2, 82, light=g1, no_light=True)
    P("lantern_hanging", -4.2, 4.3, .4, 10, s=1.5, light=g1)
    K("chain_2", -4.2, 6.3, .4)
    P("candelabrum", -4.55, 0, -2.0, 70, light=g1)
    P("chest", -4.6, 0, 3.7, 125)
    P("barrel", -5.6, 0, 2.95, 0, s=.85)
    P("fire_plant", -3.2, 0, -3.1, 45, s=1.35, light="always", id="fireflower")
    P("fire_plant", -4.6, 0, -3.5, 10, s=1.0, light="always", no_light=True)
    P("fire_plant", -2.5, 0, -4.7, 80, s=.9, light="always", no_light=True)
    sx, sz = fwd(20, 1.2)
    L.station("fireflower", "fireflower", -3.2 + sx, 0, -3.1 + sz, 200, radius=1.7, stand=[round(-3.2 + sx, 3), 0, round(-3.1 + sz, 3)], stand_yaw=200,
              ammo="fire", fx=[-3.2, 1.1, -3.1])
    # ---- right half: burst pods, wild
    P("burst_pod", 4.35, 0, -2.6, -60, s=1.4, light="always", id="burstpod")
    P("burst_pod", 5.3, 0, -1.3, -90, s=1.0, light="always", no_light=True)
    P("burst_pod", 3.5, 0, -4.3, -20, s=1.05, light="always", no_light=True)
    sx, sz = fwd(-35, 1.2)
    L.station("burstpod", "burstpod", 4.35 + sx, 0, -2.6 + sz, 145, radius=1.7, stand=[round(4.35 + sx, 3), 0, round(-2.6 + sz, 3)], stand_yaw=145,
              ammo="burst", fx=[4.35, 1.2, -2.6])
    P("candelabrum", 5.5, 0, .45, -90, light=g2)
    P("lantern_hanging", 4.0, 4.3, 2.0, 0, s=1.3, light=g2)
    K("chain_2", 4.0, 6.3, 2.0)
    K("brazier", -.8, 0, -5.3, light=g3)
    P("lantern_hanging", .2, 6.6, -4.2, 0, s=1.3, light=g3, no_light=True)
    for a, r, yaw, s in ((62, 5.9, -62, 1.0), (-28, 6.05, 28, 1.05), (24, 6.0, -24, 1.0), (128, 5.7, -128, 1.0), (-140, 5.8, 140, .95), (-90 + 28, 6.1, 62, .9)):
        x, z = at(a, r)
        P("planter_box", x, 0, z, yaw, s=s)
    for a, r, k, s in ((48, 6.1, "fern_red", 1.3), (75, 5.6, "bush", .8), (98, 5.9, "fern", 1.5), (108, 5.3, "clay_pots", 1.1), (118, 6.1, "bush", .9),
                       (143, 5.6, "fern", 1.4), (-20, 5.4, "fern", 1.2), (12, 6.2, "bush", .8), (36, 5.4, "fern", 1.3), (-48, 6.2, "bush", .75),
                       (-132, 6.1, "fern_red", 1.2), (-152, 5.9, "clay_pots", 1.0), (-112, 6.2, "fern", 1.2), (155, 6.0, "fern_red", 1.1), (85, 4.7, "fern_red", .9),
                       (-38, 5.0, "fern", 1.0), (40, 4.2, "clay_pots", .9)):
        x, z = at(a, r)
        P(k, x, 0, z, a * 7 % 360, s=s, group="plants")
    # vines on the posts and along the ring beam
    for i in range(12):
        a = 15 + 30 * i
        if a in (165, 195):
            continue
        x, z = at(a, 6.98)
        P("ivy_hanging", x, 4.25, z, -a, s=[1.15, .95, 1.3, 1.0][i % 4], group="plants")
        if i % 2:
            x, z = at(a - 15, 6.84)
            P("ivy_hanging", x, 4.3, z, -a + 15, s=.62, group="plants")
    # tree tops outside the glass: the greenhouse stands on a tower
    for i, (a, r, s) in enumerate(((-75, 21, 1.0), (-50, 24, 1.15), (-22, 26, 1.0), (28, 25, 1.1), (55, 22, 1.0), (82, 24, 1.2), (110, 21, 1.0), (-105, 23, 1.1))):
        x, z = at(a, r)
        P("tree_fir_low" if i % 3 else "tree_pine_low", x, -8.5, z, a * 3 % 360, s=s, group="backdrop")
    L.mark("MARK_felix_greenhouse", 1.6, 0, 1.4, 200)
    L.col("dome", [-7, 10.5, -7], [7, 10.8, 7])
    L.cam("concept", "greenhouse", [-.6, 2.0, 5.7], [-.35, 2.35, -3.0], 88)
    L.cam("back", None, [2.4, 2.3, -5.4], [-1.6, 1.4, 2.5], 78)
    sky = dict(top=[.006, .014, .055], horizon=[.006, .012, .050], haze=[.009, .008, .030], moon_dir=[.30, .235, -.92], moon_size=.062, clouds=.35, stars=.5, moon_color=[.62, .70, .88])
    n = dict(background="sky", sky=sky, ambient=[.36, .46, .74], ambient_energy=.58, sun=dict(dir=[.17, .47, -.87], color=[.55, .68, 1.0], energy=.55, shadow=True),
             gain=dict(fire=2.0, candle=2.3, moon=.55, magic=2.2), lit=["INT_light_greenhouse_1"])
    L.save(room_presets(n, dict(ambient_energy=.50), dict(ambient=[.55, .50, .55])), "dark_room")


# ================================================================ library, 16 x 12 m, three tiers
def library():
    L = Level("library", "Library", rect=dict(x=[-8, 8], z=[-6, 6]), size=[16, 12, 12], kill_y=-4.0, music="castle", high_y=7.9)
    K, P = L.K, L.put
    for x in (-6, -2, 2, 6):
        for z in (-4, 0, 4):
            K("floor_wood_4x4", x, 0, z)
            K("ceiling_beams_4x4", x, 12, z)
    for y in (0, 4, 8):
        for z in (-4, 0, 4):
            K("wall_4x4", -8, y, z, 90)
            K("wall_4x4", 8, y, z, -90)
        for x in (-6, -2, 2, 6):
            if not (x == -2 and y == 0):
                K("wall_4x4", x, y, 6, 180)
        for x in (-6, -2, 6):
            K("wall_window_violet_4x4" if (y == 8 and x == -2) else "wall_4x4", x, y, -6, light="always")
    L.door("hall", "wall_door_4x4", -2, 0, 6, 180)
    K("wall_window_tall_4x8", 2, 0, -6, light="always")
    K("wall_window_4x4", 2, 8, -6, light="always")
    for x in (0, 4):
        for y in (0, 4, 8):
            K("pilaster_4", x, y, -6)
    # ---- tier 2 (4 m): west, south, east; a platform for the second stair
    def corners(y):
        K("gallery_corner_2x2", -8, y, 6, 90)
        K("gallery_corner_2x2", 8, y, 6, 180)
    for y in (4, 8):
        corners(y)
    for a, z in (("gallery_4", -4), ("gallery_2_open", -1), ("gallery_4", 2)):
        K(a, -8, 4, z, 90)
    for a, z in (("gallery_4", -4), ("gallery_2_open", -1), ("gallery_2_open", 1), ("gallery_2_open", 3)):
        K(a, 8, 4, z, -90)
    for a, x in (("gallery_2", -5), ("gallery_4", -2), ("gallery_2", 1), ("gallery_2_open", 3), ("gallery_2_open", 5)):
        K(a, x, 4, 6, 180)
    K("floor_wood_4x4", 4, 4, 2)
    K("floor_wood_2x2", 3, 4, -1)
    K("floor_wood_2x2", 5, 4, -1)
    K("balustrade_wood_4", 2.1, 4, 2, 90)
    K("balustrade_wood_2", 2.1, 4, -1, 90)
    K("balustrade_wood_4", 4, 4, -1.9, 0)
    for z in (-1.55, 3.55):
        K("pillar_4", 2.45, 0, z, s=.925)
    # ---- tier 3 (8 m)
    for a, z in (("gallery_4", -4), ("gallery_4", 0), ("gallery_2", 3)):
        K(a, -8, 8, z, 90)
    for a, z in (("gallery_4", -4), ("gallery_2", -1), ("gallery_2_open", 1), ("gallery_2", 3)):
        K(a, 8, 8, z, -90)
    for x in (-4, 0, 4):
        K("gallery_4", x, 8, 6, 180)
    # ---- two spiral stairs
    K("stairs_spiral", -4, 0, -1, 180)
    K("spiral_landing", -4, 4, -1, 180)
    K("stairs_spiral", 4, 4, 1, 0)
    K("spiral_landing", 4, 8, 1, 0)
    # ---- books
    for y in (0, 4, 8):
        bx = 7.5 if y == 0 else 7.86           # upstairs they stand in the wall: the walkway stays 1.2 m wide
        P("bookcase_wide", -bx, y, -4, 90)
        P("bookcase_wide", -bx, y, 2, 90)
        P("bookcase_wide", bx, y, -4, -90)
        P("bookcase_wide", bx, y, .4, -90)
    for y in (0, 4):
        P("bookshelf", -7.6 - y * .07, y, -1, 90, s=1.1)
        P("bookshelf", 7.6 + y * .07, y, 3.2, -90, s=1.1)
    P("bookcase_wide", 4.6, 0, 5.5, 180)
    P("bookshelf", -5, 0, 5.6, 180)
    P("bookcase_wide", -6.0, 0, -5.5, 0)
    P("bookcase_wide", -2.0, 0, -5.5, 0)
    P("bookcase_wide", 6.0, 0, -5.5, 0)
    for x in (-3.6, 0):
        P("bookshelf", x, 4, 5.86, 180)
        P("bookshelf", x, 8, 5.86, 180)
    K("ladder", 5.75, 0, -4.35, 0)
    K("ladder", -2.4, 0, -4.35, 0)
    # ---- stations
    P("lectern", 1.75, 0, -2.5, -12, s=1.2, id="lectern")
    lx, lz = fwd(-12, 1.0)
    L.station("lectern", "lectern", 1.75 + lx, 0, -2.5 + lz, 168, radius=1.6, stand=[round(1.75 + lx, 3), 0, round(-2.5 + lz, 3)], stand_yaw=168, fx=[1.75, 1.7, -2.5])
    P("rune_bench", 4.0, 0, .2, -14, s=1.15, light="always", id="runebench")
    lx, lz = fwd(-14, 1.3)
    L.station("runebench", "runebench", 4.0 + lx, 0, .2 + lz, 166, radius=1.7, stand=[round(4.0 + lx, 3), 0, round(.2 + lz, 3)], stand_yaw=166, fx=[4.0, 1.3, .2])
    # ---- reading table on the left, window corner
    g1 = L.light_group(1, -4.6, .9, 3.0, 0, title="candles on the reading table")
    g2 = L.light_group(2, 1.9, 1.5, -4.3, 0, title="candelabrum by the window")
    g3 = L.light_group(3, 6.0, 1.5, 1.8, -90, title="candelabrum in the nook")
    g4 = L.light_group(4, -6.6, 5.4, 3.2, 90, title="candles on the gallery")
    P("table", -4.4, 0, 2.7, 0, s=1.15)
    P("candle_trio", -4.4, .9, 2.8, 0, light=g1, s=1.1)
    P("library_clutter", -5.15, .9, 2.95, 20)
    P("chair", -4.8, 0, 4.0, 180)
    P("chair", -3.3, 0, 2.7, -80)
    P("book_pile", -5.95, 0, 3.4, 30)
    P("book_pile", -3.4, 0, 3.7, 80, s=.8)
    P("armillary", 1.0, 0, -4.8, 15, s=1.5)
    P("bust", 4.0, 0, -5.1, 0)
    P("candelabrum", 4.9, 0, -3.3, -20, light=g2)
    P("candelabrum", 2.55, 0, -3.7, 10, light=g2, no_light=True)
    P("candelabrum", 6.0, 0, 2.2, -90, light=g3)
    P("armchair", 6.0, 0, 3.3, -140)
    P("candles_melted", 4.6, 1.14, .1, 0, light="base", s=.8)
    P("candles_melted", -5.2, 0, -4.4, 0, light="base")
    P("book_pile", 2.9, 0, -2.9, 200)
    P("book_pile", 6.3, 0, -2.2, 60, s=.9)
    P("book_pile", 2.3, 0, -5.1, 60, s=.7)
    P("library_clutter", 5.2, 0, 4.4, 50)
    P("candle_trio", -6.9, 4, 3.75, 90, light=g4, s=1.1)
    P("candelabrum", 6.9, 4, 4.9, 215, light=g4)
    P("book_pile", -6.5, 4, 5.3, 120)
    P("bust", 5.2, 4, 5.3, 180, s=.9)
    P("candles_melted", 7.2, 8, -1.9, 0, light=g4)
    for x, y, z, yaw, nl in ((-7.98, 2.35, .25, 90, None), (0, 2.4, -5.72, 0, None), (7.98, 2.35, -1.75, -90, True), (0, 6.4, -5.72, 0, True)):
        P("wall_sconce", x if abs(x) > 1 else x, y, z, yaw, light="base", range=3.3, no_light=nl)
    K("rug_runner_4", 1.4, 0, .2, 0)
    K("rug_runner_4", -1.6, 0, 3.4, 90)
    P("chandelier", -1.4, 8.3, .4, 10, s=1.7, light=g1)
    K("chain_2", -1.4, 12, .4)
    K("chain_2", -1.4, 10, .4)
    P("banner", -4, 7.6, -5.86, 0, s=1.15)
    P("portrait_mage", -1.95, 5.9, -5.96, 0, s=1.4)
    P("banner", 5.4, 7.6, -5.86, 0, s=1.0)
    for x, y, z, yaw, s in ((-5.96, 3.95, -3.6, 90, .8), (-5.96, 3.95, 1.4, 90, .95), (-5.96, 7.95, -2.4, 90, 1.1), (5.96, 7.95, -3.4, -90, 1.1), (5.96, 3.95, -3.6, -90, .9)):
        P("ivy_hanging", x, y, z, yaw, s=s, group="plants")
    # Felix sleeps on a pile of books
    P("book_pile", -.40, 0, -3.42, 12, s=.92)
    P("book_pile", -.02, 0, -3.36, 98, s=.92)
    P("book_pile", .16, 0, -3.02, 200, s=.45)
    P("library_clutter", -.62, 0, -2.95, 25, s=1.1)
    L.mark("MARK_felix_library", -.2, .655, -3.4, 70, note="on the books", surface="books")
    L.mark("MARK_spawn", -2, 0, 4.2, 180)
    L.col("ceiling", [-8, 12, -6], [8, 12.4, 6])
    L.cam("concept", "library", [-.9, 1.95, 5.5], [-.3, 2.7, -4.2], 92)
    L.cam("gallery", None, [1.2, 10.2, 3.8], [-3.6, 2.6, -4.0], 88)
    n = dict(ambient=[.44, .42, .62], ambient_energy=.42, gain=dict(fire=1.5, candle=1.8, moon=1.7, magic=2.4), lit=["base", "INT_light_library_1"])
    L.save(room_presets(n, dict(ambient_energy=.55)), "dark_room")


# ================================================================ outside: castle front, bridge, forest ring 1
MM = {"tree_oak", "tree_oak_mossy", "tree_oak_red", "tree_pine", "tree_fir", "tree_dead", "tree_fir_low", "tree_pine_low", "fern", "fern_red", "bush",
      "rock_moss", "cliff_rock", "log", "ivy_hanging"}


def outside():
    kit = json.load(open(os.path.join(OUT, "outside_kit.json")))
    L = Level("outside", "Castle gate and forest ring 1", rect=dict(x=[-65, 65], z=[-55, 105]), size=[130, 160, 60], play=kit["play"], water_y=kit["water_y"],
              kill_y=-6.0, music="forest", path=kit["path"], branches=kit["branches"], clearings=kit["clearings"], multimesh=sorted(MM), multimesh_cell=26)
    gz = lambda x, z: round(float(S.ground(x, -z)), 2)
    for k in kit["kit"]:
        L.K(k, 0, 0, 0, id=k, **(dict(light="base", gain=2.6) if k == "castle_facade" else {}))
    trunks = []
    for i in kit["instances"]:
        a, (x, y, z) = i["asset"], i["pos"]
        if a == "tree_dead" and -2 < x < 10 and 34 < z < 50:
            continue                            # stood in the middle of the view from the forest to the gate
        light = "base" if a in ("lantern_pillar", "wall_torch", "candles_melted") else None
        if a == "banner":                       # the art shows long banners
            i["scale"] = 1.45
        L.put(a, x, y, z, i["yaw"], i["scale"], i["group"], light=light, no_light=True if a in ("wall_torch", "candles_melted") else None)
        if a in MM and not a.startswith(("fern", "ivy")):
            trunks.append((x, z, 1.1 * i["scale"] if a.startswith("tree") else 1.3 * i["scale"]))
    # trees close the view behind the mist of ring 2 and beyond the terrain
    rng = random.Random(5)
    for k in range(34):
        x = -34 + 2.2 * k + rng.uniform(-.8, .8)
        z = 103.2 + rng.uniform(-1, 1) if -5 < x < 10 else 107 + rng.uniform(-1, 3)
        L.put("tree_fir_low" if k % 3 else "tree_pine_low", x, gz(x, min(z, 104)) - .3, z, rng.uniform(0, 360), rng.uniform(.75, 1.05), "border")
    # lanterns lead along the path; candles mark the side branches
    for x, z, yaw in ((-6.9, 44.0, 60), (3.6, 57.6, -120), (3.4, 68.2, -60), (-11.6, 82.6, 80)):
        L.put("lantern_post", x, gz(x, z) - .05, z, yaw, 1.05, "path", light="base")
        trunks.append((x, z, .5))
    for x, z in ((12.0, 58.6), (-10.5, 47.0), (4.6, 73.8)):
        L.put("candles_melted", x, gz(x, z) - .02, z, 0, 1.2, "path", light="base", no_light=True)

    def free(x, z, r=1.2):
        """Nearest point without a trunk or a rock."""
        for rad in np.arange(0, 9, .5):
            for a in np.arange(0, 360, 30):
                px, pz = x + rad * math.cos(math.radians(a)), z + rad * math.sin(math.radians(a))
                if all((px - tx) ** 2 + (pz - tz) ** 2 > (r + tr) ** 2 for tx, tz, tr in trunks) and abs(px) < 50 and 28 < pz < 95 and gz(px, pz) > -1.6:
                    return round(px, 2), round(pz, 2)
        raise RuntimeError("no free spot")
    # ---- entry, respawn cache, Felix
    L.doors.append(dict(name="INT_door_hall", target="hall", kind="gate", instance="castle_gate", pos=[0, 0, -1], yaw=0, locked=False,
                        spawn="MARK_spawn_from_hall", use=[0, 0, .6], use_radius=2.4))
    L.mark("MARK_spawn_from_hall", 0, .1, 3.0, 0)
    L.mark("MARK_spawn", 0, .1, 3.0, 0)
    d = 4.0
    L.mark("MARK_felix_gate", -2.45, float(S.deck_z(d)) + .98, d, 30, note="on the bridge parapet", surface="bridge")
    x, z = free(-1.5, 36)
    L.mark("MARK_trophy_cache", x, gz(x, z), z, 180, note="default spot of the lost trophies when the place of death is unreachable")
    # ---- spawn zones by the walking distance from the gate
    zones = [("hare", 1, 9, 40, 7, 2, "near"), ("hare", 2, -13, 44, 7, 1, "near"), ("squirrel", 1, 14, 36, 5, 1, "near"), ("squirrel", 2, -15, 37, 5, 1, "near"),
             ("hedgehog", 1, 3, 47, 5, 1, "near"), ("hedgehog", 2, -20, 51, 6, 1, "near"),
             ("fox", 1, 34, 45, 9, 2, "mid"), ("fox", 2, 14, 65, 8, 1, "mid"), ("wolf", 1, -36, 62, 10, 3, "mid"),
             ("boar", 1, -22, 84, 9, 1, "far"), ("boar", 2, 8, 85, 8, 1, "far"), ("bear", 1, 29, 86, 9, 1, "far")]
    for kind, n, x, z, r, cnt, band in zones:
        x, z = free(x, z, 1.6)
        L.mark("MARK_beast_%s_%d" % (kind, n), x, gz(x, z), z, math.degrees(math.atan2(-x, 28 - z)), kind=kind, radius=r, count=cnt, band=band,
               distance=round(25 + math.hypot(x, z - 25), 1))
    p = kit["play"]
    L.areas += [dict(name="AREA_ring1", shape="box", min=[p["x"][0], -3, p["z"][0]], max=[p["x"][1], 14, p["z"][1]]),
                dict(name="AREA_bridge", shape="box", min=[-2.6, -1, 0], max=[2.6, 6, 25], note="beasts turn back here"),
                dict(name="AREA_ring2_blocked", shape="box", min=[-2, -1, 95.6], max=[7, 8, 98], needs="outside",
                     note="crimson mist; the door INT_door_ring2 hides FX_ring2_mist once ring 1 is cleared; ring2_barrier behind it stays, there the forest ends")]
    L.circle(5.4, 28.6, gz, 300)
    L.mark("MARK_spawn_from_ring2", 2.5, gz(2.5, 92.0) + .1, 92.0, 180)
    L.doors.append(dict(name="INT_door_ring2", target="ring2", kind="way", instance="outside_terrain", pos=[2.5, gz(2.5, 96.4), 96.4], yaw=180, locked=False, spawn="MARK_spawn_from_ring2",
                        use=[2.5, gz(2.5, 95.0), 95.0], use_radius=2.8, needs="outside", closed="way_mist", hides=["FX_ring2_mist"]))
    L.fx.append(dict(name="FX_ring2_mist", kind="mist_wall", pos=[2.5, gz(2.5, 96.4) - .6, 96.4], size=[13, 8], layers=4, depth=2.4, color=[.11, .006, .022], amount=dict(night=1.0, dawn=1.0)))
    for n, (x, z, w, h) in enumerate(((-30, 99, 40, 11), (33, 99, 40, 11), (-55, 72, 34, 10), (55, 78, 34, 10))):
        L.fx.append(dict(name="FX_far_mist_%d" % (n + 1), kind="mist_wall", pos=[x, gz(x, min(z, 104)) - 1, z], size=[w, h], layers=2, depth=3.0,
                         color=[.06, .005, .02], amount=dict(night=1.0, dawn=0.0), yaw=0 if abs(x) < 50 else 90))
    L.cam("exterior", "castle_exterior_night", [-1.2, 2.5, 47.5], [1.6, 13.4, 0], 80)
    L.cam("forest", "forest_edge_night", [2.2, 1.9, 57.5], [-2.4, 11.0, 0], 80)
    L.cam("bridge", None, [0, 2.5, 5.0], [-1.2, .7, 40], 66)
    L.cam("path", None, [4.4, 1.7, 52.0], [3.0, 2.0, 80], 66)
    L.cam("ring2", None, [-5.4, 1.8, 87.0], [3.4, 2.4, 100], 62)
    moon = [-.42, .56, -.80]
    sky = dict(top=[.006, .013, .058], horizon=[.026, .034, .115], haze=[.075, .016, .070], moon_dir=moon, moon_size=.115, clouds=.8, stars=.8)
    night = dict(lit="base", background="sky", sky=sky, ambient=[.34, .42, .80], ambient_energy=.5, exposure=1.0, glow=.45, saturation=1.1, contrast=1.08,
                 beams=.3, fog=dict(color=[.030, .028, .085], density=.0032, sky=.0, height=-1.0, height_density=.06),
                 sun=dict(dir=moon, color=[.55, .68, 1.0], energy=1.12, shadow=True),
                 fill=dict(dir=[.45, .62, .64], color=[.42, .52, .95], energy=.42, shadow=False),
                 gain=dict(fire=2.4, candle=2.4, moon=2.0, magic=2.0), moat=dict(moon_strength=1.6, glow_strength=1.2))
    ds = [.55, .16, .82]
    dawn = dict(night, sky=dict(top=[.10, .17, .40], horizon=[.62, .32, .27], haze=[.95, .52, .26], moon_dir=ds, moon_size=.045, clouds=.6, stars=0.0,
                                moon_color=[1.0, .86, .62]),
                ambient=[.70, .62, .74], ambient_energy=.62, saturation=1.1, contrast=1.0, lit="none", fog=dict(color=[.72, .44, .33], density=.0026, sky=.0, height=-.5, height_density=.018),
                sun=dict(dir=[.55, .30, .78], color=[1.0, .74, .52], energy=1.7, shadow=True), fill=dict(dir=[-.5, .7, -.5], color=[.62, .66, .95], energy=.35, shadow=False),
                moat=dict(moon_strength=0.0, glow_strength=.25, day=True, sky=[.62, .46, .48]))
    night["warm"] = [1.0, .80, .60]
    L.save(dict(night=night, dawn=dawn), "night")


def ring(n):
    import rings_layout
    return lambda: getattr(rings_layout, n)(Level)


def room(n):
    import rooms_layout
    return lambda: rooms_layout.ROOMS[n](Level, room_presets)


ALL = dict(hall=hall, bedroom=bedroom, forge=forge, greenhouse=greenhouse, library=library, outside=outside, ring2=ring("ring2"), ring3=ring("ring3"), ring4=ring("ring4"),
           **{n: room(n) for n in ("observatory", "armory", "potions", "gallery", "mother")})
if __name__ == "__main__":
    for n in sys.argv[1:] or ALL:
        ALL[n]()
