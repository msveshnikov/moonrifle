"""Stag, lynx, giant toad, crawler and owl: bone maps from the Tripo skeletons and clips on lib_beast / lib_monster."""
import math

import numpy as np
from mathutils import Matrix, Vector

import beast_clips as bc
import build_selena as bs
import lib_anim as la
import lib_beast as lb
import lib_monster as lm
from beast_clips import both, head_up, seq, times
from lib_anim import smooth
from lib_beast import K, LEGS, step

V = Vector
sin, cos, pi = math.sin, math.cos, math.pi


class Beast(lb.Beast):
    """base: rotations that every pose gets (a head that the raw model holds askew); drop: the feet that hang over the floor in the raw model."""

    def __init__(self, rig, mesh, legs=LEGS, base=None, flat=False, narrow=0.0):
        super().__init__(rig, mesh, legs)
        self.base = base or {}
        self.off = {l: (-self.leg[l]["c"].z if flat else 0.0) for l in legs}
        self.flat = flat
        self.nar = {l: -math.copysign(narrow, self.leg[l]["c"].x) for l in legs}

    def pose(self, body=None, move=(0, 0, 0), turn=(0, 0, 0), pivot=None, feet=None, fk=None):
        b = dict(body or {})
        for k, a in self.base.items():
            b[k] = tuple(x + y for x, y in zip(b.get(k, (0, 0, 0)), a))
        if self.flat and feet is not False:
            f = feet or {}
            feet = {l: tuple(x + y for x, y in zip(f.get(l, (0, 0, 0, 0)), (self.nar[l], 0, self.off[l], 0))) for l in self.legs}
        return super().pose(b, move, turn, pivot, feet or None, fk)


def begin(name, scale, names, target, origin, headbone="head", up=0.0, parents=None, repaint=None, head_r=.20):
    arm, mesh, rig, _ = lm.load(name + "_rigged.glb")
    T, _ = lm.stand(arm, mesh, rig, scale, origin, {}, up=up)
    first = next(b for b, n in names.items() if n == headbone)
    h = rig.head(first)
    bs.decimate(mesh, target, lambda p: .75 if (p - h).length < head_r * scale else .3)
    rep = (lambda n, W, P: repaint(n, W, P, scale)) if repaint else None
    rig2, _ = lm.condense(arm, mesh, rig, names, {"hips": "root", **(parents or {})}, {"root": (V((0, 0, 0)), V((0, 0, .15)), None)}, rep)

    def raw(o, d):
        """Ray in the raw axes (front +X, left +Y) -> in the game axes."""
        return "abs", T @ V(o), T.to_3x3() @ V(d)
    return arm, mesh, rig2, raw


def legs(tab):
    """{leg: (up, low, paw)} -> names"""
    return {b: "leg_%s_%s" % (l, k) for l, bones in tab.items() for b, k in zip(bones, ("up", "low", "paw"))}


def parents(ls, front="spine2", back="hips"):
    return {"leg_%s_up" % l: (front if l[0] == "f" else back) for l in ls}


def with_jaw(rig, clip, f, sign=1):
    """Adds the jaw to a finished clip: f(t) = degrees closed (+)."""
    ps, loop, ex = clip
    out = []
    for i, p in enumerate(ps):
        q = dict(p)
        r = rig.R["jaw"].to_3x3()
        q["jaw"] = (r.inverted() @ lb.E3(sign * f(i / max(1, len(ps) - 1))) @ r).to_4x4()
        out.append(q)
    return out, loop, ex


def turned(rig, clip, b, f):
    """Turns a bone of a finished clip on top of its pose: f(t) = (pitch, yaw, roll)."""
    ps, loop, ex = clip
    out = []
    for i, p in enumerate(ps):
        q = dict(p)
        r = rig.R[b].to_3x3()
        q[b] = (r.inverted() @ lb.E3(*f(i / max(1, len(ps) - 1))) @ r).to_4x4() @ q.get(b, la.I4)
        out.append(q)
    return out, loop, ex


# ------------------------------------------------------------------ stag
def stag():
    N = {"Spine_0": "hips", "Spine_1": "spine1", "Spine_2": "spine1", "Spine_3": "spine2", "0_Left_Limb_0": "spine2", "0_Right_Limb_0": "spine2",
         "Spine_4": "neck", "Head_0": "neck", "Head_1": "head", "bone_30": "tail1", "bone_31": "tail2", "bone_32": "tail3", "bone_33": "hips",
         **legs({"fl": ["0_Left_Limb_1", "0_Left_Limb_2", "0_Left_Limb_3"], "fr": ["0_Right_Limb_1", "0_Right_Limb_2", "0_Right_Limb_3"],
                 "bl": ["1_Left_Limb_0", "1_Left_Limb_1", "1_Left_Limb_2"], "br": ["1_Right_Limb_0", "1_Right_Limb_1", "1_Right_Limb_2"]})}

    def antlers(n, W, P, s):
        k = P[:, 2] > .752 * s
        W[k] = 0
        W[k, n.index("head")] = 1
        return W
    arm, mesh, rig, raw = begin("stag", 2.60, N, 15000, (-.02, 0), parents=parents(LEGS), repaint=antlers)
    B = Beast(rig, mesh, base={"head": (0, -20, 0), "neck": (0, -6, 0)})
    C = bc.idle_eat(B)
    S = dict(walk=(1.15, .78), run=(.52, 1.35, .28))
    C["walk"] = bc.walk("stag", S, B)
    C["run"] = bc.run("stag", S, B, *S["run"])
    C["charge"] = bc.run("stag", S, B, .52, 1.35, .28, 46)
    h = B.lh

    def gore(t):
        fwd = K(t, (0, 0), (.36, -.18), (.52, .36), (.68, .36), (1, 0)) * h
        low = K(t, (0, 0), (.32, 1), (.48, 1), (.60, 0), (1, 0))
        toss = K(t, (.44, 0), (.60, 1), (.72, .7), (.92, 0))
        ft = {}
        for l in LEGS:
            o = (0.0 if l[0] == "f" else 0.08) + (0.03 if l[1] == "r" else 0)
            y, z = step(t, (.38 + o, 0), (.52 + o, .32), (.72 + o, .32), (.88 + o, 0), h=.12 * h)
            ft[l] = (0, y * h, z, 0)
        sh = 10 * sin(4 * pi * t) * K(t, (.5, 0), (.57, 1), (.72, 0))
        paw = max(0, sin(4 * pi * t / .36)) * (t < .36)                 # paws the ground before it strikes
        ft["fr"] = (0, ft["fr"][1] - .10 * h * paw, ft["fr"][2] + .16 * h * paw, 25 * paw)
        body = {"spine1": (-3 * low + 5 * toss, 0, 0), "spine2": (-10 * low + 10 * toss, 0, 0), "neck": (-52 * low + 14 * toss, sh * .5, 0),
                "head": (-30 * low + 16 * toss, sh, 8 * toss), **B.tail(2 * pi * t, 10, 4, 14)}
        return B.pose(body, (0, fwd, -.08 * h * low), (-4 * low + 6 * toss, 0, 0), None, ft)
    C["attack"] = (seq(1.15, gore), False, {**times(1.15, hit_time=.55, hit_window=(.48, .66)), "lunge_m": round(.36 * h, 2)})

    def bugle(t):
        k = K(t, (0, 0), (.25, 1), (.75, 1), (1, 0))
        return B.pose({"neck": (18 * k, 0, 0), "head": (44 * k + 2 * sin(40 * t) * k, 4 * sin(6 * t) * k, 0), "spine2": (4 * k, 0, 0), **B.tail(6 * t, 8, 4, 10 * k)}, (0, -.05 * h * k, 0))
    C["roar"] = (seq(1.8, bugle), False, {})

    def graze(t):
        w = 2 * pi * t
        return B.pose({"spine1": (-3, 0, 0), "spine2": (-12, 0, 0), "neck": (-66, 4 * sin(w), 0), "head": (-6 + 5 * sin(4 * w), 6 * sin(w), 0), **B.tail(2 * w, 14, 3)},
                      (0, .06 * h, -.12 * h), (-9, 0, 0))
    C["eat"] = ([graze(i / 60) for i in range(60)], True, {})
    C.update(bc.hurt(B))
    C.update(bc.death("stag", B))
    # the antlers keep the head off the ground
    C["death"] = turned(rig, C["death"], "neck", lambda t: (0, 0, K(t, (.25, 0), (.6, -28))))
    C["death"] = turned(rig, C["death"], "head", lambda t: (K(t, (.25, 0), (.6, 12)), 0, K(t, (.25, 0), (.6, -48))))
    spec = dict(weak=[dict(ray=raw((1, 0, .50), (-1, 0, 0)), r=.17, bone="spine2")],
                eyes=[raw((1, .035, .712), (-1, 0, 0)), raw((.213, 1, .712), (0, -1, 0))], eye_r=.055,
                shell=[(raw((1, 0, .50), (-1, 0, 0)), .21), (raw((1, .045, .565), (-1, 0, 0)), .16), (raw((1, -.045, .565), (-1, 0, 0)), .16)],
                data=dict(shoulder_m=1.5, hp=1, damage=26, sight_m=18, charge_speed=C["charge"][2]["speed"], dawn="calm"))
    return lm.finish("stag", arm, mesh, rig, C, spec)


# ------------------------------------------------------------------ lynx
def lynx():
    N = {"Spine_0": "hips", "Spine_1": "spine1", "Spine_2": "spine1", "Spine_3": "spine2", "bone_13": "spine2", "bone_19": "spine2",
         "Spine_4": "neck", "Head_0": "neck", "Head_1": "head", "bone_8": "jaw", "bone_30": "hips", "bone_36": "hips",
         "bone_26": "tail1", "bone_27": "tail2", "bone_28": "tail3",
         **legs({"fl": ["0_Left_Limb_0", "0_Left_Limb_1", "0_Left_Limb_2"], "fr": ["0_Right_Limb_0", "0_Right_Limb_1", "0_Right_Limb_2"],
                 "bl": ["1_Left_Limb_0", "1_Left_Limb_1", "1_Left_Limb_2"], "br": ["1_Right_Limb_0", "1_Right_Limb_1", "1_Right_Limb_2"]})}
    arm, mesh, rig, raw = begin("lynx", 1.72, N, 14500, (.02, 0), parents=parents(LEGS), head_r=.16)
    B = Beast(rig, mesh)
    h = B.lh
    C = {"idle": bc.idle_eat(B)["idle"]}
    S = dict(walk=(1.0, .80), run=(.44, 1.35, .30))
    C["walk"] = bc.walk("lynx", S, B)
    C["run"] = bc.run("lynx", S, B, *S["run"])
    C.update(bc.biter(B))

    def pounce(t):
        """Crouches, wriggles, flies at the throat with open claws."""
        fwd = K(t, (0, 0), (.38, -.25), (.62, 3.2), (1, 3.2)) * h
        up = K(t, (.38, 0), (.50, 1), (.63, 0)) * 1.15 * h
        air = min(1, up / (.3 * h))
        cr = K(t, (0, 0), (.20, 1), (.36, 1), (.44, 0), (.60, 0), (.70, .8), (1, 0))
        pit = K(t, (.36, 0), (.46, 24), (.62, -14), (.76, 0))
        wr = sin(26 * t) * K(t, (.14, 0), (.22, 1), (.36, 0))
        ff = K(t, (.36, 0), (.62, 3.2)) * h
        ft = {l: (0, ff + (.42 if l[0] == "f" else -.50) * h * air, up + (.20 * h * air if l[0] == "f" else 0), 35 * air) for l in LEGS}
        body = {"hips": (6 * cr, 10 * wr, 0), "spine1": (-6 * cr + 8 * air, 5 * wr, 0), "spine2": (-6 * cr + 6 * air, 0, 0), **head_up(6 * cr + 10 * air - .5 * pit), **B.tail(9 * t, 12, 5, 14)}
        p = B.pose(body, (0, fwd, up - .26 * h * cr), (pit, 0, 0), None, ft)
        return p
    ps = seq(1.35, pounce)
    end = 3.2 * h                                                      # the game moves the body: the clip stays in place
    ps = [travel(rig, p, -K(i / (len(ps) - 1), (.38, 0), (.62, 1)) * end) for i, p in enumerate(ps)]
    C["pounce"] = (ps, False, {**times(1.35, hit_time=.60, hit_window=(.52, .68)), "leap": times(1.35, a=(.38, .62))["a"], "leap_m": round(end, 2)})
    C.update(bc.hurt(B))
    C.update(bc.death("lynx", B))
    shut = lambda t: 0.0
    C["idle"] = with_jaw(rig, C["idle"], lambda t: 15 + 4 * sin(2 * pi * t))
    C["walk"] = with_jaw(rig, C["walk"], lambda t: 17)
    C["run"] = with_jaw(rig, C["run"], lambda t: 8 + 5 * sin(2 * pi * t))
    C["attack"] = with_jaw(rig, C["attack"], lambda t: K(t, (0, 15), (.30, -4), (.43, -6), (.48, 24), (.72, 22), (1, 15)))
    C["pounce"] = with_jaw(rig, C["pounce"], lambda t: K(t, (0, 15), (.40, 4), (.55, -6), (.62, 24), (.8, 20), (1, 15)))
    C["hurt"] = with_jaw(rig, C["hurt"], lambda t: K(t, (0, 15), (.2, -4), (1, 15)))
    C["death"] = with_jaw(rig, C["death"], lambda t: K(t, (0, 15), (.2, -4), (.7, 8)))
    spec = dict(weak=[dict(ray=raw((1, 0, .30), (-1, 0, 0)), r=.13, bone="spine2")],
                eyes=[raw((1, -.049, .449), (-1, 0, 0)), raw((1, .031, .449), (-1, 0, 0))], eye_r=.020,
                shell=[(raw((1, 0, .30), (-1, 0, 0)), .16), (raw((.15, 0, 2), (0, 0, -1)), .19)],
                data=dict(shoulder_m=.95, hp=1, damage=20, sight_m=17, dawn="calm"))
    return lm.finish("lynx", arm, mesh, rig, C, spec)


def travel(rig, p, y):
    """Moves the root forward by y (metres)."""
    q = dict(p)
    m = rig.fk(p)["root"].copy()
    m.translation.y -= y
    q["root"] = rig.R["root"].inverted() @ m
    return q


# ------------------------------------------------------------------ giant toad
def toad():
    N = {"Spine_0": "hips", "Spine_1": "spine1", "Spine_2": "spine2", "Head_0": "spine2", "bone_13": "spine2", "bone_26": "spine2", "Head_1": "head", "Head_2": "jaw",
         "bone_38": "hips", "1_Left_Limb_0": "hips",
         **legs({"fl": ["0_Left_Limb_0", "0_Left_Limb_1", "0_Left_Limb_2"], "fr": ["0_Right_Limb_0", "0_Right_Limb_1", "0_Right_Limb_2"],
                 "bl": ["1_Left_Limb_1", "1_Left_Limb_2", "1_Left_Limb_3"], "br": ["bone_40", "bone_41", "bone_42"]})}
    arm, mesh, rig, raw = begin("toad", 1.85, N, 15000, (-.03, 0), parents=parents(LEGS), head_r=.30)
    B = Beast(rig, mesh)
    h = B.lh
    rest = {l: (0, 0, 0, 0) for l in LEGS}

    def idle(t):
        w = 2 * pi * t
        a = sin(3 * w)
        return B.pose({"spine1": (1.5 * sin(w), 0, 0), "spine2": (1.2 * a, 0, 0), "head": (1.5 * a, 5 * sin(w), 0), "jaw": (6 + 3 * a, 0, 0)}, (0, 0, -.02 * h * (1 + sin(w))), feet=rest)
    C = {"idle": (seq(3.0, idle)[:-1], True, {})}

    def body(p):
        w = 2 * pi * p
        return (.05 * h * sin(w), 0, .03 * h * cos(2 * w)), (2 * sin(2 * w), 4 * sin(w), 5 * sin(w)), {"head": (2 * sin(2 * w), -4 * sin(w), 0), "jaw": (8, 0, 0)}
    ps, v = B.gait(.9, .9 * h, .66, {"bl": 0, "fr": .05, "br": .5, "fl": .55}, .22 * h, .04 * h, body)
    C["walk"] = (ps, True, {"speed": round(v, 2), "foot_slide_m": round(B.contact_drift(ps, v), 4)})

    def hop(n, dist, high, T0, T1, wind=.3):
        """One leap: crouch until T0, in the air until T1."""
        def f(t):
            u = min(1, max(0, (t - T0) / (T1 - T0)))
            up = 4 * u * (1 - u) * high
            air = min(1, up / (.25 * high))
            cr = K(t, (0, 0), (T0 * .75, 1), (T0 + .04, -.2), (T1 - .03, 0), (T1 + .08, 1.1), (1, 0))
            pit = K(t, (T0 * .8, 0), (T0 + .08, 20), (T1 - .02, -10), (T1 + .1, -4), (1, 0))
            y = dist * u
            ft = {l: (0, y + ((.28 if u > .4 else -.1) if l[0] == "f" else -.75 * sin(pi * min(1, u * 1.25))) * h * air, up + (.15 * h * air if l[0] == "f" else 0), 40 * air) for l in LEGS}
            p = B.pose({"spine1": (-4 * cr, 0, 0), "head": (4 * cr - .4 * pit, 0, 0), "jaw": (K(t, (T0, 8), (T0 + .1, -4), (T1, -4), (T1 + .06, 14), (1, 8)), 0, 0)}, (0, y, up - .22 * h * cr), (pit, 0, 0), None, ft)
            return travel(rig, p, -y)
        return seq(n, f)
    T = .85
    r = hop(T, 0, .75 * h, .26, .74)
    C["run"] = (r[:-1], True, {"speed": 3.6, "hop": [.26 * T, .74 * T]})

    def bite(t):
        fwd = K(t, (0, 0), (.36, -.22), (.52, .62), (.66, .62), (1, 0)) * h
        cr = K(t, (0, 0), (.32, 1), (.48, -.2), (.58, .5), (1, 0))
        op = K(t, (0, 8), (.34, -8), (.50, -12), (.56, 18), (.70, 18), (1, 8))
        ft = {}
        for l in LEGS:
            y, z = step(t, (.38, 0), (.52, .5 if l[0] == "f" else .22), (.72, .5 if l[0] == "f" else .22), (.90, 0), h=.25 * h)
            ft[l] = (0, y * h, z, 0)
        return B.pose({"spine1": (3 * cr, 0, 0), "spine2": (4 * cr, 0, 0), "head": (K(t, (0, 0), (.36, 14), (.52, -8), (.7, -8), (1, 0)), 0, 0), "jaw": (op, 0, 0)},
                      (0, fwd, -.16 * h * cr), (K(t, (0, 0), (.36, 9), (.52, -8), (.68, -6), (1, 0)), 0, 0), None, ft)
    C["attack"] = (seq(1.1, bite), False, {**times(1.1, hit_time=.53, hit_window=(.46, .62)), "lunge_m": round(.6 * h, 2)})

    def tongue(t):
        k = K(t, (0, 0), (.38, 1), (.46, -.7), (.66, -.6), (.85, 0))
        return B.pose({"spine2": (7 * k, 0, 0), "head": (16 * k, 0, 0), "jaw": (K(t, (0, 8), (.38, 14), (.45, -14), (.68, -12), (.78, 14), (1, 8)), 0, 0)}, (0, -.18 * h * k, -.06 * h * abs(k)), (9 * k, 0, 0), None, rest)
    C["tongue"] = (seq(1.3, tongue), False, {"cast_time": .60, "back_time": .90, "hit_window": [.58, .75], "reach_m": 5.0})
    T = 1.5
    C["leap"] = (hop(T, 0, 2.2 * h, .30, .72), False, {**times(T, hit_time=.72, hit_window=(.68, .78)), "leap": [round(.30 * T, 2), round(.72 * T, 2)], "leap_m": 5.0, "ring_m": 3.0})

    def hurt(t):
        k = K(t, (0, 0), (.2, 1), (1, 0))
        return B.pose({"spine2": (-5 * k, 8 * k, 0), "head": (14 * k, 18 * k, 10 * k), "jaw": (8 - 18 * k, 0, 0)}, (0, -.16 * h * k, -.14 * h * k), (4 * k, 0, 7 * k), None, rest)
    C["hurt"] = (seq(.55, hurt), False, {})

    def death(t):
        """It sinks like an empty bag, the legs slide apart."""
        k = K(t, (0, 0), (.12, .25), (.24, .1), (.62, 1), (.72, .93), (.82, 1))
        ft = {l: ((.42 if l[1] == "l" else -.42) * h * k, (.35 if l[0] == "f" else -.25) * h * k, 0, 0) for l in LEGS}
        p = B.pose({"spine1": (-3 * k, 0, 0), "spine2": (-6 * k, 0, 0), "head": (K(t, (0, 0), (.15, 22), (.62, -16)), 8 * k, 12 * k), "jaw": (K(t, (0, 8), (.15, -12), (.7, 10)), 0, 0)},
                   (0, -.05 * h * k, -.46 * h * k), (K(t, (0, 0), (.15, 8), (.62, -5)), 0, 6 * k), None, ft)
        return la.mix_pose(p, B.ground(p, -.02 * h, .6), K(t, (.3, 0), (.6, 1)))
    C["death"] = (seq(1.5, death), False, {})
    spec = dict(weak=[dict(ray=raw((1, .02, .215), (-1, 0, 0)), r=.19, bone="spine2")],
                eyes=[raw((1, -.135, .535), (-1, 0, 0)), raw((1, .102, .542), (-1, 0, 0))], eye_r=.052,
                shell=[(raw((1, .02, .215), (-1, 0, 0)), .24), (raw((-.05, .02, 2), (0, 0, -1)), .34)],
                data=dict(shoulder_m=1.1, hp=1, damage=24, sight_m=11, dawn="calm"))
    return lm.finish("toad", arm, mesh, rig, C, spec)


# ------------------------------------------------------------------ crawler
CL = ("l1", "r1", "l2", "r2", "l3", "r3", "l4", "r4")


def crawler():
    N = {"Spine_1": "hips", "Spine_0": "spine1", "3_Left_Limb_2": "spine1", "3_Left_Limb_1": "spine2", "3_Left_Limb_0": "spine2", "bone_2": "head",
         "Spine_2": "tail1", "Spine_3": "tail2", "Head_0": "tail3", "Head_2": "tail4", "bone_35": "feel_l", "bone_38": "feel_r",
         **legs({"l1": ["bone_12", "bone_13", "bone_14"], "r1": ["bone_15", "bone_16", "bone_17"], "l2": ["3_Right_Limb_0", "3_Right_Limb_1", "3_Right_Limb_2"],
                 "r2": ["2_Left_Limb_0", "2_Left_Limb_1", "2_Left_Limb_2"], "l3": ["2_Right_Limb_0", "2_Right_Limb_1", "2_Right_Limb_2"],
                 "r3": ["1_Left_Limb_0", "1_Left_Limb_1", "1_Left_Limb_2"], "l4": ["bone_41", "1_Right_Limb_0", "1_Right_Limb_1"], "r4": ["bone_44", "0_Left_Limb_0", "0_Left_Limb_1"]})}
    arm, mesh, rig, raw = begin("crawler", 1.9, N, 15000, (0, 0), up=21, head_r=.2)
    B = Beast(rig, mesh, CL, flat=True, narrow=.13)
    ph = {"l1": 0, "r2": .10, "l3": .20, "r4": .30, "r1": .5, "l2": .60, "r3": .70, "l4": .80}
    rigid = {l: ((0, 0, 0),) * 3 for l in CL}
    piv = V((0, .25, .30))

    def curlup(a, b=0.0):
        """Every leg folds in under the belly by a degrees."""
        return {l: ((0, 0, (-1 if l[0] == "r" else 1) * a), (0, 0, (-1 if l[0] == "r" else 1) * (a * .9 + b)), (0, 0, (-1 if l[0] == "r" else 1) * a * .7)) for l in CL}

    def snake(w, k=1.0, lift=0.0):
        """The body writhes from side to side; lift = the tail end up."""
        return {"head": (3 * k * sin(w + 1), 7 * k * sin(w), 0), "spine2": (0, 5 * k * sin(w - .5), 0), "spine1": (0, 4 * k * sin(w - 1), 0),
                "tail1": (2 * k * sin(w), 6 * k * sin(w - 1.6), 0), "tail2": (-lift, 9 * k * sin(w - 2.2), 0), "tail3": (-lift, 11 * k * sin(w - 2.8), 0), "tail4": (-lift, 13 * k * sin(w - 3.4), 0),
                "feel_l": (6 * k * sin(w), 0, 9 * k * sin(w + 1)), "feel_r": (6 * k * sin(w + 1), 0, 9 * k * sin(w + 2))}
    C = {"idle": ([B.pose(snake(2 * pi * i / 60, .7), (0, 0, .012 * sin(4 * pi * i / 60))) for i in range(60)], True, {})}
    for nm, T, st, duty, lf in (("walk", .70, .46, .62, .10), ("run", .30, .60, .50, .13)):
        ps, v = B.gait(T, st, duty, ph, lf, .02, lambda p: ((0, 0, .008 * sin(4 * pi * p)), (0, 0, 1.5 * sin(2 * pi * p)), snake(2 * pi * p, 1.0)))
        C[nm] = (ps, True, {"speed": round(v, 2), "foot_slide_m": round(B.contact_drift(ps, v), 4)})
    up4 = ("l1", "r1", "l2", "r2")

    def strike(t):
        a = K(t, (0, 0), (.34, 1), (.52, .94), (.62, -.10), (.74, -.08), (1, 0))            # how far the front is up
        y = K(t, (0, 0), (.36, -.16), (.52, -.18), (.62, .42), (.76, .38), (1, 0))
        k = max(0, a)
        sh = 8 * sin(34 * t) * K(t, (.3, 0), (.38, 1), (.52, 0))
        ft = {}
        for l in CL:
            s = 1 if l[0] == "l" else -1
            if l in up4:
                ft[l] = (-s * .16 * k, y * .9 + (.10 if l[1] == "1" else -.02) * k, (.62 if l[1] == "1" else .42) * k + .03 * k * sin(30 * t + ord(l[1]) + s), -40 * k)
            else:
                g, z = step(t, (.50, 0), (.64, .22), (.80, .22), (.95, 0), h=.08)
                ft[l] = (0, g, z, 0)
        return B.pose({"spine1": (16 * k, sh * .4, 0), "spine2": (24 * k, sh * .5, 0), "head": (-26 * k + 14 * K(t, (.55, 0), (.63, -1), (.8, 0)), sh, 0), "tail1": (8 * k, 0, 0), "tail3": (-14 * k, 0, 0)},
                      (0, y, .05 * k), (22 * k, 0, 0), piv, ft)
    C["attack"] = (seq(1.15, strike), False, {**times(1.15, hit_time=.60, hit_window=(.55, .70), weak_open=(.18, .58)), "lunge_m": .42})

    def dig(t):
        """Head first into the ground."""
        k = K(t, (0, 0), (.22, .25), (1, 1))
        tr = sin(60 * t) * K(t, (.1, 0), (.3, 1), (.8, 1), (1, 0))
        a = B.pose({"head": (-30 * min(1, k * 3), 5 * tr, 0), "spine2": (-26 * min(1, k * 2), 3 * tr, 0), "spine1": (-16 * k, 0, 0), "tail2": (10 * k, 4 * tr, 0), "tail3": (12 * k, 6 * tr, 0)},
                   (.02 * tr, .55 * k, -1.55 * k * k), (-58 * k, 0, 0), piv, None, {l: tuple((0, 0, 0) for _ in range(3)) for l in CL})
        return la.mix_pose(B.pose(snake(0, .7)), a, K(t, (0, 0), (.24, 1)))
    dg = seq(.95, dig)
    C["burrow"] = (dg, False, {"under_time": .85})

    def out(t):
        """Bursts out of the ground belly first, then falls on its legs."""
        z = K(t, (0, -2.1), (.30, .50), (.40, .55), (.60, 0))
        pit = K(t, (0, 88), (.34, 78), (.62, 0), (.70, 3), (.8, 0))
        k = pit / 88
        fl = {l: ((24 * sin(26 * t + i) * k, 0, (1 if l[0] == "r" else -1) * 24 * k), (0, 0, 0), (0, 0, (-1 if l[0] == "r" else 1) * 30 * k)) for i, l in enumerate(CL)}
        a = B.pose({"head": (-34 * k, 8 * sin(20 * t) * k, 0), "spine2": (10 * k, 0, 0), "tail2": (-8 * k, 0, 0), "tail3": (-10 * k, 0, 0)}, (0, -.25 * k, z), (pit, 0, 0), piv, None, fl)
        return la.mix_pose(a, B.pose(snake(0, .7), (0, 0, -.06 * K(t, (.56, 0), (.66, 1), (.85, 0)))), K(t, (.46, 0), (.62, 1)))
    C["emerge"] = (seq(1.35, out), False, {**times(1.35, hit_time=.20, hit_window=(.10, .34), weak_open=(.24, .60)), "ring_m": 1.4})

    def hurt(t):
        k = K(t, (0, 0), (.2, 1), (1, 0))
        return B.pose({"head": (26 * k, 22 * k, 0), "spine2": (12 * k, 12 * k, 0), "tail1": (14 * k, 0, 0), "tail2": (16 * k, -12 * k, 0), "tail3": (16 * k, -14 * k, 0)}, (0, -.14 * k, .02 * k), (0, 0, 9 * k))
    C["hurt"] = (seq(.5, hurt), False, {})

    def death(t):
        r = K(t, (.10, 0), (.46, 180))
        z = .30 * sin(pi * min(1, max(0, (t - .10) / .36))) + K(t, (.30, 0), (.46, .04))
        cu = K(t, (.40, 0), (.75, 1), (.80, .8), (.86, 1))
        w = 30 * t
        tw = K(t, (.46, 1), (.9, 0))
        a = B.pose({"head": (-26 * cu, 6 * sin(w) * tw, 0), "spine2": (-14 * cu, 0, 0), "tail1": (10 * cu, 0, 0), "tail2": (18 * cu, 8 * sin(w) * tw, 0), "tail3": (20 * cu, 0, 0), "tail4": (22 * cu, 0, 0)},
                   (0, 0, z), (0, 0, r), piv, None, curlup(16 * cu + 9 * sin(w) * tw, 26 * cu))
        p = la.mix_pose(B.pose({"head": (24 * K(t, (0, 0), (.08, 1), (.2, 0)), 0, 0)}), a, K(t, (.06, 0), (.22, 1)))
        return la.mix_pose(p, B.ground(p, 0, .5), K(t, (.34, 0), (.46, 1)))
    C["death"] = (seq(1.6, death), False, {})
    spec = dict(weak=[dict(ray=("abs", V((0, -.16, -.6)), V((0, 0, 1))), r=.14, bone="spine2")],
                eyes=[raw((1, -.067, .193), (-1, 0, 0)), raw((1, .070, .195), (-1, 0, 0))], eye_r=.045,
                shell=[(("abs", V((0, -.05, 2)), V((0, 0, -1))), .22), (("abs", V((0, .35, 2)), V((0, 0, -1))), .22)],
                data=dict(shoulder_m=.55, hp=1, damage=18, sight_m=12, dawn="burrow"))
    return lm.finish("crawler", arm, mesh, rig, C, spec)


# ------------------------------------------------------------------ owl
def owl():
    N = {"Spine_0": "body", "Spine_1": "chest", "Head_0": "neck", "Head_1": "head", "bone_35": "tail",
         "Spine_2": "wing_l1", "bone_14": "wing_l2", "bone_15": "wing_l3", "bone_16": "wing_l4",
         "bone_6": "wing_r1", "bone_7": "wing_r2", "bone_8": "wing_r3", "bone_9": "wing_r4",
         **{"0_%s_Limb_%d" % (s, i): "leg_%s_%s" % (t, k) for s, t in (("Left", "l"), ("Right", "r")) for i, k in enumerate(("up", "low", "paw"))}}
    arm, mesh, rig, raw = lm_begin("owl", 2.35, N, 12000)
    Bd = lm.Body.__new__(lm.Body)
    Bd.rig, Bd.skin = rig, lb.Skin(rig, mesh)
    print("owl bones", {b: tuple(round(x, 2) for x in rig.head(b)) for b in rig.order})

    def pose(wing, sweep=0.0, tip=0.0, pitch=0.0, move=(0, 0, 0), head=(0, 0, 0), legs_=0.0, talons=0.0, tail=0.0, yaw=0.0, roll=0.0, twist=0.0, fold=0.0):
        """wing = degrees up (+) or down of the whole wing from the raised rest pose, tip = extra bend of the outer half, sweep = back,
        twist = leading edge down, fold = the outer half folds back along the body; pitch = nose down; legs_ = swung back, talons = forward."""
        r = {"chest": (0, 0, 0), "neck": (head[0] * .4, head[1] * .4 - pitch * .35, head[2] * .4), "head": (head[0] * .6, head[1] * .6 - pitch * .55, head[2] * .6), "tail": (0, tail, 0)}
        for s, g in (("l", 1), ("r", -1)):
            r["wing_%s1" % s] = (g * sweep * .5, twist * .5, -g * wing * .45)
            r["wing_%s2" % s] = (g * sweep * .5, twist * .5, -g * wing * .55)
            r["wing_%s3" % s] = (g * fold * .55, 0, -g * tip * .6)
            r["wing_%s4" % s] = (g * fold * .45, 0, -g * tip * .4)
            r["leg_%s_up" % s] = (0, legs_ * .7 - talons, 0)
            r["leg_%s_low" % s] = (0, legs_ * .5 - talons * .5, 0)
            r["leg_%s_paw" % s] = (0, legs_ * .3 - talons * .7, 0)
        q = Bd.edit({}, {b: r[b] for b in rig.order if b in r})
        d = Matrix.Translation(V((0, 0, .85)) + V((move[0], -move[1], move[2]))) @ lb.E3(-pitch, yaw, roll).to_4x4() @ Matrix.Translation(V((0, 0, -.85)))
        q["root"] = rig.R["root"].inverted() @ d @ rig.R["root"]
        return q

    def flap(w, amp, mid):
        """One beat: the tip follows the arm."""
        return dict(wing=mid + amp * sin(w), tip=-amp * .75 * sin(w - 1.0) - 4, twist=16 * cos(w), sweep=-8 * cos(w))
    n = 22
    C = {"idle": ([pose(pitch=-6, move=(0, 0, -.10 * sin(2 * pi * i / n - .4)), head=(0, 6, 0), legs_=8 + 5 * sin(2 * pi * i / n), tail=8 * sin(2 * pi * i / n), **flap(2 * pi * i / n, 44, -38)) for i in range(n)], True, {})}
    n = 24
    C["walk"] = ([pose(pitch=22, move=(0, 0, -.08 * sin(2 * pi * i / n - .4)), legs_=46, tail=-6, **flap(2 * pi * i / n, 38, -40)) for i in range(n)], True, {"speed": 3.0})
    n = 48
    gl = []
    for i in range(n):                                                 # two strong beats, then a glide
        t = i / n
        k = K(t, (0, 1), (.42, 1), (.55, 0), (.90, 0), (1, 1))
        f = flap(2 * pi * t * 3, 42 * k, -44)
        gl.append(pose(pitch=48, move=(0, 0, -.07 * k * sin(6 * pi * t - .4)), legs_=66, tail=-12, roll=5 * (1 - k) * sin(9 * t), **f))
    C["fly"] = (gl, True, {"speed": 7.5})

    def dive(t):
        """Climbs, folds the wings, comes down talons first and beats back up."""
        k = K(t, (0, 0), (.30, 1), (.38, 1), (.52, 0))                    # folded
        o = K(t, (.46, 0), (.56, 1), (.70, .4), (1, 0))                   # wide open brake
        ta = K(t, (.36, 0), (.52, 1), (.66, 1), (.85, 0))
        z = K(t, (0, 0), (.30, .55), (.56, -1.0), (.68, -.9), (1, 0))
        y = K(t, (0, 0), (.30, -.35), (.56, .75), (.68, .75), (1, 0))
        fl = K(t, (0, 1), (.2, 1), (.3, 0), (.60, 0), (.72, 1))
        f = flap(2 * pi * t * 3.2, 42 * fl, -38 * fl)
        f["wing"] += -14 * k + 6 * o
        f["sweep"] += 52 * k - 10 * o
        return pose(pitch=K(t, (0, -6), (.28, 16), (.40, 58), (.56, -34), (.70, -26), (1, -6)), move=(0, y, z), head=(0, 6 + 10 * o, 0), legs_=8 + 40 * k, talons=62 * ta, tail=26 * o, fold=62 * k, **f)
    C["attack"] = (seq(1.35, dive), False, {**times(1.35, hit_time=.55, hit_window=(.49, .63), weak_open=(.44, .72)), "lunge_m": .75, "drop_m": 1.0})

    def screech(t):
        k = K(t, (0, 0), (.22, 1), (.78, 1), (1, 0))
        f = flap(2 * pi * t * 3, 44 * (1 - k) + 7 * k, -38 * (1 - k) + 8 * k)
        return pose(pitch=-6 - 16 * k, head=(5 * sin(50 * t) * k, 6 - 20 * k, 6 * sin(37 * t) * k), legs_=8, talons=22 * k, tail=20 * k, move=(0, 0, .15 * k), **f)
    C["screech"] = (seq(1.5, screech), False, {"cast_time": .45, "stun_m": 6.0, "weak_open": [.3, 1.2]})
    n = 60
    C["perch"] = ([pose(wing=-96 + 1.5 * sin(2 * pi * i / n), sweep=34, fold=58, tip=-20, twist=10, pitch=-12, head=(70 * K(i / n, (.1, 0), (.18, 1), (.42, 1), (.5, 0)) - 60 * K(i / n, (.6, 0), (.68, 1), (.86, 1), (.94, 0)), 4 + 2 * sin(2 * pi * i / n), 0)) for i in range(n)], True, {"rest": True})

    def hurt(t):
        k = K(t, (0, 0), (.2, 1), (1, 0))
        f = flap(2 * pi * t, 44 * (1 - k), -38 * (1 - k))
        f["wing"] += 14 * k
        return pose(pitch=-6 - 26 * k, move=(0, -.3 * k, .12 * k), roll=22 * k, yaw=20 * k, head=(20 * k, -10 * k, 14 * k), legs_=8 + 20 * k, tail=20 * k, **f)
    C["hurt"] = (seq(.55, hurt), False, {})
    C["death"] = None

    def death(t):
        """Tumbles out of the air and lies on its back, the wings spread. The game drops the body; the clip ends on the ground."""
        k = K(t, (0, 0), (.45, 1))
        p = pose(wing=K(t, (0, -38), (.2, 24), (.55, -30), (.75, -46)), tip=K(t, (0, 0), (.3, 30), (.7, -8)), pitch=-6 - 86 * k, roll=26 * sin(9 * t) * (1 - k), yaw=60 * k,
                 head=(20 * k, 26 * k, 14 * k), legs_=8 - 30 * k, tail=10 * k, twist=K(t, (.3, 0), (.7, -24)))
        g = Bd.ground2(p, .02)
        return la.mix_pose(p, g, K(t, (.10, 0), (.55, 1)))

    def ground2(p, z):
        m = rig.fk(p)["root"].copy()
        m.translation.z += z - Bd.skin.lowest(p, .6)
        q = dict(p)
        q["root"] = rig.R["root"].inverted() @ m
        return q
    Bd.ground2 = ground2
    C["death"] = (seq(1.2, death), False, {"fall": .55})
    for k in C:
        C[k] = ([wq for wq in C[k][0]], C[k][1], C[k][2])
    spec = dict(weak=[dict(ray=raw((1, 0, .335), (-1, 0, 0)), r=.15, bone="chest")],
                eyes=[raw((1, -.036, .494), (-1, 0, 0)), raw((1, .036, .494), (-1, 0, 0))], eye_r=.036,
                shell=[(raw((1, 0, .335), (-1, 0, 0)), .19)],
                data=dict(shoulder_m=1.2, hp=1, damage=18, sight_m=20, fly_height_m=2.6, dawn="calm"))
    return lm.finish("owl", arm, mesh, rig, C, spec)


def lm_begin(name, scale, names, target):
    """The owl has no hips: its body hangs on the root."""
    par = {"body": "root", "chest": "body", "wing_l1": "chest", "wing_r1": "chest", "leg_l_up": "body", "leg_r_up": "body", "tail": "body", "neck": "chest"}
    arm, mesh, rig, _ = lm.load(name + "_rigged.glb")
    T, _ = lm.stand(arm, mesh, rig, scale, (0, 0), {})
    h = rig.head("Head_1")
    bs.decimate(mesh, target, lambda p: .75 if (p - h).length < .11 * scale else .35)
    rig2, _ = lm.condense(arm, mesh, rig, names, par, {"root": (V((0, 0, 0)), V((0, 0, .15)), None)})
    return arm, mesh, rig2, lambda o, d: ("abs", T @ V(o), T.to_3x3() @ V(d))
