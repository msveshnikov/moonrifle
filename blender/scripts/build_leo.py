"""Leo and his rune sword: raw Tripo GLBs -> assets/characters/leo.gltf, assets/characters/sword.gltf, leo.json

blender -b --factory-startup -P blender/scripts/build_leo.py -- [--quick] [--only clip,clip]
--quick: strong decimation and no export; --only: bakes just these clips (to look at them with char_strip.py).

1.80 m to the crown of the head, front -Y, feet on z = 0, in-place clips at 48 fps (a swing lasts 0.1 s: 24 fps is too coarse).
Clips *_sword and the fight clips hold the sword in the right hand (SOCKET_hand); for the others it may hang on the
back (SOCKET_back). The skirt of the coat has its own bones with a baked simulation (lib_coat.py).
leo.json holds per attack: hit window, chain time, forward movement of the body and the path of the blade.
The key poses of the fight are in leo_moves.py.
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_selena as bs
import leo_moves as lm
import lib_anim as la
import lib_coat
from build_selena import Rx, Ry, Rz, V
from leo_moves import BLOCK, GUARD, TIMING, pchip
from lib_anim import smooth

la.FPS = FPS = 48
D = math.radians
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
QUICK = "--quick" in ARGS
ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else None
SCALE = 1.80 / 0.985                    # the hair is 1.5 % above the crown
TRIS = 35000
SWORD_LEN, SWORD_TRIS = 1.18, 4200
OUT = bs.OUT

# raw clip (start of the name of the action; Tripo cuts prompts at 63 characters) -> short name
RAW = {"idle": "idle", "walk": "walk", "run": "run", "jump_down": "jump_down", "fall": "death",
       "victory_celebration": "joy", "hurt": "sit_hurt", "cast_a_spell": "cast", "hit_to_body_01": "stagger",
       "A person does a quick forward dodge roll": "roll", "A running swordsman lunges": "lunge",
       "A standing person takes": "drink", "A standing person throws": "throw", "A standing man raises": "wave"}


def build_sword():
    """Local axes: origin in the middle of the grip, blade along -Y, edges +-Z, flat sides +-X."""
    o = next(x for x in bs.import_raw("leo_sword.glb") if x.type == "MESH")
    s = SWORD_LEN
    R = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0))).to_4x4()          # raw: tip at z = 0, pommel z = 1, edges +-Y
    o.data.transform(Matrix.Scale(s, 4) @ R @ Matrix.Translation(V(0, 0, -0.875)) @ o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
    n = bs.decimate(o, 2500 if QUICK else SWORD_TRIS)
    bs.save_textures(o, "sword", {"basecolor": 1024, "rm": 512, "normal": 1024}, "M_sword")
    for a in list(o.data.color_attributes):
        o.data.color_attributes.remove(a)
    o.name = o.data.name = "WEAPON_sword"
    marks = {"MARK_blade_base": V(0, (0.76 - 0.875) * s, 0), "MARK_blade_tip": V(0, (0.008 - 0.875) * s, 0),
             "MARK_grip": V(0, 0, 0)}
    for k, p in marks.items():
        e = bpy.data.objects.new(k, None)
        e.empty_display_size = 0.05
        bpy.context.scene.collection.objects.link(e)
        e.parent = o
        e.location = p
    print("sword tris", n)
    return o, marks


def sword_matrix(g, b, e):
    """Grip point, blade direction, direction of the leading edge."""
    b = b.normalized()
    e = (e - b * e.dot(b)).normalized()
    m = Matrix((-b.cross(e), -b, e)).transposed().to_4x4()
    m.translation = g
    return m


def cloth(o):
    """Tripo made the coat as smooth as vinyl (roughness 0.42, Selena has 0.70): rougher, so that the moon does not slide over it."""
    im = next(n.image for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image.name.split(".")[0].endswith("rm"))
    px = np.array(im.pixels[:], np.float32)
    px[1::4] = np.clip(px[1::4] * 1.55, 0.0, 0.88)
    im.pixels = px.tolist()
    im.file_format = "JPEG"
    im.save(quality=90)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    objs = bs.import_raw("leo_rigged.glb")
    arm = next(o for o in objs if o.type == "ARMATURE")
    body = next(o for o in objs if o.type == "MESH")
    for o in objs:
        if o not in (arm, body):
            bpy.data.objects.remove(o, do_unlink=True)
    rig = la.Rig(arm)
    old = la.snapshot(rig)
    raw = {}
    for act in list(bpy.data.actions):
        key = next((v for k, v in RAW.items() if act.name == k or (" " in k and act.name.startswith(k))), None)
        if key is None:
            continue
        n = int(round(act.frame_range[1]))
        last = min(n, {"idle": 150, "sit_hurt": 130}.get(key, n))
        raw[key] = [rig.sample(act, f * act.frame_range[1] / n) for f in range(last + 1)]
    print("raw clips", {k: len(v) for k, v in raw.items()})
    bpy.context.scene.render.fps = FPS
    arm.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()

    c = (old.head("L_Foot") + old.head("R_Foot") + old.head("L_ToeBase") + old.head("R_ToeBase")) / 4
    zmin = min(v.co.z for v in body.data.vertices)
    T = Matrix.Scale(SCALE, 4) @ Matrix.Rotation(D(-90), 4, "Z") @ Matrix.Translation(V(-c.x, -c.y, -zmin))
    la.transform_rig(arm, [body], T)
    rig.refresh()
    clips = {k: la.convert_samples(old, rig, T, v) for k, v in raw.items()}
    eye = (rig.head("L_Eye") + rig.head("R_Eye")) / 2
    coat = lib_coat.Coat(arm, body, rig)
    hand_x = rig.head("L_Hand").x

    def keep(p):
        if abs(p.x - eye.x) < 0.13 and eye.z - 0.13 < p.z < eye.z + 0.10 and p.y < eye.y + 0.07:
            return 0.93                 # face
        if p.z > eye.z - 0.10:
            return 0.62                 # hair
        if abs(p.x) > 1.02 * hand_x and p.z > 0.9:
            return 0.55                 # fingers
        return 0.16
    tris = bs.decimate(body, 14000 if QUICK else TRIS, keep)
    bs.save_textures(body, "leo", {"basecolor": 2048, "rm": 1024, "normal": 2048}, "M_leo")
    cloth(body)
    for a in list(body.data.color_attributes):
        body.data.color_attributes.remove(a)
    body.name = body.data.name = "leo_body"
    arm.name = arm.data.name = "leo_rig"
    print("leo tris", tris, "height", round(max(v.co.z for v in body.data.vertices), 3))
    sword, marks = build_sword()
    S = bs.Selena(rig, {})
    S.flat, ankle = {}, {}
    for s in "LR":
        toe = rig.head(s + "_ToeBase") - rig.head(s + "_Foot")
        S.flat[s] = Rz(-math.degrees(math.atan2(toe.x, -toe.y)))
        ankle[s] = rig.head(s + "_Foot").z - 0.004
    hz = rig.fk(clips["idle"][0])["Hip"].translation.z

    # ---------------------------------------------------------- pose helpers
    def shift(p, off):
        q = dict(p)
        par = rig.fk(p)["BoneRoot"].to_3x3()
        m = (par @ rig.rel["Hip"].to_3x3()).inverted() @ off
        b = q["Hip"].copy()
        b.translation = b.translation + m
        q["Hip"] = b
        return q

    def center(p, y=0.0):
        h = rig.fk(p)["Hip"].translation
        return shift(p, V(-h.x, y - h.y, 0))

    def in_place(poses):
        """Loop of a walk or run without its constant speed, and that speed."""
        P = [rig.fk(p)["Hip"].translation for p in poses]
        n = len(poses) - 1
        d = P[-1] - P[0]
        mean = sum(((P[i] - d * i / n) for i in range(n)), V(0, 0, 0)) / n
        out = [shift(p, V(-d.x * i / n - mean.x, -d.y * i / n - mean.y, 0)) for i, p in enumerate(poses)]
        return out[:-1], -d.y / n * 24

    def resample(poses, seconds, loop=False):
        """24 fps list -> 48 fps list that lasts `seconds`."""
        src = poses + [poses[0]] if loop else poses
        out = la.retime(rig, src, int(round(seconds * FPS)) + 1)
        return out[:-1] if loop else out

    def torso(p, M, waist, chest, neck, hd):
        def q(t):
            return Rz(t[0]) @ Rx(t[1]) @ Ry(t[2])
        for b, t, nxt in (("Waist", waist, "Spine01"), ("Spine01", [(a + b) / 2 for a, b in zip(waist, chest)], "Spine02"),
                          ("Spine02", chest, "NeckTwist01"),
                          ("NeckTwist01", [a * .6 + b * .4 for a, b in zip(chest, hd)], "NeckTwist02"),
                          ("NeckTwist02", neck, "Head")):
            rig.set_world_rot(p, M, b, q(t))
            rig.refk(p, M, nxt)
        rig.set_world_rot(p, M, "Head", q(hd))
        rig.refk(p, M, "Spine02")

    def shoulders(p, M, rf=0.0, lf=0.0, up=0.0):
        for s, k in (("R", rf), ("L", lf)):
            sg = S.side(s)
            r3 = rig.R[s + "_Clavicle"].to_3x3()
            p[s + "_Clavicle"] = (r3.inverted() @ (Rz(-sg * k) @ Ry(-sg * up)) @ r3).to_4x4()
            rig.refk(p, M, s + "_Clavicle")

    def grip(p, M, W, pole):
        """Right fist around the grip: knuckles to the leading edge, the blade leans a little forward in the fist."""
        r = W.to_3x3()
        b, e = -r.col[1], r.col[2]
        f = e * math.cos(D(24)) + b * math.sin(D(24))
        miss = S.hand_to(p, M, "R", W.translation, f, b.cross(e), pole)
        S.curl(p, "R", 1.0, 0.95)
        rig.refk(p, M, "R_Hand")
        return miss

    def grip_left(p, M, W, w):
        """Second hand under the first one, mixed in with weight w."""
        r = W.to_3x3()
        b, e = -r.col[1], r.col[2]
        q, N = dict(p), dict(M)
        f = e * math.cos(D(10)) + b * math.sin(D(10))
        S.hand_to(q, N, "L", W @ V(0, 0.095, 0), f, e.cross(b), V(.8, .3, -.5))
        S.curl(q, "L", 1.0, 0.95)
        for x in ["L_Clavicle"] + rig.children("L_Clavicle"):
            if x in q:
                p[x] = la.mix_pose({x: p.get(x, la.I4)}, {x: q[x]}, w)[x]
        rig.refk(p, M, "L_Clavicle")

    def left_hand(p, M, at, f, palm, curl):
        ml = S.hand_to(p, M, "L", at, f, palm, V(.8, .4, -.6))
        S.curl(p, "L", curl, .5 * curl)
        rig.refk(p, M, "L_Hand")
        return ml

    def stance(hip, L, R, root):
        p = {}
        M = rig.fk(p)
        m = (Rz(hip[3]) @ rig.R["Hip"].to_3x3()).to_4x4()
        m.translation = V(hip[0], hip[1], hz + hip[2])
        rig.set_matrix(p, M, "Hip", m, keep_loc=False)
        rig.refk(p, M, "Hip")
        for s, ft in (("L", L), ("R", R)):
            x, y, yaw, lift, pitch = ft
            S.foot_to(p, M, s, V(x, y - root, ankle[s] + lift), yaw, pitch)
        return p, M

    miss_r, miss_l = {}, {}

    def key_pose(k, tag=""):
        """k: dict of parameters as in GUARD (feet with lift and pitch)."""
        p, M = stance(k["hip"], k["L"], k["R"], k["root"])
        torso(p, M, *k["T"])
        shoulders(p, M, *k["sh"])
        W = sword_matrix(V(*k["g"]), V(*k["b"]), V(*k["e"]))
        miss = grip(p, M, W, V(*k["pole"]))
        ml = left_hand(p, M, V(*k["lh"]), V(*k["lf"]), V(*k["lp"]), k["lc"])
        if k["two"] > 0:
            grip_left(p, M, W, k["two"])
        if tag:
            miss_r[tag] = max(miss_r.get(tag, 0), miss)
            miss_l[tag] = max(miss_l.get(tag, 0), ml * (1 - k["two"]))
        return p

    def track(keys):
        """Keys -> function of time giving the parameters of key_pose."""
        full, cur = [], dict(GUARD)
        for k in keys:
            cur = dict(cur)
            cur.update(k)
            full.append(cur)
        ts = [k["t"] for k in full]
        qs = []
        for k in full:
            q = sword_matrix(V(0, 0, 0), V(*k["b"]), V(*k["e"])).to_quaternion()
            if qs and qs[-1].dot(q) < 0:
                q = -q
            qs.append(q)

        def foot(s, t):
            v = pchip(ts, [k[s][:3] for k in full], t)
            lift = pitch = 0.0
            for i in range(len(ts) - 1):
                if ts[i] <= t <= ts[i + 1]:
                    if full[i][s] != full[i + 1][s]:
                        j0, j1 = i, i + 1                      # a step may run over several keys
                        while j0 > 0 and full[j0][s] != full[j0 - 1][s]:
                            j0 -= 1
                        while j1 < len(ts) - 1 and full[j1][s] != full[j1 + 1][s]:
                            j1 += 1
                        dist = abs(full[j1][s][1] - full[j0][s][1])
                        w = min(1, abs(v[1] - full[j0][s][1]) / max(dist, 1e-6))
                        lift = min(.10, .28 * dist) * math.sin(math.pi * w)
                        pitch = min(28, 60 * dist) * math.sin(math.pi * w) * (1 - w)
                    break
            return v + [lift, pitch]

        def at(t):
            k = {n: pchip(ts, [x[n] for x in full], t) for n in ("hip", "sh", "lh", "lf", "lp", "g", "pole")}
            k["T"] = [pchip(ts, [x["T"][i] for x in full], t) for i in range(4)]
            for n in ("root", "lc", "two"):
                k[n] = pchip(ts, [[x[n]] for x in full], t)[0]
            q = Quaternion(pchip(ts, [list(x) for x in qs], t)).normalized().to_matrix()
            k["b"], k["e"] = -q.col[1], q.col[2]
            k["L"], k["R"] = foot("L", t), foot("R", t)
            return k
        return at, ts[-1]

    make, moves = {}, {}

    def put(name, poses, loop, wind=(0, 0, 0)):
        make[name] = (poses, loop, wind)

    def relax(p, k=0.35):
        for s in "LR":
            S.curl(p, s, k, 0.4)
        return p

    # ---------------------------------------------------------- plain clips
    idle = clips["idle"]
    nb = 24
    seq = idle[nb:]
    seq = seq[:-nb] + [la.mix_pose(seq[len(seq) - nb + i], idle[i], smooth(i / nb)) for i in range(nb)]
    put("idle", resample([relax(p) for p in seq], len(seq) / 24, True), True)
    w, vw = in_place(clips["walk"])
    r, vr = in_place(clips["run"])
    put("walk", resample([relax(p) for p in w], len(w) / 24, True), True, (0, vw, 0))
    put("run", resample([relax(p, .8) for p in r], len(r) / 24, True), True, (0, vr * .75, 0))
    for k, cl in (("cast", .3), ("joy", .35), ("sit_hurt", .35), ("death", .35), ("drink", .6), ("throw", .5), ("wave", .15)):
        q = [relax(p, cl) for p in clips[k]]
        if k in ("drink", "throw", "wave"):                    # these start in the middle of the gesture
            i0 = make["idle"][0][0]
            q = [la.mix_pose(i0, x, smooth(i / 7)) for i, x in enumerate(q)]
            q = q[:-8] + [la.mix_pose(x, i0, smooth((i + 1) / 8)) for i, x in enumerate(q[-8:])]
        rate = {"drink": 1.6, "throw": 1.3, "wave": 1.2}.get(k, 1.0)
        put(k, resample(q, (len(q) - 1) / 24 / rate), False)

    jd = clips["jump_down"]                                     # cut like Selena's: take-off, air loop, landing
    soles, hip = [], []
    for p in jd:
        M = rig.fk(p)
        hip.append(M["Hip"].translation.copy())
        soles.append(min((rig.delta(M, s + "_" + b) @ rig.head(s + "_" + b)).z - rig.head(s + "_" + b).z
                         for s in "LR" for b in ("ToeBase", "Foot")))
    base, n = min(soles[-10:]), len(jd)

    def local(i):
        return relax(shift(jd[i], V(-hip[i].x, -hip[i].y, -(soles[i] - base))), .5)
    top = max(range(n), key=lambda i: hip[i].z)
    land = next(i for i in range(top, n) if soles[i] - base < .03)
    crouch = min(range(10, top), key=lambda i: hip[i].z)
    air = [local(i) for i in range(top, land)]
    a0, a1 = air[len(air) // 3], air[min(len(air) - 1, len(air) * 2 // 3)]
    jump = [local(i) for i in range(crouch - 1, top + 1)]
    fall = [la.mix_pose(a0, a1, .68 - .14 * math.cos(2 * math.pi * i / 24)) for i in range(24)]
    down = [la.mix_pose(fall[0], local(land), smooth(i / 3)) for i in range(3)] + [local(i) for i in range(land, n)]
    print("jump_down", n, "crouch", crouch, "top", top, "land", land)
    put("jump", resample(jump, (len(jump) - 1) / 24), False, (0, 1.0, -2.5))
    put("fall", resample(fall, 1.0, True), True, (0, 1.0, 4.0))
    put("jump_down", resample(down, (len(down) - 1) / 24), False)

    # ---------------------------------------------------------- with the sword
    def breathing(base_k, seconds, amp=1.0):
        out = []
        n = int(seconds * FPS)
        for i in range(n):
            a = math.sin(2 * math.pi * i / n) * amp
            b = math.sin(2 * math.pi * i / n - .9) * amp
            k = dict(base_k)
            k["L"], k["R"] = list(k["L"][:3]) + [0, 0], list(k["R"][:3]) + [0, 0]
            t = [list(x) for x in k["T"]]
            t[1][1] += .9 * a
            t[0][0] += 1.2 * b
            k["T"] = t
            k["hip"] = (k["hip"][0], k["hip"][1], k["hip"][2] + .006 * a, k["hip"][3])
            k["g"] = (k["g"][0], k["g"][1] - .006 * b, k["g"][2] + .010 * b)
            k["b"] = (k["b"][0] + .03 * b, k["b"][1], k["b"][2] + .02 * a)
            k["lh"] = (k["lh"][0], k["lh"][1], k["lh"][2] + .010 * a)
            out.append(key_pose(k))
        return out
    put("idle_sword", breathing(GUARD, 2.6), True)
    put("block", breathing(BLOCK, 1.6, .6), True)
    g0 = make["idle_sword"][0][0]
    M = rig.fk(key_pose(dict(GUARD, L=(*GUARD["L"], 0, 0), R=(*GUARD["R"], 0, 0))))
    SOCK = M["R_Hand"].inverted() @ sword_matrix(V(*GUARD["g"]), V(*GUARD["b"]), V(*GUARD["e"]))
    legs_only = [b for b in rig.order if b != "Waist" and b not in set(rig.children("Waist"))]

    def upper(p, k, sway=0.0):
        """Legs of a captured pose + chest and arms of key parameters k, which move with the hip."""
        q = {b: p[b] for b in legs_only if b in p}
        M = rig.fk(q)
        off = M["Hip"].translation - V(0, 0, hz + k["hip"][2])
        torso(q, M, *[(t[0] + sway * f, t[1], t[2]) for t, f in zip(k["T"], (.6, 1, .5, .1))])
        shoulders(q, M, *k["sh"])
        turn = Rz(sway * .8)
        grip(q, M, sword_matrix(turn @ V(*k["g"]) + off, turn @ V(*k["b"]), turn @ V(*k["e"])), V(*k["pole"]))
        left_hand(q, M, turn @ V(*k["lh"]) + off, turn @ V(*k["lf"]), turn @ V(*k["lp"]), k["lc"])
        return q

    def sway_of(poses, k):
        Y = []
        for p in poses:
            d = rig.delta(rig.fk(p), "Spine02").to_3x3() @ V(0, -1, 0)
            Y.append(math.degrees(math.atan2(d.x, -d.y)))
        m = sum(Y) / len(Y)
        return [(y - m) * k for y in Y]
    walk, run = make["walk"][0], make["run"][0]
    put("walk_sword", [upper(p, lm.CARRY, s) for p, s in zip(walk, sway_of(walk, .5))], True, (0, vw, 0))
    put("block_walk", [upper(p, dict(BLOCK, hip=(0, 0, 0, 0)), s) for p, s in zip(walk, sway_of(walk, .2))], True, (0, vw, 0))

    def armed(p, gp, b, e, pole=(-.6, .8, -.3), yaw_only=True):
        """A captured pose whose right hand carries the sword: gp = grip in the rest space of the chest."""
        q = dict(p)
        M = rig.fk(q)
        d = rig.delta(M, "Spine02")
        rot = d.to_3x3()
        if yaw_only:
            f = rot @ V(0, -1, 0)
            rot = Rz(math.degrees(math.atan2(f.x, -f.y)))
        grip(q, M, sword_matrix(d @ V(*gp), rot @ V(*b), rot @ V(*e)), rot @ V(*pole))
        return q
    out = []
    for i, p in enumerate(run):                                # the sword trails behind his right side
        u = math.sin(2 * math.pi * i / len(run))
        out.append(armed(p, (-.36, .13 + .04 * u, 1.02 + .02 * u), (-.30, .88, -.22 + .05 * u), (-.10, -.25, -.95)))
    put("run_sword", out, True, (0, vr * .75, 0))
    for k in ("jump", "fall", "jump_down"):
        q = [armed(p, (-.42, .02, 1.10), (-.45, .75, .30), (-.1, -.4, .9)) for p in make[k][0]]
        if k == "jump_down":
            m = len(q)
            q = [la.mix_pose(x, g0, smooth((i - m * .55) / (m * .45))) for i, x in enumerate(q)]
        put(k + "_sword", q, make[k][1], make[k][2])

    # hurt: a part of the captured hit, from and to the pose he stands in
    hit = resample(clips["stagger"], (len(clips["stagger"]) - 1) / 24 / 1.25)
    for nm, st in (("hurt", make["idle"][0][0]), ("hurt_sword", g0)):
        out = []
        for i in range(27):
            u = i / 26
            w = smooth(u / .16) * smooth((1 - u) / .5)
            x = center(relax(dict(hit[min(len(hit) - 1, 8 + i)]), .6), .05)
            if nm == "hurt_sword":
                x = armed(x, (-.36, -.18, 1.06), (.05, -.50, .60), (0, -.7, -.6))
            out.append(la.mix_pose(st, x, .85 * w))
        put(nm, out, False)
    # stagger: his guard is broken, 1.1 s
    out = []
    m = int(1.1 * FPS)
    for i in range(m + 1):
        u = i / m
        w = smooth(u / .08) * smooth((1 - u) / .35)
        x = center(relax(dict(hit[min(len(hit) - 1, int(4 + i * .9))]), .5), .08 * w)
        out.append(la.mix_pose(g0, armed(x, (-.50, .02, .98), (-.55, -.10, -.60), (-.3, -.8, .3)), w))
    put("stagger", out, False)

    # ---------------------------------------------------------- dodge: the captured roll, 0.62 s
    a, b2 = 4, 41
    ry = [rig.fk(p)["Hip"].translation.y for p in clips["roll"]]
    seg = resample([center(relax(p, .6)) for p in clips["roll"][a:b2 + 1]], .62)
    out = []
    for i, p in enumerate(seg):                                # the blade points to his side, so it never digs into the ground
        u = i / (len(seg) - 1)
        q = armed(p, (-.40, -.16, 1.14), (-.92, .10, .12), (0, -1, 0), (-.6, .6, -.4), yaw_only=False)
        out.append(la.mix_pose(g0, q, smooth(u / .12) * smooth((1 - u) / .22)))
    put("dodge", out, False, lambda t: (0, 4.0 if t < .45 else 1.0, 0))
    print("roll travels", round(ry[a] - ry[b2], 2), "m")

    # ---------------------------------------------------------- lunge: captured legs, the sword points at the enemy
    ln = clips["lunge"]
    LEN = .92
    seg = resample([center(relax(p, .4)) for p in ln], LEN)
    M_l = [rig.fk(p) for p in seg]
    far = min(range(len(seg)), key=lambda i: M_l[i]["R_Hand"].translation.y)
    print("lunge: the captured hand is furthest at", round(far / FPS, 3), "s")
    tw = [[(-46, 8, 0), (-60, 10, 0), (-20, 10, 0), (0, 6, 0)], [(14, 22, 0), (30, 30, 0), (10, 16, 0), (0, 6, 0)], GUARD["T"]]
    out = []
    for i, p in enumerate(seg):
        t = i / FPS
        q, M = dict(p), dict(M_l[i])
        w, st, bk = smooth(t / .10), smooth((t - .10) / .12), smooth((t - .50) / .25)

        def mix(x0, x1, x2):                                    # wind-up, thrust, back to the guard
            return V(*x0).lerp(V(*x1), st).lerp(V(*x2), bk)
        torso(q, M, *[mix(*x) for x in zip(*tw)])
        shoulders(q, M, -10 + 38 * st * (1 - bk), 10, 0)
        drop = V(0, 0, M["Hip"].translation.z - hz + .02)
        gp = mix((-.34, .06, 1.12), (-.10, -.78, 1.26), GUARD["g"]) + drop
        ms = grip(q, M, sword_matrix(gp, mix((.06, -.97, .10), (.06, -.97, .10), GUARD["b"]), mix((-.75, 0, -.65), (-.75, 0, -.65), GUARD["e"])),
                  V(-.7, .4, -.6))
        left_hand(q, M, mix((.24, -.44, 1.30), (.42, .30, 1.24), GUARD["lh"]) + drop, mix((-.3, -.7, .5), (.4, .7, .3), GUARD["lf"]),
                  mix((-.7, -.4, -.4), (-.4, .4, -.8), GUARD["lp"]), .4)
        q = la.mix_pose(make["run_sword"][0][0], q, w)
        miss_r["lunge"] = max(miss_r.get("lunge", 0), ms if st > .5 and bk < .1 else 0)
        out.append(la.mix_pose(q, g0, smooth((t - .62) / (LEN - .62))))
    put("lunge", out, False, lambda t: (0, 6.0 if t < .35 else 1.0, 0))
    moves["lunge"] = [2.6 * min(1.0, t / .42) ** 1.0 * (2 - min(1.0, t / .42)) for t in [i / FPS for i in range(len(out))]]

    # ---------------------------------------------------------- the authored attacks
    for nm, keys in lm.attacks().items():
        at, dur = track(keys)
        nf = int(round(dur * FPS))
        ks = [at(i / FPS) for i in range(nf + 1)]
        moves[nm] = [-k["root"] for k in ks]
        v = [(moves[nm][min(i + 2, nf)] - moves[nm][max(i - 2, 0)]) * FPS / 4 for i in range(nf + 1)]
        put(nm, [key_pose(k, nm) for k in ks], False, (lambda vv: lambda t: (0, vv[min(int(t * FPS), len(vv) - 1)], 0))(v))
    print("hands out of reach (m)", {k: (round(v, 3), round(miss_l.get(k, 0), 3)) for k, v in miss_r.items()})

    # ---------------------------------------------------------- coat and bake
    order = ["idle", "walk", "run", "idle_sword", "walk_sword", "run_sword", "slash_1", "slash_2", "slash_3", "heavy", "lunge",
             "block", "block_walk", "block_hit", "parry", "stagger", "dodge", "jump", "fall", "jump_down", "jump_sword",
             "fall_sword", "jump_down_sword", "hurt", "hurt_sword", "death", "cast", "joy", "sit_hurt", "drink", "throw", "wave"]
    if ONLY:
        order = [k for k in order if k in ONLY]
    acts, info = [], {}
    for k in order:
        poses, loop, wind = make[k]
        poses = coat.bake(poses, FPS, loop, wind, 4 if len(poses) < 150 else 2)
        make[k] = (poses, loop, wind)
        acts.append(rig.bake(k, poses, loop))
        info[k] = {"length": round((len(poses) - (0 if loop else 1)) / FPS, 3), "loop": loop}
    sole = {s + b: (s + "_" + b, rig.head(s + "_" + b)) for s in "LR" for b in ("Foot", "ToeBase")}
    for k, v in (("walk", vw), ("run", vr), ("walk_sword", vw), ("run_sword", vr), ("block_walk", vw)):
        if k in info:
            info[k]["speed"] = round(v, 2)
            info[k]["foot_slide_m"] = round(la.slide(rig, make[k][0], sole, v), 3)
            print("slide", k, info[k])

    # ---------------------------------------------------------- what the game reads
    def C(v):
        return [round(v.x, 3), round(v.z, 3), round(-v.y, 3)]
    fight = {}
    SUB = 2                                                    # 96 samples of the blade per second
    for k in TIMING:
        if k not in info:
            continue
        poses = make[k][0]
        base_, tip_, piv = [], [], []
        for i in range((len(poses) - 1) * SUB + 1):
            j = min(i // SUB, len(poses) - 2)
            M = rig.fk(la.mix_pose(poses[j], poses[j + 1], i / SUB - j))
            W = M["R_Hand"] @ SOCK
            base_.append(C(W @ marks["MARK_blade_base"]))
            tip_.append(C(W @ marks["MARK_blade_tip"]))
            piv.append(C(M["Waist"].translation))
        fight[k] = dict(TIMING[k], length=info[k]["length"], rate=FPS * SUB, base=base_, tip=tip_, waist=piv,
                        move=[round(x, 3) for x in moves[k]], move_rate=FPS)
    for k in ("block_hit", "parry"):
        if k in info:
            fight[k] = {"length": info[k]["length"], "move": [round(x, 3) for x in moves[k]], "move_rate": FPS}

    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()

    def socket(name, bone, m):
        e = bpy.data.objects.new(name, None)
        e.empty_display_size = .08
        bpy.context.scene.collection.objects.link(e)
        e.parent = arm
        e.parent_type = "BONE"
        e.parent_bone = bone
        bpy.context.view_layer.update()
        e.matrix_world = arm.matrix_world @ rig.R[bone] @ m
        bpy.context.view_layer.update()
        return e
    hand = socket("SOCKET_hand", "R_Hand", SOCK)
    # back: hilt over the right shoulder, tip at the left hip, flat on the coat
    Wb = sword_matrix(V(-.235, .215, 1.60), V(.60, .03, -.80), V(.80, .0, .60))
    back = socket("SOCKET_back", "Spine02", rig.Ri["Spine02"] @ Wb)
    shield = socket("SOCKET_shield", "L_Hand", rig.Ri["L_Hand"] @ Matrix.Translation(S.hand["L"][2] + S.hand["L"][1] * .06))
    sword.parent = hand
    sword.matrix_parent_inverse = Matrix.Identity(4)
    sword.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    rig.nla(acts)
    data = {"_note": "written by blender/scripts/build_leo.py. Positions are Godot local coordinates (metres), times seconds.",
            "height_crown": 1.80, "height": round(max(v.co.z for v in body.data.vertices), 3), "tris": tris,
            "eye_height": round(eye.z, 3), "capsule": {"radius": .34, "height": 1.84}, "clips": info, "fight": fight,
            "upper_body_bones": ["Waist"] + rig.children("Waist"), "sword": {k: C(v) for k, v in marks.items()},
            "sockets": {e.name: {"bone": e.parent_bone} for e in (hand, back, shield)}}
    if not QUICK and not ONLY:
        os.makedirs(OUT, exist_ok=True)
        la.export_gltf(os.path.join(OUT, "leo.gltf"), arm)
        with open(os.path.join(OUT, "leo.json"), "w", newline="\n") as f:
            json.dump(data, f, separators=(",", ":"))
        sword.parent = None
        sword.matrix_world = Matrix.Identity(4)
        bpy.ops.object.select_all(action="DESELECT")
        for o in [sword] + list(sword.children):
            o.select_set(True)
        bpy.context.view_layer.objects.active = sword
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "sword.gltf"), export_format="GLTF_SEPARATE", use_selection=True,
                                  export_animations=False, export_keep_originals=True, export_yup=True)
        sword.parent = hand
        sword.matrix_basis = Matrix.Identity(4)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(bs.ROOT, "blender", "leo_reskin.blend"), compress=True)
    print("DONE leo")


if __name__ == "__main__":
    main()
