"""Layouts of the rings 2 to 4: ring2 thicket, ring3 swamp, ring4 Heart. Called by build_levels.py; the shape of the ground is rings_shape.py.

Everything that a player sees first is put by hand next to its concept art, the rest is scattered around the paths.
"""
import math
import random
import numpy as np
from outside_shape import fbm, smooth
from rings_shape import R2, R3, R4

RADIUS = {"giant_tree": 2.9, "tree_oak": 1.3, "tree_oak_mossy": 1.3, "tree_oak_red": 1.3, "tree_pine": .8, "tree_fir": .8, "tree_dead": .7, "tree_fir_low": .8, "tree_pine_low": .8,
          "willow_dead": 1.4, "rock_moss": 1.2, "cliff_rock": 3.0, "log": 1.9, "bush": .5, "hollow_log": 2.6, "root_barrier": 2.6, "mushroom_giant": .8, "mushroom_small": .4,
          "forester_hut": 4.6, "skull_lantern": .5, "lantern_post": .5, "standing_stone": 1.7, "ruin_wall": 3.6, "gravestone": .7, "grave_angel": 1.6, "tomb": 1.2,
          "sunken_house": 5.0, "sunken_belfry": 3.4, "boat_wreck": 1.9, "brazier": .6, "candles_melted": .3}
MMS = {"wall_2x4", "wall_4x4", "wall_arch_4x4", "wall_window_4x4", "wall_window_lit_4x4", "wall_r9_plain", "wall_r9_window", "ruin_wall", "standing_stone", "tree_oak", "tree_oak_mossy", "tree_oak_red", "tree_pine", "tree_fir", "tree_dead", "tree_fir_low", "tree_pine_low", "bush", "fern", "fern_red", "rock_moss", "cliff_rock", "log",
       "reeds", "gravestone", "boardwalk_4", "boardwalk_2", "cover_green", "cover_red", "cover_sedge", "mushroom_small", "root_barrier", "giant_tree"}


class Scene:
    def __init__(s, Level, ring, title, music, **kw):
        s.r = ring
        x0, x1, z0, z1 = ring.play
        s.L = Level(ring.id, title, rect=dict(x=list(ring.X), z=list(ring.Z)), size=[ring.X[1] - ring.X[0], ring.Z[1] - ring.Z[0], 60], play=dict(x=[x0, x1], z=[z0, z1]),
                    kill_y=-6.0, music=music, path=s.poly(ring.path), branches=[s.poly(b) for b in ring.branches],
                    clearings=[dict(name=n, pos=[x, s.gz(x, z), z], radius=r) for x, z, r, n in ring.clear], multimesh=sorted(MMS), multimesh_cell=30, **kw)
        s.taken = []
        s.rng = random.Random(ring.seed)
        s.L.K(ring.id + "_terrain", 0, 0, 0, id=ring.id + "_terrain")

    def poly(s, P):
        return [[round(float(x), 2), s.gz(x, z), round(float(z), 2)] for x, z in P]

    def gz(s, x, z):
        return round(float(s.r.ground(x, z)), 2)

    def put(s, asset, x, z, yaw=0.0, k=1.0, dy=-.05, y=None, group="dressing", block=True, **kw):
        s.L.put(asset, x, (s.gz(x, z) if y is None else y) + dy, z, yaw, k, group, **kw)
        if block and asset in RADIUS:
            s.taken.append((x, z, RADIUS[asset] * k))

    def free(s, x, z, r):
        return all((x - a) ** 2 + (z - b) ** 2 > (r + c) ** 2 for a, b, c in s.taken)

    def spot(s, x, z, r=1.2):
        """The nearest free point."""
        for rad in np.arange(0, 10, .5):
            for a in np.arange(0, 360, 30):
                px, pz = x + rad * math.cos(math.radians(a)), z + rad * math.sin(math.radians(a))
                if s.free(px, pz, r) and s.r.edge(px, pz) > 3:
                    return round(px, 2), round(pz, 2)
        raise RuntimeError("no free spot at %s %s" % (x, z))

    def grow(s, kinds, count, r, lo, hi, dmin, inner=1.5, clump=0.0, near=(1.2, 3.4), dy=-.03, group="undergrowth", ok=None, edge=0.0, clear=.4, dmax=99.0):
        """Scatters plants: `dmin` metres off the paths, `clump` = share that gathers around trunks and rocks."""
        c, trunks = 0, [t for t in s.taken if t[2] > .6]
        for _ in range(count * 60):
            if c >= count:
                break
            if s.rng.random() < clump and trunks:
                t = s.rng.choice(trunks)
                a, q = s.rng.uniform(0, 6.28), t[2] * .6 + s.rng.uniform(*near)
                x, z = t[0] + q * math.cos(a), t[1] + q * math.sin(a)
            else:
                x, z = s.rng.uniform(*s.r.X), s.rng.uniform(*s.r.Z)
            if s.r.edge(x, z) < edge or not dmin < float(s.r.path_dist(x, z)) < dmax or float(s.r.clear_mask(x, z)) > clear or (ok and not ok(x, z)):
                continue
            if r > .3 and not s.free(x, z, r):
                continue
            a = s.rng.choice(kinds)
            s.L.put(a, x, s.gz(x, z) + dy, z, s.rng.uniform(0, 360), s.rng.uniform(lo, hi), group)
            if r > .3:
                s.taken.append((x, z, r))
            c += 1
        return c

    def cover(s, kinds, count, dmin, lo, hi, clear=.75, ok=None):
        """Low leaves: dense along the paths where they are seen, thinner in the wood."""
        names = [k for k, w in kinds for _ in range(w)]
        c = 0
        for _ in range(count * 40):
            if c >= count:
                break
            x, z = s.rng.uniform(s.r.play[0] - 2, s.r.play[1] + 2), s.rng.uniform(s.r.play[2] - 3, s.r.play[3] + 2)
            d = float(s.r.path_dist(x, z))
            if d < dmin or s.rng.random() > (1.0 if d < 7 else .30) or float(s.r.clear_mask(x, z)) > clear or (ok and not ok(x, z)) or abs(s.gz(x + .7, z) - s.gz(x - .7, z)) + abs(s.gz(x, z + .7) - s.gz(x, z - .7)) > 1.1:      # on a steep bank they would float
                continue
            red = float(fbm(x, z, 8, s.r.seed + 5, 2)) > .56
            s.L.put(names[-1] if red and len(kinds) > 1 else names[0], x, s.gz(x, z) - .02, z, s.rng.uniform(0, 360), s.rng.uniform(lo, hi), "cover")
            c += 1

    def border(s, kinds, step=3.0, rows=((1.5, 1.0), (5.5, 1.1)), k=(.8, 1.15)):
        """Rows of cheap trees outside the border close the view."""
        x0, x1, z0, z1 = s.r.play
        for off, kk in rows:
            a, b, c, d = x0 - off, x1 + off, z0 - off, z1 + off
            P = [(a, c), (b, c), (b, d), (a, d), (a, c)]
            for (ax, az), (bx, bz) in zip(P[:-1], P[1:]):
                n = int(math.hypot(bx - ax, bz - az) / step)
                for i in range(n):
                    t = (i + s.rng.uniform(.1, .9)) / n
                    x, z = ax + (bx - ax) * t + s.rng.uniform(-.8, .8), az + (bz - az) * t + s.rng.uniform(-.8, .8)
                    if s.free(x, z, .8):
                        s.L.put(s.rng.choice(kinds), x, s.gz(x, z) - .3, z, s.rng.uniform(0, 360), s.rng.uniform(*k) * kk, "border")

    def zone(s, kind, n, x, z, r, count, band, **kw):
        x, z = s.spot(x, z, 1.7)
        s.L.mark("MARK_beast_%s_%s_%d" % ("r" + s.r.id[-1], kind, n), x, s.gz(x, z), z, math.degrees(math.atan2(-x, -10 - z)), kind=kind, radius=r, count=count, band=band,
                 distance=round(math.hypot(x, z), 1), **kw)

    def way(s, target, x, z, yaw, spawn=3.2, name=None, **kw):
        """A way to another level that is no door: a gap between the trees."""
        dx, dz = math.sin(math.radians(yaw)), math.cos(math.radians(yaw))
        nm = "INT_door_" + (name or target)
        sp = "MARK_spawn_from_" + target
        sx, sz = x + dx * spawn, z + dz * spawn
        s.L.mark(sp, sx, s.gz(sx, sz) + .1, sz, yaw)
        s.L.doors.append(dict(name=nm, target=target, kind="way", instance=s.r.id + "_terrain", pos=[x, s.gz(x, z), z], yaw=yaw % 360, locked=False, spawn=sp,
                              use=[round(x + dx, 2), s.gz(x + dx, z + dz), round(z + dz, 2)], use_radius=2.6, **kw))

    def circle(s, x, z, yaw=0.0):
        s.L.circle(x, z, s.gz, yaw)
        s.taken.append((x, z, 1.0))

    def letter(s, n, asset, x, z, yaw=0.0, k=1.0, y=None, stand=(0, 1.0), group="secret"):
        """A page of Leo or an old story lying around. Texts: lore.json, letters."""
        nm = "%s_letter_%d" % (s.r.id, n)
        s.put(asset, x, z, yaw, k, y=y, dy=0, id=nm, group=group, block=False)
        a = math.radians(yaw)
        sx, sz = x + stand[0] * math.cos(a) + stand[1] * math.sin(a), z - stand[0] * math.sin(a) + stand[1] * math.cos(a)
        s.L.station("letter", nm, x, s.gz(x, z) if y is None else y, z, yaw, radius=1.7, stand=[round(sx, 2), s.gz(sx, sz), round(sz, 2)], stand_yaw=round((yaw + 180) % 360, 1), letter="%s_%d" % (s.r.id, n))
        s.L.stations[-1]["name"] = "INT_station_%s" % nm


def moonlit(moon, top, horizon, haze, ambient, amb_e, fog, dens, sun, sun_e, fill, gain, moat=None, size=.15, clouds=.8, stars=.7, **kw):
    d = dict(lit="base", background="sky", sky=dict(top=top, horizon=horizon, haze=haze, moon_dir=moon, moon_size=size, clouds=clouds, stars=stars), ambient=ambient, ambient_energy=amb_e,
             exposure=1.0, glow=.5, saturation=1.12, contrast=1.08, beams=.3, fog=dict(color=fog, density=dens, sky=.0, height=-1.0, height_density=.05),
             sun=dict(dir=moon, color=sun, energy=sun_e, shadow=True), fill=dict(dir=[.4, .6, -.7], color=fill, energy=.5, shadow=False),
             gain=dict(fire=gain, candle=gain, moon=gain, magic=gain), warm=[1.0, .80, .60])
    if moat:
        d["moat"] = moat
    d.update(kw)
    return d


def sunrise(night, top, horizon, haze, ambient, fog, sun, dens=.0028, moat=None, **kw):
    ds = [.30, .16, .92]
    return dict(night, sky=dict(top=top, horizon=horizon, haze=haze, moon_dir=ds, moon_size=.045, clouds=.6, stars=0.0, moon_color=[1.0, .86, .62]), ambient=ambient, ambient_energy=.66, saturation=1.1,
                contrast=1.0, lit="none", fog=dict(color=fog, density=dens, sky=.0, height=-.5, height_density=.05), sun=dict(dir=[.42, .34, .82], color=sun, energy=1.8, shadow=True),
                fill=dict(dir=[-.5, .7, -.5], color=[.62, .70, .95], energy=.4, shadow=False), **(dict(moat=moat) if moat else {}), **kw)


# ================================================================ 2: the thicket (concept/locations/thicket_night.png)
def ring2(Level):
    s = Scene(Level, R2, "Thicket", "forest", terrain=dict(tint=[1.10, .94, .86], brightness=1.3, path_brightness=1.8))
    put, L = s.put, s.L
    # ---- the view of the art: from (1.5, 9) to +z; the hut on the left hand (+x), the arch over the path, the wall of roots on the right
    put("forester_hut", 13.2, 28.5, 218, 1.0, light="base", gain=2.2)
    put("skull_lantern", 7.3, 23.4, 200, 1.05, light="base", gain=1.6)
    put("root_bridge", -1.4, 35.0, 6, 1.55, dy=-.5)
    s.taken += [(-9.0, 35.8, 2.4), (6.2, 34.3, 2.4)]
    for x, z, yaw, k in ((-9.6, 34.8, 14, 1.15), (-13.8, 37.0, 215, 1.2), (-17.6, 40.6, 40, 1.1)):
        put("root_barrier", x, z, yaw, k, dy=-.3)
    put("hollow_log", 6.4, 16.6, 238, .72, dy=-.2)
    for x, z, yaw, k, li in ((8.6, 14.4, 30, 1.15, 1), (10.6, 18.0, 130, .8, 0), (-6.0, 14.2, 200, 1.05, 1), (-7.6, 47.0, 80, 1.2, 1), (8.4, 58.5, 10, 1.35, 1), (-9.0, 62.0, 150, 1.0, 0), (30.5, 69.5, 60, 1.2, 1),
                             (-38.5, 60.0, 100, 1.3, 1), (38.6, 44.0, 200, 1.1, 1), (-7.5, 86.0, 40, 1.0, 1)):
        put("mushroom_giant", x, z, yaw, k, light="base", no_light=None if li else True, gain=1.5)
    n = 0
    for cx, cz, m in ((7.0, 11.4, 5), (9.6, 21.2, 4), (-5.4, 17.6, 4), (4.8, 32.4, 3), (-6.0, 27.0, 3), (-5.0, 51.5, 4), (6.8, 63.0, 4), (28.5, 52.0, 4), (-26.0, 45.0, 4), (-23.0, 74.0, 4), (14.0, 82.0, 3),
                      (5.5, 90.0, 3), (-31.0, 77.0, 3), (36.0, 37.0, 4), (22.0, 30.0, 3)):
        for i in range(m):
            for _ in range(20):
                a, q = s.rng.uniform(0, 6.28), s.rng.uniform(.3, 2.2)
                x, z = cx + q * math.cos(a), cz + q * math.sin(a)
                if s.free(x, z, .35) and s.r.path_dist(x, z) > 1.9:
                    put("mushroom_small", x, z, s.rng.uniform(0, 360), s.rng.uniform(.5, 1.1), light="base", no_light=None if i == 0 and n % 2 == 0 else True, gain=1.4)
                    break
        n += 1
    for x, z, yaw, k in ((-13, 24, 20, .95), (22, 17, 140, 1.0), (-17, 8, 250, .9), (17.5, 45.5, 160, 1.05), (10.5, 45, 30, .85), (-17, 53, 110, 1.0), (-13, 72, 200, .95), (17, 69, 300, 1.0), (-40, 38, 30, 1.0),
                         (42, 55, 90, 1.0), (-40, 78, 160, 1.05), (39, 84, 220, 1.05), (17, 12, 60, .8), (-27, 25, 330, .95), (19, 98, 10, 1.05), (-19, 99, 130, 1.05), (22, 114, 200, 1.1), (-22, 113, 80, 1.1),
                         (9.5, 128.5, 40, 1.0), (-10, 128.5, 280, 1.0)):
        put("giant_tree", x, z, yaw, k, dy=-.35, group="trees")
    for x, z, yaw, k in ((-8.8, 10.5, 40, .95), (-10.2, 19, 200, 1.0), (9.8, 6.0, 120, .9), (7.0, 41.0, 250, .95), (-9.4, 43, 10, .9)):       # red crowns hang into the picture
        put("tree_oak_red", x, z, yaw, k, dy=-.15, group="trees")
    for x, z, k, yaw in ((3.6, 7.2, .8, 20), (5.4, 9.2, .6, 200), (-3.8, 11.2, .5, 80), (-4.6, 20.5, .8, 140), (4.2, 20.8, .55, 30), (5.2, 27.6, .6, 300), (-5.8, 31.8, .7, 10), (3.8, 42.0, .7, 70), (15.6, 22.2, .9, 60),
                         (10.2, 32.8, 1.0, 190), (18.0, 18.6, 1.1, 260)):
        put("rock_moss", x, z, yaw, k, dy=-.15, group="rocks")
    # ---- the bank before the arena and the roots in its gap; the second roots close the short way behind the hut
    for x in (-43, -36.5, -30, -23.5, -17, -11, -6.4, 6.4, 11, 17, 23.5, 30, 36.5, 43):
        put("cliff_rock", x + s.rng.uniform(-.5, .5), 96 + s.rng.uniform(-.8, .8), s.rng.uniform(0, 360), s.rng.uniform(.72, .95), dy=-1.2, group="rocks")
    L.col("arena_bank_left", [3.6, -2, 94.0], [46, 12, 98])
    L.col("arena_bank_right", [-46, -2, 94.0], [-3.6, 12, 98])
    s.gates = []

    def roots(name, places, needs="fire", **kw):
        ids = []
        for i, (x, z, yaw, k) in enumerate(places):
            ids.append("%s_%d" % (name, i))
            put("root_barrier", x, z, yaw, k, dy=-.2, id=ids[-1], group="gate")
        c = [sum(p[i] for p in places) / len(places) for i in (0, 1)]
        s.gates.append(dict(name=name, needs=needs, instances=ids, pos=[round(c[0], 2), round(s.gz(*c) + 1.2, 2), round(c[1], 2)], radius=round(1.6 + .6 * len(places), 1), **kw))
    roots("GATE_r2_arena", [(-1.9, 95.4, 4, 1.0), (1.9, 95.9, 184, 1.0)])
    roots("GATE_r2_short", [(20.6, 29.2, 40, 1.05)])
    s.L.d["gates"] = s.gates
    L.col("short_left", [17.4, -2, 31.4], [19.6, 6, 37.5])
    L.col("short_right", [22.9, -2, 21.5], [24.6, 6, 27.2])
    put("cliff_rock", 18.4, 34.8, 40, .75, dy=-1.0, group="rocks")
    put("cliff_rock", 24.2, 24.2, 140, .75, dy=-1.0, group="rocks")
    # ---- arena: a ring of roots, mushrooms give the light
    for i in range(11):
        a = math.radians(40 + i * 280 / 10)
        x, z = 16.4 * math.sin(a), 111 - 15.6 * math.cos(a)
        low = min(s.gz(x + 2.6 * math.cos(a) * t - 1.4 * u * math.sin(a), z + 2.6 * math.sin(a) * t + 1.4 * u * math.cos(a)) for t in (-1, 0, 1) for u in (0, 1))
        k = s.rng.uniform(1.25, 1.7)
        put("root_barrier", x, z, math.degrees(math.atan2(-x, 111 - z)) + s.rng.uniform(-10, 10), k, y=low, dy=-.45 * k)
    for i, a in enumerate((50, 110, 180, 250, 310)):
        x, z = 14.2 * math.sin(math.radians(a)), 111 - 13.4 * math.cos(math.radians(a))
        put("mushroom_giant", x, z, a, 1.0 + .15 * (i % 2), light="base", gain=1.5, no_light=None if i != 2 else True)
    for x, z, yaw in ((3.4, 91.6, -130), (-3.2, 76.0, 100), (3.0, 48.4, -100), (-16.6, 33.2, 40), (17.5, 56.4, 170), (30.5, 63.5, 200)):
        x, z = s.spot(x, z, .5)
        put("skull_lantern", x, z, yaw, 1.0, light="base", gain=1.4)
    # ---- secrets and letters
    s.letter(1, "book_pile", 9.9, 25.4, 218, 1.0)
    s.letter(2, "chest", 35.6, 40.2, 250, 1.0)
    s.letter(3, "book_pile", -35.6, 55.4, 120, 1.0)
    put("candles_melted", 36.9, 41.0, 0, 1.2, light="base", gain=1.4)
    put("candles_melted", -36.4, 54.6, 0, 1.2, light="base", gain=1.4)
    put("barrel", 9.4, 23.6, 30, .9)
    # ---- the forest around
    s.grow(["tree_fir", "tree_pine", "tree_oak_mossy", "tree_oak_red", "tree_dead"], 26, 2.3, .8, 1.15, 4.6, dy=-.15, group="trees", edge=2.0, clear=.2, dmax=9.5)
    s.grow(["tree_fir_low", "tree_fir_low", "tree_pine_low"], 40, 2.0, .8, 1.15, 9.0, dy=-.15, group="trees", edge=1.0, clear=.2)
    s.border(["tree_fir_low", "tree_fir_low", "tree_pine_low"], 4.6, k=(.95, 1.35))
    s.grow(["rock_moss"], 28, 1.1, .4, 1.2, 2.6, dy=-.16, group="rocks", edge=-2)
    s.grow(["log"], 9, 2.0, .7, 1.05, 3.6, dy=-.1, group="rocks", edge=2)
    s.grow(["bush"], 50, .6, .7, 1.4, 2.4, clump=.4, edge=-3, clear=.55)
    s.grow(["fern", "fern", "fern_red"], 105, .2, .7, 1.5, 1.7, clump=.55, edge=-3, clear=.6)
    s.grow(["fern_red", "fern"], 34, .2, .6, 1.2, 1.5, dmax=4.0, clear=.7)
    s.cover([("cover_green", 3), ("cover_red", 1)], 1500, 1.15, .8, 1.5)
    # ---- ways, posts, beasts
    s.circle(4.6, 121.2, 205)
    L.mark("MARK_spawn", 0, s.gz(0, 1.5) + .1, 1.5, 0)
    s.way("outside", 0, -2.6, 0)
    s.way("ring3", 0, 124.5, 180, needs="ring2")
    x, z = s.spot(-2.6, 3.0, .4)
    L.mark("MARK_felix_ring2", x, s.gz(x, z), z, 60)
    x, z = s.spot(1.5, 6)
    L.mark("MARK_trophy_cache", x, s.gz(x, z), z, 180)
    for a in (("hare", 1, -7, 6, 6, 2, "near"), ("squirrel", 1, 6, 48, 6, 2, "near"), ("hedgehog", 1, -12, 40, 6, 1, "near"),
              ("stag", 1, 0, 58, 9, 1, "mid"), ("stag", 2, -29, 69, 9, 2, "far"), ("lynx", 1, 1.5, 44, 7, 1, "mid"), ("lynx", 2, 31, 61, 9, 2, "mid"), ("owl", 1, -33, 51, 9, 2, "mid"), ("owl", 2, 6, 84, 8, 1, "far"),
              ("wolf", 1, 24, 80, 8, 2, "far"), ("boar", 1, -18, 77, 7, 1, "far")):
        s.zone(*a)
    L.mark("MARK_beast_r2_leshy_1", 0, s.gz(0, 116), 116, 180, kind="leshy", radius=12, count=1, band="far", distance=116.0, boss=True)
    x0, x1, z0, z1 = R2.play
    L.areas += [dict(name="AREA_ring2", shape="box", min=[x0, -6, z0], max=[x1, 24, z1]),
                dict(name="AREA_arena", shape="box", min=[-16, -4, 98.5], max=[16, 14, 127], boss="ZONE_r2_leshy_1", lock=[0, 97.5])]
    for n, (x, z, w, h, yaw) in enumerate(((0, -5.5, 26, 9, 0), (-30, 100, 44, 12, 0), (30, 100, 44, 12, 0), (0, 129.5, 60, 13, 0), (-46, 60, 90, 12, 90), (46, 60, 90, 12, 90), (0, 47, 16, 5, 0))):
        L.fx.append(dict(name="FX_mist_%d" % (n + 1), kind="mist_wall", pos=[x, s.gz(x, min(z, 128)) - 1, z], size=[w, h], layers=2, depth=3.0, color=[.055, .006, .022] if n else [.05, .006, .03],
                         amount=dict(night=.9 if n < 6 else .8, dawn=0.0), yaw=yaw))
    L.cam("art", "thicket_night", [1.7, 2.1, 8.2], [.6, 3.6, 38], 74)
    L.cam("glade", None, [-1.5, 2.0, 45.0], [2.0, 2.0, 66], 70)
    L.cam("west", None, [-24, 2.2, 40], [-34, 2.0, 56], 70)
    L.cam("east", None, [23.5, 2.4, 54], [34, 2.0, 66], 70)
    L.cam("arena", None, [0, 2.4, 99.5], [0, 2.8, 116], 74)
    L.cam("back", None, [0, 2.0, 24], [2, 2.5, 0], 70)
    moon = [-.30, .40, .86]
    night = moonlit(moon, [.006, .014, .065], [.040, .050, .150], [.120, .020, .070], [.36, .46, .86], .62, [.040, .036, .105], .0052, [.56, .70, 1.0], 1.35, [.45, .55, 1.0], 2.2, size=.105)
    dawn = sunrise(night, [.12, .22, .42], [.70, .42, .26], [1.0, .62, .28], [.72, .70, .66], [.62, .50, .30], [1.0, .80, .52])
    L.save(dict(night=night, dawn=dawn), "night")
    return s


# ================================================================ 3: the swamp (concept/locations/swamp_night.png)
def ring3(Level):
    W = -.05
    s = Scene(Level, R3, "Swamp", "swamp", terrain=dict(tint=[.80, .98, .86], brightness=1.05, path_brightness=1.1), mire=dict(slow=-.27, deep=-1.0, speed=.55, seconds=1.1, damage=12))
    put, L, rng = s.put, s.L, s.rng
    walks = []

    def walk(ax, az, bx, bz, crooked=1.0):
        """Planks on posts from a to b; the deck lies at .30."""
        d = math.hypot(bx - ax, bz - az)
        yaw = math.degrees(math.atan2(bx - ax, bz - az))
        n4, rest = int(d // 4), d % 4
        two = 0 if rest <= .4 else 1 if rest <= 2 else 2
        L.K("boardwalk_ramp", ax + (bx - ax) * -.35 / d, .02, az + (bz - az) * -.35 / d, yaw + 180)
        for i in range(n4 + two):
            ln = 4.0 if i < n4 else 2.0
            c = i * 4 + 2.0 if i < n4 else d - 1.0 if i == n4 + two - 1 else n4 * 4 + 1.0
            side = rng.uniform(-.14, .14) * crooked
            x, z = ax + (bx - ax) * c / d + math.cos(math.radians(yaw)) * side, az + (bz - az) * c / d - math.sin(math.radians(yaw)) * side
            L.K("boardwalk_4" if ln == 4 else "boardwalk_2", x, rng.uniform(-.015, .015), z, yaw + rng.uniform(-2.2, 2.2) * crooked + (180 if rng.random() < .5 else 0))
        L.K("boardwalk_ramp", bx + (bx - ax) * .35 / d, .02, bz + (bz - az) * .35 / d, yaw)
        walks.append((ax, az, bx, bz))
        for q in np.arange(0, d, 1.5):
            s.taken.append((ax + (bx - ax) * q / d, az + (bz - az) * q / d, 1.5))

    walk(0, 8.6, 0, 24.6)
    walk(-1.0, 27.2, -5.4, 34.6)
    L.K("boardwalk_deck", -6.0, 0, 36.0, 0)
    s.taken.append((-6, 36, 2.2))
    walk(-6.0, 37.9, -6.0, 45.2)
    walk(-7.9, 36.2, -20.6, 37.8)
    walk(4, 64.0, 4, 76.2)
    walk(2.6, 26.6, 16.0, 27.9)
    # ---- the village that went down, as in the art: the belfry at the end of the planks, huts to both sides
    put("sunken_belfry", 2.6, 34.0, 192, 1.35, y=-.35, dy=0)
    for x, z, y in ((.9, 32.2, 1.6), (4.6, 32.0, 1.6), (2.4, 32.4, 4.4)):
        L.put("lantern_hanging", x, y + .9, z, 0, 1.0, "dressing", light="base", gain=2.0)
    put("sunken_house", 12.5, 19.6, 205, .95, y=-.25, dy=0)
    put("sunken_house", 14.5, 41.0, 240, 1.0, y=-.4, dy=0)
    put("sunken_house", -13.0, 27.5, 150, 1.0, y=-.3, dy=0)
    put("sunken_house", -16.5, 51.5, 70, .95, y=-.3, dy=0)
    put("sunken_house", 13.0, 70.0, 265, .9, y=-.5, dy=0)
    put("sunken_house", -9.0, 66.0, 100, .9, y=-.6, dy=0)
    for x, z, y, yaw in ((10.7, 18.7, 1.35, 0), (11.0, 39.2, 1.2, 0), (-10.9, 28.6, 1.25, 0), (-13.6, 51.0, 1.45, 0)):
        L.put("lantern_hanging", x, y + .9, z, yaw, 1.0, "dressing", light="base", gain=1.6)
    put("boat_wreck", 3.6, 14.6, 205, .9, y=-.35, dy=0, light="base", gain=1.8)
    put("boat_wreck", 7.6, 44.0, 30, .85, y=-.45, dy=0, light="base", no_light=True)
    put("boat_wreck", -25.5, 43.0, 80, .9, y=-.40, dy=0, light="base", gain=1.6)
    put("boat_wreck", 25.5, 66.5, 200, .9, y=-.40, dy=0, light="base", gain=1.6)
    for x, z, yaw in ((-2.6, 7.4, 30), (2.6, 23.9, 200), (-8.9, 47.6, 60), (6.6, 62.6, 330), (6.3, 77.6, 210), (-4.6, 85.4, 60), (2.2, 97.0, 200), (-20.8, 39.8, 90), (-31.8, 57.0, 80), (30.2, 61.6, 260), (15.6, 86.0, 180),
                      (-2.4, 101.0, 20), (16.8, 29.6, 200)):
        put("skull_lantern", x, z, yaw, 1.0, dy=-.12, light="base", gain=.95)
    for x, z, yaw, k in ((8.0, 13.0, 60, 1.0), (-8.5, 17.0, 200, 1.0), (6.6, 34.0, 20, .85), (-13.5, 40.5, 300, .9), (13.0, 52.0, 120, .95), (-14.5, 62.0, 10, .95), (12.6, 79.0, 200, .9), (-13.0, 82.0, 100, .95), (-28.0, 32.0, 40, 1.0),
                         (-41.0, 56.0, 90, 1.0), (-26.5, 68.0, 210, .95), (24.0, 36.5, 330, .85), (39.0, 45.0, 170, 1.0), (40.0, 72.0, 90, 1.0), (25.0, 78.0, 20, .9), (24.0, 14.0, 250, .95), (-24.0, 12.0, 60, .95),
                         (-19.0, 101.0, 30, 1.05), (19.5, 103.0, 210, 1.05), (-19.0, 120.0, 140, 1.05), (19.0, 121.0, 310, 1.05), (-8.0, 129.0, 180, .95), (9.5, 129.0, 20, .95)):
        put("willow_dead", x, z, yaw, k, dy=-.35, group="trees")
    # ---- red crystals grow over the first planks: only a piercing blow or shot breaks them
    ids = []
    for i, (x, yaw, k) in enumerate(((-1.25, 20, 5.0), (.05, 200, 5.6), (1.3, 100, 4.8))):
        ids.append("GATE_r3_entry_%d" % i)
        put("crystal_cluster", x, 8.3 + .25 * (i % 2), yaw, k, dy=-.3, id=ids[-1], group="gate", block=False, light="base", gain=1.5)
    L.col("GATE_r3_entry", [-2.0, -1, 7.9], [2.0, 3.2, 8.9])
    s.L.d["gates"] = [dict(name="GATE_r3_entry", needs="pierce", instances=ids + ["COL_GATE_r3_entry"], pos=[0, 1.3, 8.4], radius=2.4)]
    # ---- secrets and letters
    s.letter(1, "book_pile", -8.6, 50.6, 70, 1.0)
    s.letter(2, "chest", 33.0, 38.6, 240, 1.0)
    s.letter(3, "book_pile", -36.0, 60.0, 90, 1.0)
    for x, z in ((-8.9, 49.6), (34.0, 37.6), (-36.6, 59.0), (31.6, 39.8)):
        put("candles_melted", x, z, 0, 1.2, light="base", gain=1.5)
    put("barrel", -3.2, 53.6, 20, .9)
    put("barrel", -2.4, 54.4, 80, .8)
    for x, z, yaw, k in ((-9.6, 53.6, 60, .9), (-7.4, 55.2, 30, .85), (-34.6, 44.8, 200, .9), (35.4, 68.4, 100, .9)):
        put("gravestone", x, z, yaw, k)
    # ---- plants
    low = lambda x, z: -1.3 < float(R3.ground(x, z)) < .1
    dry = lambda x, z: float(R3.ground(x, z)) > .12
    for ax, az, bx, bz in walks:                                                      # reeds stand along the planks
        d = math.hypot(bx - ax, bz - az)
        for i in range(int(d / 2.2)):
            t, side = rng.uniform(4.0 if az < 10 else 1.5, d), rng.choice((-1, 1)) * rng.uniform(2.9, 5.2)
            x, z = ax + (bx - ax) * t / d + side * (bz - az) / d, az + (bz - az) * t / d - side * (bx - ax) / d
            if low(x, z) and s.free(x, z, .2) is not None:
                L.put("reeds", x, max(s.gz(x, z), -.7) + .05, z, rng.uniform(0, 360), rng.uniform(.5, .85), "undergrowth")
    s.grow(["reeds"], 70, .2, .7, 1.05, 3.6, ok=low, clear=.5, dmax=11.0, group="undergrowth", dy=.05)
    s.grow(["willow_dead", "tree_dead", "tree_dead"], 22, 2.0, .75, 1.05, 6.0, dy=-.3, group="trees", edge=2.0, clear=.2)
    s.grow(["tree_fir_low", "tree_pine_low", "tree_dead"], 26, 1.6, .8, 1.1, 8.0, dy=-.2, group="trees", edge=-3.0, clear=.2, ok=lambda x, z: R3.edge(x, z) < 5)
    s.border(["tree_fir_low", "tree_fir_low", "tree_pine_low"], 4.4, k=(.95, 1.35))
    s.grow(["rock_moss"], 26, 1.1, .4, 1.0, 2.4, dy=-.2, group="rocks", edge=-2)
    s.grow(["log"], 10, 2.0, .7, 1.0, 3.6, dy=-.1, group="rocks", edge=2, ok=low)
    s.grow(["mushroom_small"], 16, .3, .5, 1.0, 1.6, dmax=5.0, ok=dry, clear=1.0, group="undergrowth", dy=-.02)
    s.grow(["bush", "fern"], 46, .4, .7, 1.2, 1.7, ok=dry, clear=.7, dmax=12)
    s.cover([("cover_sedge", 2), ("cover_green", 2)], 1000, 1.0, .5, .85, ok=lambda x, z: float(R3.ground(x, z)) > -.02, clear=1.5)
    # ---- wisps: [at the path, where they lead]
    lure = []
    for n, (x, z, tx, tz, y) in enumerate(((-3.0, 16.0, -11.0, 13.0, 1.1), (3.2, 20.0, 9.5, 10.0, 1.2), (-9.4, 32.6, -17.0, 22.0, 1.1), (-3.0, 41.0, 5.5, 41.5, 1.2), (-14.0, 34.6, -20.0, 28.0, 1.1), (7.2, 70.0, 17.0, 76.0, 1.2),
                                           (.6, 71.0, -9.0, 73.5, 1.1), (-37.6, 52.0, -45.0, 46.0, 1.1), (-29.0, 73.0, -36.0, 80.0, 1.2), (14.0, 60.6, 12.0, 74.5, 1.1), (35.8, 69.0, 44.5, 62.0, 1.2), (10.0, 25.6, 17.0, 18.0, 1.1),
                                           (24.0, 86.4, 33.0, 93.0, 1.1), (-10.0, 85.0, -18.0, 91.0, 1.1))):
        lure.append(dict(pos=[x, y, z], to=[tx, y - .3, tz]))
    lure.append(dict(pos=[26.5, 1.2, 48.6], to=[30.5, 1.1, 41.0], warm=True))           # this one tells the truth: it leads to the hidden island
    L.d["wisps"] = lure
    # ---- ways, posts, beasts
    s.circle(2.6, 124.4, 215, )
    L.mark("MARK_spawn", 0, s.gz(0, .5) + .1, .5, 0)
    s.way("ring2", 0, -2.8, 0)
    s.way("ring4", 0, 126.8, 180, needs="ring3", spawn=3.0)
    x, z = s.spot(-2.6, 2.0, .4)
    L.mark("MARK_felix_ring3", x, s.gz(x, z), z, 60)
    x, z = s.spot(1.5, 4)
    L.mark("MARK_trophy_cache", x, s.gz(x, z), z, 180)
    for a in (("drowned", 1, 4.6, 16.5, 6, 1, "near"), ("toad", 1, -10.0, 22.0, 7, 1, "near"), ("drowned", 2, -10.5, 43.0, 7, 2, "mid"), ("crawler", 1, -33.5, 56.0, 8, 2, "mid"), ("toad", 2, -24.0, 75.0, 8, 1, "far"),
              ("drowned", 3, 8.6, 66.0, 7, 2, "far"), ("toad", 3, 20.5, 63.6, 7, 1, "mid"), ("crawler", 2, 33.0, 71.0, 8, 2, "far"), ("crawler", 3, 5.0, 86.0, 6, 1, "far"), ("hare", 1, -5.0, 51.5, 5, 1, "mid"), ("fox", 1, 30.0, 40.0, 6, 1, "mid")):
        s.zone(*a)
    L.mark("MARK_beast_r3_mire_1", 0, s.gz(0, 112), 112, 180, kind="mire", radius=11, count=1, band="far", distance=112.0, boss=True)
    x0, x1, z0, z1 = R3.play
    L.areas += [dict(name="AREA_ring3", shape="box", min=[x0, -6, z0], max=[x1, 24, z1]),
                dict(name="AREA_arena", shape="box", min=[-15, -4, 97.5], max=[15, 14, 126], boss="ZONE_r3_mire_1", lock=[0, 97])]
    for n, (x, z, w, h, yaw) in enumerate(((0, -5.5, 26, 9, 0), (-30, 108, 44, 9, 0), (30, 108, 44, 9, 0), (0, 129.5, 60, 11, 0), (-50, 60, 90, 10, 90), (50, 60, 90, 10, 90), (-2, 58, 40, 4, 0), (22, 34, 30, 4, 60), (-24, 50, 34, 4, 100))):
        L.fx.append(dict(name="FX_mist_%d" % (n + 1), kind="mist_wall", pos=[x, max(s.gz(x, min(z, 128)), W) - .8, z], size=[w, h], layers=2, depth=3.0, color=[.020, .055, .060], amount=dict(night=.9 if n < 6 else .75, dawn=0.0 if n > 5 else .25), yaw=yaw))
    L.cam("art", "swamp_night", [.4, 2.0, 5.4], [-.6, 3.6, 40], 74)
    L.cam("village", None, [-6, 2.2, 38.5], [0, 4.0, 50], 70)
    L.cam("west", None, [-30, 2.2, 45], [-35, 1.6, 62], 70)
    L.cam("east", None, [22, 2.2, 58], [36, 1.8, 70], 70)
    L.cam("arena", None, [0, 2.4, 98.0], [0, 2.4, 112], 74)
    L.cam("back", None, [0, 2.0, 25], [2, 2.5, 0], 70)
    moon = [.10, .36, .92]
    water = dict(moon_strength=1.5, glow_strength=0.0, shallow=[.03, .06, .07], deep=[.012, .030, .040], sky=[.07, .12, .20])
    night = moonlit(moon, [.004, .012, .050], [.030, .052, .125], [.030, .070, .110], [.28, .42, .74], .50, [.024, .044, .078], .0085, [.55, .74, 1.0], 1.05, [.36, .52, .80], 2.6, moat=water, size=.115)
    night["fog"]["height"], night["fog"]["height_density"] = .9, .10
    dawn = sunrise(night, [.16, .28, .44], [.74, .52, .34], [1.0, .70, .40], [.74, .76, .66], [.60, .56, .38], [1.0, .84, .58], .006, moat=dict(water, moon_strength=.25, shallow=[.16, .17, .10], deep=[.06, .09, .06], sky=[.55, .48, .40]))
    L.save(dict(night=night, dawn=dawn), "night")
    return s


# ================================================================ 4: the Heart (concept/locations/heart_night.png)
def ring4(Level):
    s = Scene(Level, R4, "Heart", "heart", terrain=dict(tint=[.86, .84, 1.02], brightness=1.15, path_brightness=1.5))
    put, L, rng = s.put, s.L, s.rng
    AX, AZ = 0, 98                                  # the great circle

    def wall(asset, x, z, y, yaw, k=1.0):
        L.put(asset, x, y, z, yaw, k, "ruins")
    # ---- the great circle: a stepped platform with four sockets, seven standing stones, each of them a shelter
    base = s.gz(AX, AZ)
    L.K("dais_round", AX, base - .02, AZ, 0)
    L.K("ritual_circle", AX, base + .43, AZ, 0)
    s.taken.append((AX, AZ, 3.8))
    for i in range(3):
        a = math.radians((225, 315, 45)[i])
        put("moon_shard", AX + 2.14 * math.sin(a), AZ + 2.14 * math.cos(a), i * 90, 1.35, y=base + .82, dy=0, id="arena_shard_%d" % i, light="base", gain=1.2, no_light=True if i == 2 else None, block=False)
    for i, a in enumerate((-138, -92, -47, 0, 47, 92, 138)):
        x, z = AX + 9.4 * math.sin(math.radians(a)), AZ + 9.4 * math.cos(math.radians(a))
        put("standing_stone", x, z, math.degrees(math.atan2(AX - x, AZ - z)), (.92, 1.0, .88, 1.08, .95, .9, 1.0)[i], dy=-.15, light="base", no_light=None if i in (0, 2, 4, 6) else True, gain=1.3, group="rocks")
        L.mark("MARK_cover_%d" % (i + 1), x, s.gz(x, z), z, 0)
    for x, z in ((-6.6, 88.6), (6.6, 88.6), (-13.4, 103.0), (13.4, 103.0)):
        put("brazier", x, z, 0, .85, light="base", gain=1.1)
    put("grave_angel", 14.6, 95.0, -100, 1.25, dy=-.05)
    # ---- the first castle: storeys of the same castle kit, broken off at different heights, fires still burn in the windows
    s.taken += [(x, z, 3.2) for x in range(-30, 34, 4) for z in (113, 117, 121)]
    g = 1.4                                       # the walls stand on the rise behind the circle
    K = 1.25
    U = 4 * K
    for i, (n, lit) in enumerate(((1, "0"), (3, "12"), (2, "0"), (2, "1"), (1, ""), (2, "01"), (3, "02"))):          # storeys from the right hand to the left
        x = -14.0 + i * U
        for f in range(n):
            a = "wall_window_lit_4x4" if str(f) in lit else "wall_arch_4x4" if (i + f) % 3 == 1 else "wall_window_4x4"
            wall(a, x, 116.5 + .5 * (i % 2), g + f * U - .6, 180, K)
        if n > 1:
            wall("wall_2x4", x + (1.2 if i % 2 else -1.2), 116.7, g + n * U - .6 - 2.2, 180, K)
    for cx, cz, k, floors in ((21.5, 117.5, 1.0, 4), (-19.5, 118.0, .8, 3)):                                        # two round towers
        for f in range(floors):
            for j in range(12):
                if f == floors - 1 and j in (1, 2, 5, 9, 10) or not 90 <= (j * 30 + 15) % 360 <= 285 and f < floors - 1:
                    continue                      # the back is never seen; the top storey has fallen in
                a = math.radians(j * 30)
                wall("wall_r9_plain", cx - 4.5 * k * math.sin(a + math.pi), cz - 4.5 * k * math.cos(a + math.pi), g - 1 + f * 4 * k, j * 30, k)
        for f in range(1, floors):
            wall("wall_window_lit_4x4", cx - 1.2 * k * (1 if cx > 0 else -1), cz - 4.55 * k, g - .4 + f * 4 * k, 180 + (14 if cx > 0 else -14), .55 * k)
            L.put("brazier", cx, g - .9 + f * 4 * k, cz - 2.2 * k, 0, 1.0, "ruins", light="base", gain=1.6, no_light=None if f == 2 else True)
    put("ruin_arch", -3.4, 113.2, 182, 1.45, y=s.gz(-3.4, 113.2) - .8, dy=0, block=False)
    for i in range(16):
        x = -30 + i * 4.0 + rng.uniform(-1, 1)
        put("cliff_rock", x, 113.6 + rng.uniform(-.8, 1.2), rng.uniform(0, 360), rng.uniform(.4, .7), dy=-1.0, group="rocks", block=False)
    # ---- the bank before the circle, the stone gate with the veil in its gap
    for x in (-37, -31, -25, -19.5, -14, -9, 9, 14, 19.5, 25, 31, 37):
        put("cliff_rock", x + rng.uniform(-.5, .5), 83 + rng.uniform(-.8, .8), rng.uniform(0, 360), rng.uniform(.7, .95), dy=-1.2, group="rocks")
    L.col("arena_bank_left", [3.4, -2, 81.4], [42, 12, 84.6])
    L.col("arena_bank_right", [-42, -2, 81.4], [-3.4, 12, 84.6])
    put("stone_gate", 0, 83, 180, 1.0, dy=-.1, block=False)
    s.taken.append((0, 83, 3.5))
    put("night_veil", 0, 83, 0, 1.12, dy=-.1, id="GATE_r4_arena_0", group="gate", block=False)
    L.col("GATE_r4_arena", [-3.4, -1, 82.6], [3.4, 6, 83.4])
    s.L.d["gates"] = [dict(name="GATE_r4_arena", needs="shards", instances=["GATE_r4_arena_0", "COL_GATE_r4_arena"], pos=[0, round(s.gz(0, 83) + 1.4, 2), 83], radius=3.4, shows=["arena_shard_%d" % i for i in range(3)])]
    x, z = 3.6, 78.6
    put("pedestal", x, z, 200, .9, dy=-.1, id="shard_altar")
    put("candles_melted", 4.7, 78.0, 40, 1.1, light="base", gain=1.3)
    a = math.radians(200)
    sx, sz = x + 1.5 * math.sin(a), z + 1.5 * math.cos(a)
    L.station("shards", "shard_altar", x, s.gz(x, z), z, 200, radius=2.0, stand=[round(sx, 2), s.gz(sx, sz), round(sz, 2)], stand_yaw=20)
    # ---- the way in: a broken gate; the family graves around the angel; the ruins on the other side
    put("ruin_arch", .6, 13.0, 4, 1.05, dy=-.15, block=False)
    s.taken += [(-3.6, 13, 1.8), (4.8, 13, 1.8)]
    put("ruin_wall", 9.6, 14.6, 12, 1.0, dy=-.2)
    put("ruin_wall", -9.4, 13.4, -14, 1.05, dy=-.2)
    put("grave_angel", 6.4, 45.0, 215, 1.35, dy=-.05)
    for x, z, yaw, k in ((4.2, 36.4, 200, 1.0), (7.2, 36.8, 185, .95), (10.0, 38.0, 210, 1.0), (10.8, 41.4, 240, .9), (4.4, 50.4, 190, .95), (8.0, 51.0, 170, 1.05), (-4.6, 35.6, 150, 1.0), (-7.4, 36.8, 170, .9), (-10.2, 39.4, 120, 1.0),
                         (-10.8, 43.0, 90, 1.0), (-4.8, 51.0, 165, .95), (-8.2, 50.2, 140, 1.0), (3.4, 27.0, 200, .9), (-5.4, 27.4, 140, .9), (4.6, 71.0, 215, .95), (-6.4, 69.0, 130, 1.0)):
        put("gravestone", x, z, yaw, k, dy=-.06)
    for x, z, yaw in ((-6.6, 42.4, 80), (-6.0, 46.4, 100)):
        put("tomb", x, z, yaw, 1.0, dy=-.05)
    for i in range(18):                                                                             # the old graves of the west
        x, z = -34 + (i % 6) * 2.9 + rng.uniform(-.5, .5), 40 + (i // 6) * 4.6 + rng.uniform(-.6, .6)
        if s.free(x, z, .5) and s.r.path_dist(x, z) > 1.6:
            put("gravestone", x, z, 180 + rng.uniform(-18, 18), rng.uniform(.8, 1.1), dy=-.08)
    put("tomb", -33.0, 55.5, 60, 1.05, dy=-.05)
    put("grave_angel", -35.6, 47.5, 95, 1.1, dy=-.05)
    for x, z, yaw, k in ((22.6, 43.6, 95, 1.1), (33.8, 38.0, 60, 1.05), (34.0, 46.0, 100, 1.0), (25.6, 59.0, 150, 1.0), (30.5, 57.6, 200, .95), (19.4, 33.5, 60, .95)):
        put("ruin_wall", x, z, yaw, k, dy=-.25)
    put("ruin_arch", 13.6, 68.0, 100, .9, dy=-.2)
    put("ruin_arch", -35.0, 73.0, 40, .95, dy=-.2)
    for x, z in ((3.9, 41.6), (-4.6, 40.6), (3.2, 16.4), (-30.0, 41.0), (30.4, 36.0), (-3.4, 77.8), (30.6, 47.6), (-14.4, 63.4), (-31.6, 63.6)):
        x, z = s.spot(x, z, .5)
        put("brazier", x, z, 0, .8, light="base", gain=1.1)
    for x, z, yaw, k in ((-14.0, 20.5, 40, 1.0), (15.0, 18.0, 80, .95), (-16.5, 47.0, 200, 1.0), (17.0, 45.0, 20, .95), (-21.0, 67.0, 90, .95), (20.0, 70.0, 130, 1.0)):
        put("standing_stone", x, z, yaw, k, dy=-.2, light="base", no_light=None if k == 1.0 else True, gain=1.2, group="rocks")
    # ---- red crowns
    for x, z, yaw, k in ((-7.4, 6.2, 40, .95), (8.2, 8.0, 120, .9), (-10.4, 22.5, 200, 1.0), (9.6, 25.4, 10, .95), (14.2, 52.0, 60, 1.0), (-14.6, 53.0, 260, 1.0), (-9.2, 65.5, 30, .9), (9.0, 73.5, 210, 1.0), (15.4, 86.8, 100, 1.05),
                         (-15.6, 87.4, 300, 1.05), (-16.8, 107.0, 20, 1.0), (17.6, 108.5, 250, .95), (-38.0, 60.5, 110, 1.0), (38.0, 52.0, 170, 1.0), (-24.0, 31.0, 90, .95), (24.6, 26.0, 220, 1.0)):
        put("tree_oak_red", x, z, yaw, k, dy=-.15, group="trees")
    # ---- secrets and letters
    s.letter(1, "book_pile", -31.2, 48.6, 90, 1.0)
    s.letter(2, "chest", 31.6, 41.2, 250, 1.0)
    s.letter(3, "book_pile", -32.4, 69.0, 60, 1.0)
    for x, z in ((-32.0, 47.8), (32.6, 42.2), (-33.2, 68.2), (5.0, 42.8), (-5.4, 44.4), (13.0, 93.2)):
        put("candles_melted", x, z, 0, 1.2, light="base", gain=1.4)
    # ---- the forest around
    s.grow(["tree_fir", "tree_pine", "tree_oak_red", "tree_dead", "tree_dead"], 24, 2.2, .8, 1.15, 4.6, dy=-.15, group="trees", edge=2.0, clear=.2, dmax=9.5)
    s.grow(["tree_fir_low", "tree_fir_low", "tree_pine_low"], 34, 2.0, .8, 1.15, 8.0, dy=-.15, group="trees", edge=1.0, clear=.2)
    s.border(["tree_fir_low", "tree_fir_low", "tree_pine_low"], 4.6, k=(.95, 1.35))
    s.grow(["rock_moss"], 34, 1.0, .35, 1.0, 2.0, dy=-.16, group="rocks", edge=-2, clear=.8)
    s.grow(["log"], 6, 2.0, .7, 1.0, 3.6, dy=-.1, group="rocks", edge=2)
    s.grow(["bush"], 34, .6, .7, 1.3, 2.4, clump=.4, edge=-3, clear=.55)
    s.grow(["fern_red", "fern_red", "fern"], 110, .2, .6, 1.3, 1.6, clump=.55, edge=-3, clear=.7)
    s.cover([("cover_green", 2), ("cover_red", 2)], 1300, 1.15, .7, 1.3)
    # ---- ways, posts, beasts
    s.circle(4.4, 110.4, 205)
    L.mark("MARK_spawn", 0, s.gz(0, 1.5) + .1, 1.5, 0)
    s.way("ring3", 0, -2.6, 0)
    x, z = s.spot(-2.6, 3.0, .4)
    L.mark("MARK_felix_ring4", x, s.gz(x, z), z, 60)
    x, z = s.spot(1.5, 6)
    L.mark("MARK_trophy_cache", x, s.gz(x, z), z, 180)
    for a in (("hare", 1, -7, 17, 5, 1, "near"), ("shade", 1, 2.5, 24, 7, 1, "near"), ("knight", 1, -3.6, 39.6, 7, 1, "near"), ("shade", 2, -27, 47, 8, 2, "mid"), ("knight", 2, 29, 50, 8, 2, "mid"), ("shade", 3, 15, 57, 7, 1, "mid"),
              ("knight", 3, 3.4, 63, 7, 1, "mid"), ("shade", 4, -22, 76, 8, 2, "far"), ("knight", 4, -2.4, 74.6, 6, 1, "far"), ("owl", 1, -30, 60, 8, 1, "far"), ("wolf", 1, 17, 28, 7, 2, "near")):
        s.zone(*a)
    L.mark("MARK_beast_r4_shooter_1", 0, s.gz(0, 102), 102, 180, kind="shooter", radius=11, count=1, band="far", distance=102.0, boss=True)
    x0, x1, z0, z1 = R4.play
    L.areas += [dict(name="AREA_ring4", shape="box", min=[x0, -6, z0], max=[x1, 24, z1]),
                dict(name="AREA_arena", shape="box", min=[-16, -4, 86.0], max=[16, 14, 113], boss="ZONE_r4_shooter_1", lock=[0, 85.5])]
    for n, (x, z, w, h, yaw) in enumerate(((0, -5.5, 26, 9, 0), (-28, 88, 36, 9, 0), (28, 88, 36, 9, 0), (0, 114.5, 60, 7, 0), (-41, 55, 90, 11, 90), (41, 55, 90, 11, 90), (-28, 52, 22, 3.5, 20))):
        L.fx.append(dict(name="FX_mist_%d" % (n + 1), kind="mist_wall", pos=[x, s.gz(x, min(z, 114)) - 1, z], size=[w, h], layers=2, depth=3.0, color=[.030, .022, .070], amount=dict(night=.9 if n < 6 else .7, dawn=0.0), yaw=yaw))
    L.cam("art", "heart_night", [-1.6, 2.1, 85.6], [1.0, 3.2, 104], 74)
    L.cam("graves", None, [-.5, 2.0, 31.0], [2.0, 1.8, 45], 70)
    L.cam("west", None, [-20, 2.2, 38], [-32, 1.6, 48], 70)
    L.cam("east", None, [22, 2.4, 34], [30, 1.8, 46], 70)
    L.cam("back", None, [0, 2.0, 24], [2, 2.5, 0], 70)
    moon = [.17, .38, .91]
    night = moonlit(moon, [.006, .010, .055], [.036, .046, .145], [.066, .045, .140], [.32, .42, .86], .58, [.028, .036, .096], .0050, [.58, .70, 1.0], 1.25, [.46, .50, 1.0], 2.2, size=.165)
    dawn = sunrise(night, [.12, .22, .44], [.76, .46, .30], [1.0, .62, .32], [.74, .70, .68], [.62, .50, .36], [1.0, .80, .54])
    L.save(dict(night=night, dawn=dawn), "night")
    return s
