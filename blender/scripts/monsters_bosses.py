"""The First Shooter and the darkness of the finale, and the three phases of all four bosses (PHASES -> bosses.json).

A phase: `hits` = hits into an open weak spot until the next one, `weak` = indices into weak_spots, `open` = when a hit counts
("clip" = only in weak_open of the running clip, "always"), `needs` = what has to happen first, `shell` = indices of the plates (SHELL_n) to break,
`attacks` = clip, kind (melee, ring, bolt, beam, rain, summon, wall, grab), wind-up before the hit (s), reach and size (m), damage."""
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

import build_selena as bs
import lib_anim as la
import lib_monster as lm
from lib_anim import smooth
from lib_beast import K

V = Vector
D = math.radians
sin, cos, pi = math.sin, math.cos, math.pi


def atk(clip, kind, windup, reach, damage, **k):
    return dict(clip=clip, kind=kind, windup=windup, reach_m=reach, damage=damage, **k)


PHASES = {
    "leshy": dict(name_ru="Леший", name_en="The Leshy", level=2, tests=["fire", "crust"], reward="moon_shard", phases=[
        dict(name="bark", hits=4, weak=[0], open="clip", shell=[0, 1, 2], needs="crust", pause=[1.6, 2.6], speed="walk",
             attacks=[atk("swipe", "melee", 1.0, 3.6, 34, arc=140), atk("slam", "ring", 1.06, 3.0, 40, ring_m=7, ring_speed=7)]),
        dict(name="roots", hits=4, weak=[1, 0], open="clip", shell=[3], needs="fire", pause=[1.4, 2.2], speed="walk", enter="roar",
             attacks=[atk("roots", "wall", 1.44, 14, 24, count=5, life=9, burn="fire"), atk("stomp", "ring", 1.09, 2.5, 34, ring_m=9, ring_speed=8),
                      atk("swipe", "melee", 1.0, 3.6, 34, arc=140)]),
        dict(name="heart", hits=4, weak=[0, 2], open="always", shell=[], needs="", pause=[.8, 1.5], speed="run", enter="stagger",
             attacks=[atk("slam", "ring", 1.06, 3.0, 40, ring_m=9, ring_speed=9), atk("swipe", "melee", 1.0, 3.6, 34, arc=140, twice=True),
                      atk("roar", "summon", 1.2, 0, 0, who="lynx", count=2, once=True)])]),
    "mire": dict(name_ru="Топь-мать", name_en="Mother Mire", level=3, tests=["pierce", "movement"], reward="moon_shard", in_water=True, phases=[
        dict(name="face", hits=4, weak=[0], open="clip", shell=[], needs="", pause=[1.6, 2.6], speed="walk",
             attacks=[atk("slam", "ring", 1.06, 4.0, 36, ring_m=8, ring_speed=6), atk("spit", "bolt", .75, 24, 18, count=3, speed_mps=11, puddle_s=6)]),
        dict(name="belly", hits=4, weak=[1], open="always", shell=[0], needs="pierce", pause=[1.2, 2.0], speed="walk", enter="dive",
             attacks=[atk("rise", "ring", .30, 3.5, 34, ring_m=5, ring_speed=7, under_hero=True, sign_s=1.6), atk("wave", "wall", 1.44, 26, 28, width=9, speed_mps=8, gaps=2),
                      atk("spit", "bolt", .75, 24, 18, count=3, speed_mps=12, puddle_s=6)]),
        dict(name="flood", hits=4, weak=[2, 0], open="clip", shell=[], needs="", pause=[.9, 1.5], speed="walk", enter="roar",
             attacks=[atk("rise", "ring", .30, 3.5, 34, ring_m=6, ring_speed=8, under_hero=True, sign_s=1.2), atk("swipe", "melee", 1.0, 4.6, 34, arc=160),
                      atk("wave", "wall", 1.44, 26, 28, width=12, speed_mps=10, gaps=1), atk("roar", "summon", 1.2, 0, 0, who="drowned", count=2, once=True)])]),
    "shooter": dict(name_ru="Первый стрелок", name_en="The First Shooter", level=4, tests=["cover", "precision"], reward="mother_key", phases=[
        dict(name="duel", hits=4, weak=[0], open="clip", shell=[], needs="", pause=[1.2, 2.0], speed="walk",
             attacks=[atk("aim", "beam", 1.6, 60, 45, then="shoot", cover=True, laser=True), atk("reload", "none", 0, 0, 0)]),
        dict(name="shadows", hits=4, weak=[0, 1], open="clip", shell=[], needs="", pause=[1.0, 1.6], speed="run", enter="vanish",
             attacks=[atk("aim", "beam", 1.2, 60, 45, then="shoot", cover=True, laser=True, decoys=2), atk("vanish", "blink", .7, 20, 0),
                      atk("summon", "summon", 1.3, 0, 0, who="shade", count=2, once=True), atk("reload", "none", 0, 0, 0)]),
        dict(name="moonfall", hits=4, weak=[2], open="clip", shell=[], needs="", pause=[.8, 1.3], speed="run", enter="roar",
             attacks=[atk("aim_moon", "rain", 1.5, 40, 30, count=9, radius=1.8, sign_s=1.3), atk("aim", "beam", .95, 60, 45, then="shoot", cover=True, laser=True, breaks_cover=True),
                      atk("duck", "dodge", 0, 4, 0), atk("reload", "none", 0, 0, 0)])]),
    "darkness": dict(name_ru="Тьма", name_en="The Darkness", level=5, wake_m=2.5, tests=["everything"], reward="mother_awake", guards="mother", phases=[
        dict(name="arms", hits=4, weak=[0], open="clip", shell=[], needs="", pause=[1.4, 2.2], speed="walk",
             attacks=[atk("grasp", "melee", .95, 4.6, 26, arc=110), atk("slam", "ring", 1.1, 3.5, 30, ring_m=8, ring_speed=7)]),
        dict(name="face", hits=4, weak=[1, 0], open="clip", shell=[0], needs="crust", pause=[1.6, 2.4], speed="walk", enter="wail",
             attacks=[atk("wail", "beam", 1.1, 30, 24, sweep=70, cover=True), atk("call", "summon", 1.2, 0, 0, who="shade", count=2), atk("grasp", "melee", .95, 4.6, 26, arc=110)]),
        dict(name="heart", hits=5, weak=[2, 0, 1], open="always", shell=[], needs="light", pause=[.7, 1.2], speed="walk", enter="stagger",
             attacks=[atk("slam", "ring", 1.1, 3.5, 30, ring_m=10, ring_speed=9), atk("call", "rain", 1.2, 30, 20, count=8, radius=1.7, sign_s=1.2),
                      atk("wail", "beam", 1.1, 30, 24, sweep=110, cover=True), atk("grasp", "grab", .95, 4.6, 26, arc=110)])]),
}


# ------------------------------------------------------------------ the First Shooter
GUN_L = 1.50
GRIP = V((0, .245, .128))


def moongun():
    o = next(x for x in bs.import_raw("moongun.glb") if x.type == "MESH")
    o.data.transform(Matrix.Scale(GUN_L, 4) @ Matrix.Translation(-GRIP) @ o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
    bs.decimate(o, 3200)
    bs.save_textures(o, "moongun", {"basecolor": 1024, "rm": 512, "normal": 1024}, "M_moongun")
    for a in list(o.data.color_attributes):
        o.data.color_attributes.remove(a)
    o.name = o.data.name = "WEAPON_moongun"
    marks = {"MARK_muzzle": (V((0, -.5, .185)) - GRIP) * GUN_L, "MARK_hand_l": (V((0, -.10, .150)) - GRIP) * GUN_L}
    e = bpy.data.objects.new("MARK_muzzle", None)
    bpy.context.scene.collection.objects.link(e)
    e.parent = o
    e.location = marks["MARK_muzzle"]
    return o, marks


def shooter():
    import monsters_human as mh
    clips = {"idle": "idle", "walk": "walk", "run": "run", "hit": "hit_to_body_01", "cast": "cast_a_spell", "die": "A giant monster staggers",
             "summon": "A sorcerer bends", "roll": "A fighter quickly"}
    arm, mesh, rig, B, _, C = mh.begin("shooter", 2.05, clips, 30000)
    gun, marks = moongun()
    S = bs.Selena(rig, marks)
    R3 = mh.R3
    stand = B.anchor(C["idle"])
    s0 = stand[0]
    M0 = rig.fk(s0)
    ft = {s: M0[s + "_Foot"].translation.copy() for s in "LR"}
    fr = {s: rig.delta(M0, s + "_Foot").to_3x3() for s in "LR"}

    def body(p, yaw, step, sink, pitch=0.0, head=(0, 0, 0)):
        """Feet apart, the hips turned to the right, the torso against it."""
        q = B.edit(B.shift(p, V((0, 0, -sink))), {"Hip": (yaw, 0, 0), "Waist": (0, pitch * .3, 0), "Spine01": (0, pitch * .35, 0), "Spine02": (0, pitch * .35, 0)})
        M = rig.fk(q)
        for s, k in (("L", 1), ("R", -1)):
            y = -8 * k if s == "L" else yaw * 1.2
            rig.ik2(q, M, s + "_Thigh", s + "_Calf", s + "_Foot", ft[s] + V((.03 * k, -step * k, 0)), V((.25 * k, -1, .1)), R3(y, 0, 0) @ fr[s])
        return B.edit(q, {"NeckTwist01": (-yaw * .4 + head[0] * .4, head[1] * .4, head[2] * .4), "Head": (-yaw * .5 + head[0] * .6, head[1] * .6, head[2] * .6)})

    def armed(p, W, left=True, lpoint=None):
        q = dict(p)
        S.rifle(q, rig.fk(q), W, left, lpoint)
        return q
    sh = V((-.17, .02, rig.head("R_Upperarm").z))
    AIM = V((-.075, -.42, sh.z + .055))

    def aim(br=0.0, back=0.0, up=0.0, lead=0.0):
        """Butt in the shoulder; back = recoil in metres, up = barrel up in degrees."""
        k = up / 65
        p = body(s0, -34, .24, .06, 6 - 22 * k + br - 40 * back, (6, 10 - 36 * k, -13))
        W = bs.wmat(AIM + V((-.02 * k, .22 * k + back + lead, .10 * k + .004 * br)), 0, up + back * 60, 0)
        return armed(p, W)
    n = len(stand) - 1
    use = B.close(stand[:min(n, 130)])
    low = bs.wmat(V((-.20, -.20, sh.z - .47)), 38, -26, -8)             # across the body, the muzzle to its left and down
    Mr = rig.fk(use[0])
    base = rig.delta(Mr, "Spine02").inverted() @ low

    def carry(p, b=None):
        return armed(p, rig.delta(rig.fk(p), "Spine02") @ (b or base))
    idle = [carry(p) for p in use]
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    for k in ("walk", "run"):
        w, v = B.in_place(C[k])
        port = rig.delta(Mr, "Spine02").inverted() @ bs.wmat(V((-.20, -.30, sh.z - .42)), 48, 34, -8)      # running: the barrel up, across the chest
        w = [carry(p, port if k == "run" else base) for p in w]
        out[k] = (w, True, {"speed": round(v, 2), "foot_slide_m": round(B.slide(w, v), 3)})
    aiml = [aim(1.2 * sin(2 * pi * i / 60)) for i in range(60)]
    raise_ = [la.mix_pose(i0, aiml[0], smooth(i / 16)) for i in range(17)]
    out["raise"] = (raise_, False, {})
    out["aim"] = (aiml, True, {"weak_open": [0, 99]})
    out["shoot"] = ([aim(0, .13 * K(i / 20, (0, 0), (.1, 1), (.35, .45), (1, 0))) for i in range(21)], False, {"shot_time": .04, "weak_open": [0, .9]})
    # reload: the gun stands on its butt, the left hand brings a moon charge from the belt to the muzzle and rams it down
    n = 78
    rel = []
    lh = {"belt": V((.20, -.10, rig.head("Hip").z + .03))}
    for i in range(n + 1):
        t = i / n
        k = K(t, (0, 0), (.16, 1), (.84, 1), (1, 0))
        p = body(s0, -34 + 20 * k, .24 - .1 * k, .06 + .02 * k, 6 + 10 * k, (6 * (1 - k), 10 + 18 * k, -13 * (1 - k)))
        pos = AIM.lerp(V((-.13, -.36, sh.z - .50)), k)
        W = bs.wmat(pos, 14 * k, 58 * k, 0)
        q = armed(p, W)
        if k > .02:
            far = K(t, (.14, 0), (.24, 1), (.34, 1), (.44, 0), (.54, 1), (.62, 0), (.70, 1), (.76, 0), (.84, 0))
            q2 = dict(p)
            M2 = rig.fk(q2)
            S.rifle(q2, M2, W, False)
            r = W.to_3x3()
            a = W @ (marks["MARK_muzzle"] + V((0, .22, .03)))
            pt = a.lerp(lh["belt"] if t < .40 else a - r @ V((0, -.16, 0)), far)
            S.hand_to(q2, M2, "L", pt, (r @ V((-.6, -.3, .5))).normalized(), V((-.6, .5, -.2)), V((.8, .1, -.6)))
            S.curl(q2, "L", .7, .8)
            q = la.mix_pose(q, q2, K(t, (.05, 0), (.16, 1), (.80, 1), (.92, 0)))
        rel.append(q)
    out["reload"] = (rel, False, {"weak_open": [.45, 2.8]})
    n = 60
    mo = [aim(sin(6 * i / n), .10 * K(i / n, (.62, 0), (.65, 1), (.8, 0)), 65 * K(i / n, (0, 0), (.35, 1), (.8, 1), (1, 0))) for i in range(n + 1)]
    out["aim_moon"] = (mo, False, {"shot_time": round(.63 * n / la.FPS, 2), "weak_open": [.6, 2.1]})

    def one(ps):                                                       # the gun hangs in the right hand
        o = []
        for p in ps:
            q = dict(p)
            S.curl(q, "R", .95, .9, .55)
            S.curl(q, "L", .25, .2)
            o.append(q)
        return o
    ro = B.speed(B.anchor(C["roll"]), 1.5)
    out["duck"] = (B.ends(one(ro), i0, i0, 5, 8), False, {"move_m": 3.5})
    c = one(B.speed(B.anchor(C["cast"]), 1.6))
    out["vanish"] = (B.ends(c, i0, i0, 6, 8), False, {"fade": [.5, .8]})
    out["summon"] = (B.ends(one(B.anchor(C["summon"])), i0, i0, 8, 12), False, {"cast_time": round(.36 * len(C["summon"]) / la.FPS, 2), "weak_open": [.8, 2.4]})
    out["hurt"] = (B.speed(B.ends(one(B.anchor(C["hit"])), i0, i0, 4, 10), 1.5), False, {})
    st = []
    for i in range(54):                                                # on one knee, leaning on the gun
        w = 2 * pi * i / 36
        q = {k: v for k, v in s0.items()}
        q = B.edit(B.shift(q, V((0, .05, -.42))), {"Waist": (4 * sin(w), 14 + 2 * sin(2 * w), 3 * sin(w)), "Spine02": (0, 12, 0), "Head": (6 * sin(w), 12, 6 * sin(w))})
        M = rig.fk(q)
        rig.ik2(q, M, "L_Thigh", "L_Calf", "L_Foot", ft["L"] + V((.05, -.34, 0)), V((.2, -1, .3)), fr["L"])
        rig.ik2(q, M, "R_Thigh", "R_Calf", "R_Foot", ft["R"] + V((-.02, .42, .09)), V((-.1, -1, -.6)), R3(0, 60, 0) @ fr["R"])
        st.append(armed(q, bs.wmat(V((-.26, -.40, .52)), 0, 84, 0), False))
    out["stagger"] = (B.ends([B.ground(p, 0, .1, .8) for p in st], i0, i0, 9, 14), False, {"weak_open": [.3, 1.9]})
    ro = []
    for i in range(51):
        k = K(i / 50, (0, 0), (.3, 1), (.75, 1), (1, 0))
        q = B.edit(s0, {"Waist": (0, -10 * k, 0), "Spine02": (0, -14 * k, 0), "Head": (5 * k * sin(i), -20 * k, 0), "L_Upperarm": (30 * k, 0, -62 * k), "L_Forearm": (20 * k, 0, -30 * k)})
        ro.append(armed(q, bs.wmat(V((-.48, -.20, sh.z - .25 + .28 * k)), -20, 50, 0), False))
    out["roar"] = (B.ends(ro, i0, i0, 6, 9), False, {"weak_open": [.4, 1.7]})
    d = B.speed(B.anchor(C["die"][:84], .5), 1.25)
    out["death"] = (B.ends([B.ground(p, 0, .1, smooth(i / 20)) for i, p in enumerate(one(d))], i0, None, 5), False, {})
    spec = dict(weak=[dict(ray=((.03, -.3, .735), (0, 1, 0)), r=.15, bone="chest"), dict(ray=((0, 1.3, .73), (0, -1, 0)), r=.17, bone="chest"),
                      dict(ray=((0, -.3, .875), (0, 1, 0)), r=.12, bone="head")],
                eyes=[((-.020, -.3, .885), (0, 1, 0)), ((.020, -.3, .885), (0, 1, 0))], eye_r=.024,
                tex={"basecolor": 2048, "normal": 2048, "rm": 1024}, data=dict(boss=True, damage=45, **PHASES["shooter"]))
    rig2, conv = lm.condense(arm, mesh, rig, lm.biped_map(rig))
    cl = {k: (conv(ps), loop, ex) for k, (ps, loop, ex) in out.items()}
    want = rig.delta(rig.fk(use[0]), "Spine02") @ base
    mh.hold(arm, rig2, gun, rig2.fk(cl["idle"][0][0])["hand_r"].inverted() @ want)
    return lm.finish("shooter", arm, mesh, rig2, cl, spec, (gun,))


# ------------------------------------------------------------------ the darkness around the mother
def darkness():
    _, mesh, _, _ = lm.load("darkness.glb")
    H = 4.6
    lm.stand(None, mesh, None, H, (0, 0), {})
    bs.decimate(mesh, 30000, lambda p: .7 if p.z > .72 * H and abs(p.x) < .1 * H else (.55 if abs(p.x) > .28 * H else .3))
    P = np.array([v.co[:] for v in mesh.data.vertices])

    def at(x, z, r=.05):                                   # the depth comes from the mesh itself
        d = np.hypot(P[:, 0] - x * H, P[:, 2] - z * H)
        near = P[d < r * H]
        y = float(near[:, 1].mean()) if len(near) else 0.0
        return V((x * H, y, z * H))
    B = {"root": (V((0, 0, 0)), V((0, 0, .3)), None)}
    line = [("hips", .40), ("spine1", .50), ("spine2", .58), ("chest", .655), ("neck", .735), ("head", .79), (None, .90)]
    pts = [at(0, z, .07) for _, z in line]
    par = "root"
    for i, (n, _) in enumerate(line[:-1]):
        B[n] = (pts[i], pts[i + 1], par)
        par = n
    B["base"] = (at(0, .34, .08), at(0, .05, .06), "hips")
    B["smoke_l1"] = (at(.12, .20), at(.21, .30), "base")
    B["smoke_l2"] = (at(.21, .30), at(.24, .43), "smoke_l1")
    B["smoke_r1"] = (at(-.12, .20), at(-.18, .29), "base")
    B["smoke_r2"] = (at(-.18, .29), at(-.22, .41), "smoke_r1")
    ARMS = {"l1": [(.11, .70), (.24, .85), (.28, .92), (.33, .97)], "l2": [(.13, .69), (.29, .745), (.37, .79), (.455, .80)],
            "l3": [(.10, .62), (.235, .575), (.35, .555), (.42, .49)], "r1": [(-.12, .70), (-.27, .76), (-.335, .785), (-.44, .80)],
            "r2": [(-.11, .61), (-.26, .57), (-.335, .555), (-.41, .50)]}
    for a, q in ARMS.items():
        q = [at(x, z, .03) for x, z in q]
        for i, part in enumerate(("up", "low", "hand")):
            B["arm_%s_%s" % (a, part)] = (q[i], q[i + 1], "chest" if i == 0 else "arm_%s_%s" % (a, ("up", "low")[i - 1]))
    arm = lm.new_armature("darkness_rig", B)
    rad = {"hips": 2.6, "spine1": 2.6, "spine2": 2.6, "chest": 2.8, "neck": 1.6, "head": 2.4, "base": 4.0, "smoke_l1": 1.2, "smoke_l2": 1.2, "smoke_r1": 1.2, "smoke_r2": 1.2}
    names, W = lm.capsule_weights(P, {n: (h, t, rad.get(n, .8)) for n, (h, t, p) in B.items() if n != "root"}, 5.0)
    limb = np.array([n.startswith("arm_") for n in names])
    core = np.abs(P[:, 0]) < .085 * H                       # nothing of the body follows an arm, no arm follows the smoke
    W[np.ix_(core, limb)] *= .02
    smoke = np.array([n.startswith(("smoke", "base")) for n in names])
    W[np.ix_(P[:, 2] > .46 * H, smoke)] *= .01
    W[np.ix_((P[:, 2] < .45 * H) & (np.abs(P[:, 0]) < .27 * H), limb)] *= .001
    W[np.ix_(np.abs(P[:, 0]) > .30 * H, smoke)] *= .001
    crown = (P[:, 2] > .80 * H) & (np.abs(P[:, 0]) < .215 * H)
    W[np.ix_(crown, limb)] *= .01
    W /= W.sum(1, keepdims=True)
    W = lm.smooth_weights(mesh, W, 3, .5)
    lm.set_weights(mesh, names, W)
    lm.bind(mesh, arm)
    rig = la.Rig(arm)
    Bd = lm.Body.__new__(lm.Body)
    Bd.rig = rig

    def ed(p, r):
        return Bd.edit(p, r)
    AN = list(ARMS)
    SG = {a: 1 if a[0] == "l" else -1 for a in AN}

    def pose(w=0.0, up=0.0, body=None, arms=None, amp=1.0, fwd=0.0, side=0.0):
        """w = phase of the smoke; up/fwd/side = the whole body (m); body = extra rotations; arms = {arm: (yaw in, pitch, raise, bend)}."""
        q = {}
        M = rig.fk(q)
        m = rig.R["hips"].copy()
        m.translation = rig.head("hips") + V((side, -fwd, up + .10 * amp * sin(w)))
        rig.set_matrix(q, M, "hips", m, keep_loc=False)
        r = {"base": (6 * amp * sin(w * .5), 5 * amp * sin(w + 2), 4 * amp * sin(w)), "spine1": (3 * amp * sin(w), 2 * amp * sin(w + 1), 2 * amp * sin(w + .6)),
             "chest": (3 * amp * sin(w + .6), 2 * amp * sin(w + .4), 3 * amp * sin(w + 1.2)), "head": (6 * amp * sin(w + 1.6), 4 * amp * sin(w), 7 * amp * sin(w + 2.4)),
             "smoke_l1": (9 * amp * sin(w), 8 * amp * sin(w + 1), 9 * amp * sin(w + 2)), "smoke_l2": (12 * amp * sin(w - 1), 10 * amp * sin(w), 14 * amp * sin(w + 1)),
             "smoke_r1": (9 * amp * sin(w + 2), 8 * amp * sin(w + 3), 9 * amp * sin(w)), "smoke_r2": (12 * amp * sin(w + 1), 10 * amp * sin(w + 2), 14 * amp * sin(w - 1))}
        for b, v in (body or {}).items():
            r[b] = tuple(x + y for x, y in zip(r.get(b, (0, 0, 0)), v))
        for i, a in enumerate(AN):
            s = SG[a]
            yaw, pit, rai, bend = (arms or {}).get(a, (0, 0, 0, 0))
            f = 1.3 * i
            r["arm_%s_up" % a] = (-s * yaw + 5 * amp * sin(w + f), pit + 3 * amp * sin(w + f + 1), -s * rai + 5 * amp * sin(w + f + 2))
            r["arm_%s_low" % a] = (-s * bend + 6 * amp * sin(w + f - .8), 0, 6 * amp * sin(w + f + 1))
            r["arm_%s_hand" % a] = (-s * bend * .5 + 9 * amp * sin(w + f - 1.6), 0, 9 * amp * sin(w + f))
        return ed(q, {b: r[b] for b in rig.order if b in r})

    def all_(yaw, pit, rai, bend, **over):
        d = {a: (yaw, pit, rai, bend) for a in AN}
        d.update(over)
        return d

    def mixd(*keys):
        """keys: (t, arms dict) -> arms at time t"""
        return lambda t: {a: tuple(K(t, *[(k, v[a][i]) for k, v in keys]) for i in range(4)) for a in AN}
    zero = all_(0, 0, 0, 0)
    n = 96
    idle = [pose(4 * pi * i / n) for i in range(n)]                # the base turns once while w turns twice
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    n = 64
    out["walk"] = ([pose(4 * pi * i / n, 0, {"hips": (0, 9, 0), "base": (0, 16, 0), "head": (0, -8, 0)}, all_(22, 0, -6, 10)) for i in range(n)], True, {"speed": 1.6})

    def clip(n, f):
        return Bd.ends([f(i / n) for i in range(n + 1)], i0, i0, 5, 8)
    A = mixd((0, zero), (.30, all_(-30, 0, 26, -14)), (.42, all_(-36, 0, 30, -18)), (.52, all_(74, 0, -4, 26)), (.66, all_(80, 0, -6, 44)), (1, zero))
    out["grasp"] = (clip(48, lambda t: pose(9 * t, 0, {"spine1": (0, K(t, (0, 0), (.42, -16), (.54, 26), (.7, 22), (1, 0)), 0), "chest": (0, K(t, (0, 0), (.42, -10), (.54, 16), (1, 0)), 0)}, A(t), .7,
                                                fwd=K(t, (0, 0), (.42, -.4), (.54, .9), (.7, .8), (1, 0)))), False, {"hit_time": .95, "hit_window": [.88, 1.15], "weak_open": [.35, 1.5]})
    A2 = mixd((0, zero), (.30, all_(20, 0, 66, 10, l1=(10, 0, 30, 6))), (.44, all_(20, 0, 72, 14, l1=(10, 0, 34, 6))), (.54, all_(66, 20, -46, 4)), (.74, all_(64, 20, -48, 4)), (1, zero))
    out["slam"] = (clip(54, lambda t: pose(9 * t, K(t, (0, 0), (.44, .55), (.54, -.75), (.74, -.7), (1, 0)),
                                               {"spine1": (0, K(t, (0, 0), (.44, -14), (.54, 34), (.74, 32), (1, 0)), 0), "chest": (0, K(t, (0, 0), (.44, -12), (.54, 26), (.74, 24), (1, 0)), 0),
                                                "head": (0, K(t, (0, 0), (.44, 10), (.54, -40), (.74, -38), (1, 0)), 0)}, A2(t), .6)), False,
                   {"hit_time": 1.2, "hit_window": [1.1, 1.32], "weak_open": [1.3, 2.0]})
    A3 = mixd((0, zero), (.25, all_(-26, 0, -8, -24)), (.8, all_(-34, 0, 4, -28)), (1, zero))
    out["wail"] = (clip(72, lambda t: pose(16 * t, .25 * K(t, (0, 0), (.3, 1), (.8, 1), (1, 0)), {"spine1": (0, -12 * K(t, (0, 0), (.3, 1), (.8, 1), (1, 0)), 0), "chest": (0, -18 * K(t, (0, 0), (.3, 1), (.8, 1), (1, 0)), 0),
                                                "head": (3 * sin(60 * t), -14 * K(t, (0, 0), (.3, 1), (.8, 1), (1, 0)) + 2 * sin(77 * t), 3 * sin(49 * t))}, A3(t), .8)), False,
                   {"cast_time": 1.1, "weak_open": [.9, 2.5]})
    A4 = mixd((0, zero), (.3, all_(30, 0, -34, 20)), (.55, all_(14, 0, 56, 10, l1=(6, 0, 26, 4))), (.78, all_(14, 0, 60, 10, l1=(6, 0, 28, 4))), (1, zero))
    out["call"] = (clip(60, lambda t: pose(10 * t, K(t, (0, 0), (.3, -.35), (.55, .35), (.78, .35), (1, 0)), {"spine1": (0, K(t, (0, 0), (.3, 16), (.55, -10), (.78, -10), (1, 0)), 0),
                                                "head": (0, K(t, (0, 0), (.3, 10), (.55, -16), (.78, -16), (1, 0)), 0)}, A4(t), .8)), False, {"cast_time": 1.3, "weak_open": [1.2, 2.2]})
    out["hurt"] = (clip(18, lambda t: pose(4 * t, 0, {"spine1": (10 * K(t, (0, 0), (.25, 1), (1, 0)), -22 * K(t, (0, 0), (.25, 1), (1, 0)), 0), "head": (24 * K(t, (0, 0), (.25, 1), (1, 0)), -20 * K(t, (0, 0), (.25, 1), (1, 0)), 14 * K(t, (0, 0), (.25, 1), (1, 0)))},
                                               {a: tuple(v * K(t, (0, 0), (.3, 1), (1, 0)) for v in (50, 0, 20, 40)) for a in AN}, .7, fwd=-.35 * K(t, (0, 0), (.25, 1), (1, 0)))), False, {})
    A5 = mixd((0, zero), (.2, all_(6, 14, -50, -8)), (.8, all_(6, 14, -54, -8)), (1, zero))
    out["stagger"] = (clip(60, lambda t: pose(9 * t, -.45 * K(t, (0, 0), (.2, 1), (.8, 1), (1, 0)), {"spine1": (8 * sin(9 * t), -10 * K(t, (0, 0), (.2, 1), (.8, 1), (1, 0)), 8 * sin(7 * t)), "head": (12 * sin(8 * t), 12 * K(t, (0, 0), (.2, 1), (.8, 1), (1, 0)), 14 * sin(6 * t))}, A5(t), .7)),
                      False, {"weak_open": [.35, 2.2]})
    A6 = mixd((0, zero), (.25, all_(-30, 0, 34, -20)), (.6, all_(60, 0, 10, 60)), (1, all_(74, 20, -30, 84)))
    n = 80
    out["death"] = (Bd.ends([pose(12 * t, K(t, (0, 0), (.25, .6), (1, -2.4)), {"spine1": (14 * sin(16 * t) * (1 - t), K(t, (0, 0), (.25, -22), (1, 30)), 0), "chest": (0, K(t, (0, 0), (.25, -20), (1, 34)), 0),
                                                "head": (20 * sin(22 * t) * (1 - t), K(t, (0, 0), (.25, -26), (1, 26)), 0)}, A6(t), 1.4) for t in (i / n for i in range(n + 1))], i0, None, 5), False, {"dissolve": [.9, 3.3]})
    A7 = mixd((0, all_(70, 20, -30, 80)), (.35, all_(50, 0, 0, 60)), (.7, all_(-26, 0, 30, -16)), (1, zero))
    out["rise"] = (Bd.ends([pose(12 * t, K(t, (0, -4.4), (.7, .3), (1, 0)), {"spine1": (0, K(t, (0, 34), (.7, -14), (1, 0)), 0), "head": (0, K(t, (0, 30), (.7, -16), (1, 0)), 0)}, A7(t), 1.0) for t in (i / 70 for i in range(71))], None, i0, 1, 6), False, {})
    spec = dict(weak=[dict(ray=((0, -.4, .665), (0, 1, 0)), r=.32, bone="chest"), dict(ray=((0, -.4, .835), (0, 1, 0)), r=.26, bone="head"), dict(ray=((0, -.4, .50), (0, 1, 0)), r=.32, bone="spine1")],
                shell=[((0, -.4, .835), (0, 1, 0), .34)],
                eyes=[((-.028, -.4, .84), (0, 1, 0)), ((.028, -.4, .84), (0, 1, 0))], eye_r=.09,
                tex={"basecolor": 2048, "normal": 2048, "rm": 1024}, data=dict(boss=True, damage=32, fades=True, **PHASES["darkness"]))
    return lm.finish("darkness", arm, mesh, rig, out, spec)
