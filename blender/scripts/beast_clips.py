"""Combat and locomotion clips of the forest beasts, as functions of lib_beast.Beast. Used by build_creatures.py.

clips_for(name, spec, beast) -> {clip: (poses, loop, info)}. Lengths are in units of h = leg height, angles in degrees.
hit_time / hit_window: when the bite, swipe or gore lands; weak_open: when a hidden weak spot (bear chest, hedgehog belly) is shown.
"""
import math

from mathutils import Vector

import lib_anim as la
from lib_anim import smooth
from lib_beast import K, LEGS, step

sin, cos, pi = math.sin, math.cos, math.pi


def seq(T, fn):
    n = round(T * la.FPS)
    return [fn(i / n) for i in range(n + 1)]


def head_up(a, yaw=0.0, roll=0.0, neck=0.55):
    return {"neck": (a * neck, yaw * neck, 0), "head": (a * (1 - neck), yaw * (1 - neck), roll)}


def both(bone, a):
    return {bone + "_l": (a, 0, 0), bone + "_r": (a, 0, 0)}


SHIFT = {"hedgehog": (-.45, -.30), "squirrel": (-.20, -.30), "hare": (-.10, -.15)}       # crouching bodies rest with the paws far ahead


def shift(name, h):
    a, b = SHIFT.get(name, (0, 0))
    return a * h, b * h


def hop_flight(p, a, b):
    """0 while the feet push, an arc between the phases a and b."""
    return sin(pi * (p - a) / (b - a)) if a < p < b else 0.0


def times(T, **kw):
    return {k: ([round(x * T, 2) for x in v] if isinstance(v, tuple) else round(v * T, 2)) for k, v in kw.items()}


# ------------------------------------------------------------------ gaits
def walk(name, S, B):
    h = B.lh
    T, st = S["walk"]
    if S.get("hop"):
        def body(p):
            w = 2 * pi * p
            a = sin(w - 0.2)
            fl, c = hop_flight(p, 0.20, 0.52), cos(w)
            return ((0, 0, h * 0.30 * fl), (-9 + 9 * a, 0, 0),
                    {"spine1": (-5 * a, 0, 0), "spine2": (-3 * a, 0, 0), **both("ear", -6 + 5 * c), **head_up(8 - 7 * a), **B.tail(w, 4, 5)})
        ph, duty, drop = {"bl": 0.0, "br": 0.02, "fl": 0.50, "fr": 0.55}, 0.24, 0.2
    else:
        def body(p):
            w = 2 * pi * p
            return ((h * 0.012 * sin(w), 0, h * 0.012 * cos(2 * w)), (0.6 * sin(2 * w), 0, 1.2 * sin(w)),
                    {"spine1": (0, 2.2 * sin(w), 0), "spine2": (0, 2.0 * sin(w), 0), "hips": (0, -3.0 * sin(w), 0),
                     **head_up(-3 + 2.0 * sin(2 * w + 0.6), -2 * sin(w)), **B.tail(w, 8, 3)})
        ph, duty, drop = {"bl": 0.0, "fl": 0.25, "br": 0.5, "fr": 0.75}, 0.64, (0.15 if name in SHIFT else 0.045)
    ps, v = B.gait(T, st * h, duty, ph, 0.13 * h, drop * h, body, shift=shift(name, h))
    return ps, True, {"speed": round(v, 2), "foot_slide_m": round(B.contact_drift(ps, v), 4)}


def run(name, S, B, T, st, duty, low_head=0.0):
    h = B.lh
    if S.get("hop"):
        def body(p):
            w = 2 * pi * p
            a = sin(w - 0.2)
            fl = hop_flight(p, 0.12, 0.50) + 0.5 * hop_flight(p, 0.70, 1.0)
            return ((0, 0, h * 0.6 * fl), (-14 + 14 * sin(w - 0.1), 0, 0),
                    {"spine1": (-9 * a, 0, 0), "spine2": (-7 * a, 0, 0), **both("ear", -28), **head_up(14 - 11 * sin(w - 0.1)), **B.tail(w, 5, 8, -10)})
        ph = {"bl": 0.0, "br": 0.02, "fl": 0.50, "fr": 0.58}
    elif name == "hedgehog":
        def body(p):
            w = 2 * pi * p
            return (0, 0, h * 0.06 * cos(2 * w)), (1.5 * sin(2 * w), 0, 3 * sin(w)), head_up(-4)
        ph = {"bl": 0.0, "fr": 0.0, "br": 0.5, "fl": 0.5}
    else:
        k = 0.55 if name in ("bear", "boar") else 1.0

        def body(p):
            w = 2 * pi * p
            flex = sin(w - 0.9)                      # + stretched, - gathered
            return ((0, 0, h * 0.075 * sin(2 * w - 0.6)), (7 * k * sin(w - 0.25), 0, 1.5 * sin(w)),
                    {"hips": (-9 * k * flex, 0, 0), "spine1": (5 * k * flex, 0, 0), "spine2": (5 * k * flex, 0, 0), **both("ear", -14),
                     **head_up(-10 - 9 * k * sin(w - 0.25) - low_head), **B.tail(w, 5, 7, -14 if name in ("fox", "wolf") else 0)})
        ph = {"bl": 0.0, "br": 0.11, "fl": 0.46, "fr": 0.58}
    ps, v = B.gait(T, st * h, duty, ph, (0.3 if S.get("hop") else 0.24) * h, (0.2 if name in SHIFT else 0.09) * h, body, heel=40, shift=shift(name, h))
    return ps, True, {"speed": round(v, 2), "foot_slide_m": round(B.contact_drift(ps, v), 4)}


# ------------------------------------------------------------------ attacks
def bear(B):
    """Stands up on the hind legs and shows the chest, then swipes with the right paw / roars, and drops on all fours."""
    h = B.lh
    hp = Vector((0, sum(B.leg[l]["c"].y for l in ("bl", "br")) / 2, h * 0.92))
    rest = {l: (0, 0, 0, 0) for l in LEGS}

    def rear(a, sw=0.0, roar=0.0):
        tr = 62 * a
        move = (0, -0.10 * h * a, -0.02 * h * a)
        body = {"spine1": (6 * a, 0, 0), "spine2": (6 * a, 9 * sw, 0), "neck": (-22 * a + 7 * roar, 5 * sw, 0), "head": (-40 * a + 11 * roar, 5 * sw, 0)}
        if a < 0.005:
            return B.pose(body, move, (tr, 0, 0), hp, rest)
        k = min(1.0, a * 1.6)
        fk = {"fl": ((-38 * k - 18 * roar, 6 * k, 0), (30 * k, 0, 0), (-30 * k, 0, 0)),
              "fr": ((-38 * k - 18 * roar + 62 * sw, -10 * k + 34 * sw, 0), (30 * k - 22 * abs(sw), 0, 0), (-30 * k, 0, 0))}
        p = B.pose(body, move, (tr, 0, 0), hp, rest, fk)
        if a < 0.3:                                      # the front paws leave the ground / land without a jump
            q = B.pose(body, move, (tr, 0, 0), hp, {**rest, "fl": (0, -0.2 * h * a, 0.9 * h * a, 30 * a), "fr": (0, -0.2 * h * a, 0.9 * h * a, 30 * a)})
            p = la.mix_pose(q, p, smooth(a / 0.3))
        return p
    T = 1.75
    att = seq(T, lambda t: rear(K(t, (0, 0), (.30, 1), (.68, 1), (.88, 0), (1, 0)), K(t, (.30, 0), (.44, .75), (.52, -1), (.62, -.6), (.74, 0)),
                                K(t, (.22, 0), (.34, 1), (.44, .2), (.6, 0))))
    T2 = 2.4
    ro = seq(T2, lambda t: rear(K(t, (0, 0), (.24, 1), (.78, 1), (.95, 0), (1, 0)) + 0.012 * sin(18 * pi * t) * K(t, (.25, 0), (.35, 1), (.7, 1), (.78, 0)),
                                0, K(t, (.22, 0), (.34, 1), (.7, 1), (.8, 0))))
    return {"attack": (att, False, times(T, hit_time=.50, hit_window=(.46, .56), weak_open=(.2, .8))),
            "roar": (ro, False, times(T2, weak_open=(.2, .85)))}


def hedgehog(B):
    """Rears up (belly open), then drops forward with the quills."""
    h = B.lh
    hp = Vector((0, sum(B.leg[l]["c"].y for l in ("bl", "br")) / 2, h * 0.9))

    def f(t):
        a = K(t, (0, 0), (.28, 1), (.58, 1), (.74, 0), (1, 0))
        fwd = K(t, (0, 0), (.58, 0), (.72, 1), (.84, 1), (1, 0))
        up = K(t, (.56, 0), (.65, 1), (.74, 0))
        ft = {l: (0, fwd * 1.6 * h, up * 0.9 * h, 0) for l in LEGS}
        fk = {}
        for l, s in (("fl", 1), ("fr", -1)):
            fk[l] = ((-20 * a + 14 * sin(10 * pi * t) * a, 14 * s * a, 0), (-20 * a, 0, 0), (-10 * a, 0, 0))
        body = {"spine1": (4 * a, 0, 0), "neck": (-6 * a, 0, 0), "head": (-10 * a - 14 * fwd, 0, 0)}
        args = (body, (0, fwd * 1.6 * h, up * 0.9 * h + 0.02 * a), (58 * a - 12 * fwd, 0, 0), hp, ft)
        p = la.mix_pose(B.pose(*args), B.pose(*args, fk), smooth(a / 0.3))
        return p
    T = 1.35
    return {"attack": (seq(T, f), False, times(T, hit_time=.72, hit_window=(.64, .82), weak_open=(.2, .62)))}


def leaper(B):
    """Hare, squirrel: crouch, leap at the throat, hop back."""
    h = B.lh

    def f(t):
        fwd = K(t, (0, 0), (.24, -.35), (.52, 2.3), (.68, 2.3), (.96, 0), (1, 0)) * h
        up = (K(t, (.26, 0), (.40, 1), (.54, 0)) + 0.30 * K(t, (.68, 0), (.80, 1), (.94, 0))) * 0.85 * h
        pit = K(t, (0, 0), (.24, 6), (.36, 20), (.52, -12), (.66, 0), (.76, 9), (.94, 0))
        air = min(1.0, up / (0.25 * h))
        crouch = K(t, (0, 0), (.22, 1), (.32, 0), (.5, 0), (.57, .7), (.68, 0))
        ffoot = K(t, (.24, 0), (.52, 2.3), (.68, 2.3), (.96, 0)) * h
        ft = {}
        for l in LEGS:
            fr = l[0] == "f"
            ft[l] = (0, ffoot + (0.30 if fr else -0.42) * h * air * (1 if t < .6 else .4), up + (0.10 * h * air if fr else 0), 30 * air)
        body = {"spine1": (-8 * crouch + 7 * air, 0, 0), "spine2": (5 * air, 0, 0), **both("ear", -30 * air - 12 * crouch),
                **head_up(-10 * crouch + 14 * air - .6 * pit), **B.tail(0, 0, 0, 10 * air)}
        return B.pose(body, (0, fwd, up - 0.22 * h * crouch - 0.04 * h), (pit, 0, 0), None, ft)
    T = 0.95
    return {"attack": (seq(T, f), False, {**times(T, hit_time=.48, hit_window=(.40, .60)), "lunge_m": round(2.3 * h, 2)})}


def boar(B):
    """Lowers the head, steps in and rips upwards with the tusks."""
    h = B.lh

    def f(t):
        fwd = K(t, (0, 0), (.30, -.16), (.50, .34), (.66, .34), (1, 0)) * h
        low = K(t, (0, 0), (.30, 1), (.46, .8), (.56, 0), (1, 0))
        toss = K(t, (.40, 0), (.55, 1), (.68, .7), (.90, 0))
        ft = {}
        for l in LEGS:
            o = (0.0 if l[0] == "f" else 0.08) + (0.03 if l[1] == "r" else 0)
            y, z = step(t, (.34 + o, 0), (.50 + o, .30), (.70 + o, .30), (.86 + o, 0), h=0.12 * h)
            ft[l] = (0, y * h, z, 0)
        sh = 9 * sin(4 * pi * t) * K(t, (.48, 0), (.55, 1), (.7, 0))
        body = {"spine1": (-3 * low + 4 * toss, 0, 0), "spine2": (-8 * low + 9 * toss, 0, 0), "neck": (-14 * low + 16 * toss, sh * .5, 0),
                "head": (-16 * low + 24 * toss, sh, 10 * toss), **both("ear", -20 * low), **B.tail(2 * pi * t, 10, 4, 8)}
        return B.pose(body, (0, fwd, -0.09 * h * low - 0.02 * h * low), (-5 * low + 7 * toss, 0, 0), None, ft)
    T = 0.95
    return {"attack": (seq(T, f), False, times(T, hit_time=.52, hit_window=(.45, .64)))}


def biter(B):
    """Wolf, fox: crouch, lunge on the front paws, bite and shake, step back."""
    h = B.lh

    def f(t):
        fwd = K(t, (0, 0), (.28, -.20), (.46, .52), (.68, .52), (1, 0)) * h
        low = K(t, (0, 0), (.26, 1), (.42, .15), (.50, .45), (.66, .45), (1, 0))
        bite = K(t, (.30, 0), (.42, 1), (.50, -.6), (.68, -.6), (.88, 0))
        sh = 16 * sin(9 * pi * t) * K(t, (.50, 0), (.55, 1), (.66, 1), (.74, 0))
        ft = {}
        for l in LEGS:
            o = 0.03 if l[1] == "r" else 0.0
            ks = ((.28 + o, 0), (.45 + o, .62), (.72 + o, .62), (.90 + o, 0)) if l[0] == "f" else ((.34 + o, 0), (.50 + o, .40), (.78 + o, .40), (.95 + o, 0))
            y, z = step(t, *ks, h=(0.34 if l[0] == "f" else 0.15) * h)
            ft[l] = (0, y * h, z, 14 * low if l[0] == "b" else 0)
        body = {"spine1": (-4 * low + 5 * bite, 0, 0), "spine2": (-6 * low + 5 * bite, sh * .3, 0), "neck": (-16 * low + 16 * bite, sh * .5, 0),
                "head": (10 * low + 20 * bite, sh, 0), **both("ear", -25 * min(1, low + abs(bite))), **B.tail(2 * pi * t, 6, 5, -8 * low)}
        return B.pose(body, (0, fwd, -0.17 * h * low + 0.05 * h * max(0, bite)), (4 * bite - 3 * low, 0, 0), None, ft)
    T = 1.0
    return {"attack": (seq(T, f), False, {**times(T, hit_time=.46, hit_window=(.38, .54)), "lunge_m": round(.52 * h, 2)})}


# ------------------------------------------------------------------ hurt, death
def hurt(B):
    h = B.lh
    rest = {l: (0, 0, 0, 0) for l in LEGS}

    def f(t):
        k = K(t, (0, 0), (.18, 1), (.45, .55), (1, 0))
        s = sin(4.4 * pi * t) * k
        body = {"spine1": (-5 * k, 7 * k, 0), "spine2": (-4 * k, 7 * k, 0), "hips": (5 * k, 0, 0), **both("ear", -32 * k),
                **head_up(12 * k, 26 * k + 6 * s, 14 * k), **B.tail(3 * t, 8 * k, 4 * k, -22 * k)}
        return B.pose(body, (0.05 * h * k, -0.15 * h * k, -0.15 * h * k), (3 * k, 0, 6 * k + 3 * s), None, rest)
    return {"hurt": (seq(0.5, f), False, {})}


def death(name, B):
    """The legs give way, the body rolls onto its right side and stays there."""
    h = B.lh
    big = 0.45 if name in ("hedgehog", "hare", "squirrel") else 1.0
    ang = {"fl": (14, -26, -22), "fr": (-6, -34, -30), "bl": (-6, -14, 12), "br": (16, -22, 18)}

    def f(t):
        hit = K(t, (0, 0), (.10, 1), (.28, .3), (.45, 0))
        buckle = K(t, (.06, 0), (.36, 1), (.60, .55))
        roll = K(t, (.20, 0), (.56, 88), (.63, 82), (.72, 88))
        limp = K(t, (.18, 0), (.55, 1))
        body = {"spine1": (-6 * limp + 10 * hit, 8 * hit, 0), "spine2": (-5 * limp + 8 * hit, 6 * hit, 0), "hips": (6 * limp, 0, 0),
                **both("ear", -20 * limp), **head_up(30 * hit - 14 * limp - 8 * sin(pi * K(t, (.5, 0), (.75, 1))), 16 * hit, 10 * limp),
                **B.tail(0, 0, 0, -6 * limp, (0 if name == "squirrel" else -11) * limp)}
        down = -0.42 * h * buckle * big
        a = B.pose(body, (0, -0.10 * h * hit, down), (5 * hit, 0, roll * .25), None, {l: (0, 0, 0, 20 * buckle) for l in LEGS})
        fk = {l: tuple((x * limp * big, 0, 0) for x in ang[l]) for l in LEGS}
        b = B.pose(body, (-0.30 * h * smooth(roll / 88), 0, down), (0, 0, roll), None, None, fk)
        if name not in ("hare", "squirrel"):
            b = la.mix_pose(b, B.settle(b), K(t, (.40, 0), (.60, 1)))
        q = la.mix_pose(a, b, K(t, (.20, 0), (.44, 1)))
        return la.mix_pose(q, B.ground(q, -0.006 * h, 3.5), K(t, (.02, 0), (.22, 1)))
    return {"death": (seq(1.5 if name in ("bear", "boar") else 1.2, f), False, {})}


def lie(B, head=-34, ahead=0.42):
    """Asleep on the belly, the front paws stretched out, the head down between them; slow breathing."""
    h = B.lh
    z = -B.belly() - 0.02 * h
    ft = {"fl": (0, ahead * h, 0, 0), "fr": (0, ahead * h * .8, 0, 0), "bl": (0.05 * h, 0.30 * h, 0, 0), "br": (-0.05 * h, 0.30 * h, 0, 0)}

    def f(t):
        b = sin(2 * pi * t)
        return B.pose({"spine1": (0.8 * b, 0, 0), "spine2": (-6 + 0.8 * b, 0, 0), "neck": (head * .6 - 1.2 * b, 10, 0), "head": (head * .4 + 14, 8, 6),
                       **both("ear", -14), **B.tail(0, 0, 0, -20, 16)}, (0, 0, z + 0.006 * h * b), (4, 0, 0), None, ft)
    return [f(i / 72) for i in range(72)], True, {}


def idle_eat(B):
    """For bodies that bring no clips of their own (the boar)."""
    def idle(t):
        w = 2 * pi * t
        body = {"spine1": (1.2 * sin(2 * w), 0, 0), "neck": (2.5 * sin(w + .5), 6 * sin(w), 0), "head": (3 * sin(w), 9 * sin(w), 0),
                "ear_l": (0, 14 * max(0, sin(4 * w)) ** 8, 0), "ear_r": (0, -14 * max(0, sin(4 * w + 1)) ** 8, 0), **B.tail(2 * w, 14, 3)}
        return B.pose(body, (0, 0, -0.012 * B.lh * (1 - cos(2 * w))))

    def eat(t):
        w = 2 * pi * t
        body = {"spine1": (-4, 0, 0), "spine2": (-9, 0, 0), "neck": (-20, 5 * sin(w), 0), "head": (-26 + 5 * sin(4 * w), 6 * sin(w), 0), **B.tail(2 * w, 14, 3)}
        return B.pose(body, (0, 0.05 * B.lh, -0.10 * B.lh), (-7, 0, 0))
    return {"idle": ([idle(i / 60) for i in range(60)], True, {}), "eat": ([eat(i / 48) for i in range(48)], True, {})}


def clips_for(name, S, B, need_idle=False):
    C = idle_eat(B) if need_idle else {}
    C["walk"] = walk(name, S, B)
    C["run"] = run(name, S, B, *S["run"])
    if name == "bear":
        C.update(bear(B))
    elif name == "hedgehog":
        C.update(hedgehog(B))
    elif S.get("hop"):
        C.update(leaper(B))
    elif name == "boar":
        C.update(boar(B))
        C["charge"] = run(name, S, B, .42, 1.35, .30, 24)
    else:
        C.update(biter(B))
    if name in ("wolf", "fox"):
        C["sleep"] = lie(B)
    C.update(hurt(B))
    C.update(death(name, B))
    return C
