"""Beasts, Felix and effects of the rings 2 to 4 -> assets/levels/ringN_population.json. Called by build_population.py."""
import json
import math
import os
import random

import numpy as np

from outside_shape import smooth, vnoise
from rings_layout import RADIUS
from rings_shape import RINGS

BODY = dict(hare=.3, squirrel=.25, hedgehog=.25, fox=.45, wolf=.55, boar=.6, bear=.85, stag=.7, lynx=.5, owl=.5, drowned=.5, toad=.8, crawler=.8, knight=.7, shade=.5, leshy=1.6, mire=1.8, shooter=.5)
NIGHT = dict(hare="skittish", squirrel="skittish", hedgehog="curl_up", fox="hit_and_run", wolf="circle_lunge", boar="charge", bear="heavy", stag="stag_charge", lynx="pounce", owl="swoop",
             drowned="lurk", toad="tongue", crawler="burrow", knight="statue", shade="blink", leshy="boss", mire="boss", shooter="boss", darkness="boss")
RESPAWN = dict(near=4, mid=7, far=10)
LEASH = dict(near=10, mid=14, far=13)
WATER = {"drowned", "toad", "crawler", "mire"}
COLOR = dict(ring2=[.95, .10, .16], ring3=[.25, .80, .55], ring4=[.75, .20, .55])
KILLS = dict(ring2=8, ring3=8, ring4=8)


class Ground:
    """Where one can stand: no trunks, no rocks, inside the border."""

    def __init__(s, B, id):
        s.B, s.r, s.lay = B, RINGS[id], B.LAYOUT[id]
        t = []
        for i in s.lay["instances"]:
            a = i["asset"]
            if a in RADIUS and a not in ("bush", "mushroom_small", "candles_melted"):
                t.append((i["pos"][0], i["pos"][2], RADIUS[a] * i.get("scale", 1.0) * (.8 if a.startswith("tree") else 1.0)))
        if id == "ring2":                               # the feet of the root bridge
            t = [q for q in t if q[2] < 90]
            for i in s.lay["instances"]:
                if i["asset"] == "root_bridge":
                    a, k = math.radians(i["yaw"]), i.get("scale", 1.0)
                    for d in (-5.0, 5.0):
                        t.append((i["pos"][0] + d * k * math.cos(a), i["pos"][2] - d * k * math.sin(a), 1.7 * k))
        for c in s.lay["colliders"]:
            (x0, _, z0), (x1, _, z1) = c["min"], c["max"]
            for x in np.arange(x0, x1 + .1, 1.5):
                for z in np.arange(z0, z1 + .1, 1.5):
                    t.append((x, z, 1.0))
        s.T = np.array(t)

    def y(s, x, z):
        return float(s.r.ground(x, z))

    def free(s, x, z, r, wet=False):
        if s.r.water is not None:
            y = s.y(x, z)
            if y < (-.95 if wet else -.25):
                return False
        return bool(np.all(np.hypot(s.T[:, 0] - x, s.T[:, 1] - z) > r + s.T[:, 2])) and float(s.r.edge(x, z)) > 2.5

    def line(s, a, b, r, wet=False):
        n = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1]) / .5))
        return all(s.free(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n, r, wet) for t in range(n + 1))


def zones(B, id, G):
    rng = random.Random(G.r.seed)
    out = []
    DATA = {**B.CREATURES, **B.BOSSES}
    far = G.r.play[3]
    for m in G.lay["markers"]:
        if "kind" not in m:
            continue
        k, r, (cx, my, cz) = m["kind"], BODY[m["kind"]], m["pos"]
        wet = k in WATER
        P = lambda p: B.r3(p[0], G.y(*p), p[1])
        members, wander, flee = [], [], []
        for _ in range(6000):
            if len(members) == m["count"]:
                break
            a, q = rng.uniform(0, 6.283), rng.uniform(0, 1) * min(4.5, m["radius"] * .55) if members else rng.uniform(0, 2.0)
            p = (cx + q * math.cos(a), cz + q * math.sin(a))
            if G.free(*p, r, wet) and all(math.hypot(p[0] - o[0], p[1] - o[1]) > 2.2 + r for o in members):
                members.append(p)
        assert len(members) == m["count"], m["name"]
        for _ in range(9000):
            if len(wander) == 5:
                break
            a, q = rng.uniform(0, 6.283), m["radius"] * math.sqrt(rng.uniform(.08, 1))
            p = (cx + q * math.cos(a), cz + q * math.sin(a))
            if G.free(*p, r, wet) and G.line(wander[-1] if wander else members[0], p, r, wet) and all(math.hypot(p[0] - w[0], p[1] - w[1]) > m["radius"] * .35 for w in wander) \
                    and (len(wander) < 4 or G.line(p, wander[0], r, wet)):
                wander.append(p)
        assert len(wander) >= 3, (m["name"], len(wander))
        while len(wander) > 3 and not G.line(wander[-1], wander[0], r, wet):
            wander.pop()
        if NIGHT[k] in ("skittish", "curl_up"):
            for _ in range(20000):
                if len(flee) == 3:
                    break
                a, q = rng.uniform(0, 6.283), rng.uniform(9, 20)
                p = (cx + q * math.cos(a), cz + q * math.sin(a))
                if G.free(*p, r) and float(G.r.path_dist(*p)) > 4 and G.line(members[0], p, r) and all(math.hypot(p[0] - f[0], p[1] - f[1]) > 6 for f in flee):
                    flee.append(p)
            assert len(flee) >= 2, m["name"]
        boss = bool(m.get("boss"))
        curse = 1.0 if boss else round(min(1.0, .6 + .4 * m["distance"] / 95), 2)
        dawn = DATA[k].get("dawn")
        dawn = (dawn if isinstance(dawn, str) else (dawn or {}).get("mode", "calm")) if k in B.CREATURES else "vanish"
        z = dict(name=m["name"].replace("MARK_beast_", "ZONE_"), marker=m["name"], who=k, band=m["band"], pos=m["pos"], radius=m["radius"], count=m["count"], curse=curse, behaviour=NIGHT[k],
                 dawn=dict(behaviour="peaceful" if dawn == "calm" or k in ("wolf", "boar", "hare", "squirrel", "hedgehog", "fox", "stag", "lynx", "owl", "toad") else "still", curse=0.0),
                 members=[dict(pos=P(p), yaw=round((m["yaw"] + (0 if n == 0 else rng.uniform(-60, 60))) % 360, 1)) for n, p in enumerate(members)],
                 wander=[P(p) for p in wander], leash=round(m["radius"] + (30 if boss else LEASH[m["band"]]), 1),
                 respawn=dict(minutes=0 if boss else RESPAWN[m["band"]], on_return=not boss, min_hero_distance=30), fx=["beast_smoke", "beast_sparks"])
        for key in ("perch", "statue"):
            if m.get(key):
                z[key] = m[key]
        if flee:
            z["flee_to"] = [P(p) for p in flee]
        if k == "wolf":
            z["pack"] = "wolves_" + id
        if boss:
            z["boss"] = True
        out.append(z)
    return out


def ring(B, id):
    G = Ground(B, id)
    P = B.Pop(id)
    Z = zones(B, id, G)
    n = id[-1]
    x0, x1, z0, z1 = G.r.play
    P.felix("FELIX_%s" % id, "MARK_felix_%s" % id, "sit", dict(on="enter"), preview=["night", "dawn"], lines="ring%s_enter" % n, area=dict(min=[-7, -2, -4], max=[7, 4, 8]), note="waits at the entrance")
    c = COLOR[id]
    k = 0
    for i, x in enumerate(np.arange(x0, x1 - 4, 18)):
        for j, z in enumerate(np.arange(max(8, z0), z1 - 4, 18)):
            mx, mz = float(x) + 9, float(z) + 9
            pts = [B.r3(a, max(G.y(a, b), G.r.water if G.r.water is not None else -9), b) for a in np.arange(x + 2, x + 18, 3.6) for b in np.arange(z + 2, z + 18, 3.6) if G.r.edge(a, b) > 1 and G.y(a, b) < 1.4]
            if len(pts) < 5:
                continue
            d = .35 + .65 * float(smooth(20, 100, mz))
            P.fx("mist_%d_%d" % (i, j), "mist_crimson" if n != "3" else "mist_moat", [mx, 0, mz], amount=dict(night=round(.3 + .7 * d, 2), dawn=0), points=pts, **(dict(color=[.5, .12, .45]) if n == "4" else {}))
            if (i + j) % 2:
                P.fx("haze_%d_%d" % (i, j), "dawn_haze", [mx, 0, mz], amount=dict(night=0, dawn=1.0), points=pts)
            elif k % 2 == 0:
                P.fx("embers_%d_%d" % (i, j), "embers" if n != "3" else "moon_motes", [mx, G.y(mx, min(mz, z1)) + 1.4, mz], amount=dict(night=round(.3 + .7 * d, 2), dawn=0))
            k += 1
    for q, (cx, cz, r, name) in enumerate(G.r.clear):
        P.fx("motes_%d" % q, "moon_motes", [cx, G.y(cx, cz) + 1.6, cz], amount=dict(night=.9, dawn=0))
        P.fx("fireflies_%d" % q, "fireflies", [cx, G.y(cx, cz) + 1.0, cz], amount=dict(night=.7 if n == "3" and name != "arena" else 0, dawn=1.0))
    P.trigger("beast_killed", "curse_lift", [0, 0, 0], at="WEAK_spot")
    P.trigger("trophy_dropped", "trophy_glow", [0, 0, 0], at="drop", color="loot")
    P.trigger("death_cache", "trophy_glow", [0, 0, 0], at="cache", color=[1.0, .30, .25], scale=2.0)
    P.trigger("ring_cleared", "curse_lift", [0, 0, 0], at="every beast", then="preset:dawn")
    seen = set()
    DATA = {**B.CREATURES, **B.BOSSES}
    for z in Z:
        if z["who"] in seen:
            continue
        seen.add(z["who"])
        h = DATA[z["who"]]["size_m"][1]
        x, y, q = z["members"][0]["pos"]
        dist = 2.6 + h * 1.5
        best = max((G.line((x + dist * math.sin(a), q + dist * math.cos(a)), (x, q), .3, True) * 2 + math.cos(a - math.radians(z["members"][0]["yaw"] + 25)), a) for a in np.arange(0, 6.28, .1))
        a = best[1]
        cx, cz = x + dist * math.sin(a), q + dist * math.cos(a)
        P.cam(z["who"], B.r3(cx, max(G.y(cx, cz), y, G.r.water or -9) + .5 + h * .45, cz), B.r3(x, y + h * .5, q), 54, presets=["night", "dawn"])
    total = sum(z["count"] for z in Z)
    boss = next(z["name"] for z in Z if z.get("boss"))
    P.save(zones=Z, felix=dict(first="FELIX_%s" % id),
           ring=dict(id=id, clear=dict(kills=KILLS[id], must=[boss], note="kills of this ring; %d beasts live here at once" % total), on_clear=dict(preset="dawn", beasts="dawn", respawn=False)),
           rules=dict(curse="0.6 at the entrance, 1.0 at the arena"))


def build(B, only=()):
    for id in RINGS:
        if id in B.LAYOUT and (not only or id in only):
            ring(B, id)
