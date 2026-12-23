"""The human-like ones on the Tripo biped skeleton: drowned man, stone knight, shade, Leshy, Mother Mire, mother.
Motions come from Tripo presets and text-to-motion clips; here they are cut, looped, grounded and given their timing."""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import build_selena as bs
import lib_anim as la
import lib_beast as lb
import lib_monster as lm
import monsters_bosses as mo
from lib_anim import smooth
from lib_beast import K

V = Vector
D = math.radians
sin, cos, pi = math.sin, math.cos, math.pi
GIANT = {"idle": "A giant monster stands", "walk": "A heavy giant monster", "swipe": "A giant monster pulls", "slam": "A giant monster slowly",
         "roar": "A giant monster leans", "stomp": "A giant raises", "summon": "A sorcerer bends", "die": "A giant monster staggers",
         "hit": "hit_to_body_01"}


def R3(yaw=0, pitch=0, roll=0):
    return Matrix.Rotation(D(yaw), 3, "Z") @ Matrix.Rotation(D(pitch), 3, "X") @ Matrix.Rotation(D(roll), 3, "Y")


def begin(name, scale, clips, target, origin="feet"):
    arm, mesh, rig, raw = lm.load(name + "_rigged.glb", clips)
    if origin == "feet":
        c = (rig.head("L_Foot") + rig.head("R_Foot") + rig.head("L_ToeBase") + rig.head("R_ToeBase")) / 4
    else:
        c = rig.head("Hip")
    T, C = lm.stand(arm, mesh, rig, scale, (c.x, c.y), raw)
    hz = rig.head("Head").z
    top = max(v.co.z for v in mesh.data.vertices)
    bs.decimate(mesh, target, lambda p: .8 if p.z > hz - .04 * top and abs(p.x) < .13 * top else .25)
    B = lm.Body(rig, mesh)
    if origin == "feet":                                   # the preset clips stand a little below the floor
        for k, ps in C.items():
            low = [B.skin.lowest(p) for p in ps]
            if k in ("rise", "die"):
                low = [sum(low[max(0, i - 2):i + 3]) / len(low[max(0, i - 2):i + 3]) for i in range(len(ps))]
            elif k in ("slam", "roar", "summon"):          # the hands go under the feet: only the first steps count
                low = [sum(low[:6]) / 6] * len(ps)
            else:
                low = [sorted(low)[len(low) // 4]] * len(ps)
            C[k] = [B.shift(p, V((0, 0, .004 - z))) for p, z in zip(ps, low)]
    return arm, mesh, rig, B, bs.Selena(rig, {}), C


def curl(S, p, k, thumb=0.4):
    for s in "LR":
        S.curl(p, s, k, thumb)
    return p


def at(t, w=0.10):
    return {"hit_time": round(t, 2), "hit_window": [round(max(0, t - w), 2), round(t + w, 2)]}


def hands_up(B, poses, h):
    """The fists stop on the ground instead of going through it: h = height of the wrist over the floor."""
    rig, out = B.rig, []
    for p in poses:
        q = dict(p)
        M = rig.fk(q)
        for s in "LR":
            w = M[s + "_Hand"].translation.copy()
            if w.z < h:
                r = rig.delta(M, s + "_Hand").to_3x3()
                e = M[s + "_Forearm"].translation - (M[s + "_Upperarm"].translation + w) / 2
                rig.ik2(q, M, s + "_Upperarm", s + "_Forearm", s + "_Hand", V((w.x, w.y, h + (w.z - h) * .12)), e, r, rest_pole=V((0, 1, 0)))
        out.append(q)
    return out


def end(arm, mesh, rig, clips, name, S, objs=(), repaint=None):
    """Small skeleton, bake, export."""
    rig2, conv = lm.condense(arm, mesh, rig, lm.biped_map(rig), repaint=repaint)
    out = {k: (conv(ps), loop, ex) for k, (ps, loop, ex) in clips.items()}
    return lm.finish(name, arm, mesh, rig2, out, S, objs)


# ------------------------------------------------------------------ the drowned man
def drowned():
    clips = {"idle": "A zombie stands", "walk": "A zombie walks", "run": "A zombie runs", "grab": "A zombie raises",
             "rise": "A zombie lies", "hit": "hit_to_body_01", "die": "A giant monster staggers"}
    arm, mesh, rig, B, S, C = begin("drowned", 1.92, clips, 14500)
    for k in C:
        C[k] = [curl(S, p, .25) for p in C[k]]
    idle = B.close(B.anchor(C["idle"]))
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    w, v = lm.cycle(B, C["walk"], 24, 70)
    out["walk"] = (w, True, {"speed": round(v, 2), "foot_slide_m": round(B.slide(w, v), 3)})
    r, v = lm.cycle(B, C["run"], 14, 40)
    out["run"] = (r, True, {"speed": round(v, 2), "foot_slide_m": round(B.slide(r, v), 3)})
    a = B.ends(B.speed(B.anchor(C["grab"][6:]), 1.25), i0, i0, 8, 10)
    out["attack"] = (a, False, {**at(B.fastest(a, a=.3, b=.75), .12), "lunge_m": .35})
    # special: the hands close on the hero and hold (a loop, the hero has to break free)
    g = B.anchor([C["grab"][int(len(C["grab"]) * .66)]] * 2)[0]
    hold = []
    for i in range(24):
        w = 2 * pi * i / 24
        hold.append(curl(S, B.edit(g, {"Spine01": (3 * sin(w), 2 * sin(2 * w), 0), "Head": (6 * sin(2 * w), 8, 5 * sin(w)),
                                       "L_Upperarm": (-7, 0, 0), "R_Upperarm": (7, 0, 0)}), .75))
    out["hold"] = (hold, True, {})
    out["rise"] = (B.ends(B.speed(B.anchor(C["rise"]), 1.5), None, i0, 1, 14), False, {"weak_open": [1.2, 2.6]})
    out["hurt"] = (B.speed(B.ends(B.anchor(C["hit"]), i0, i0, 3, 9), 1.7), False, {})
    d = B.speed(B.anchor(C["die"][:78], .5), 1.5)
    out["death"] = (B.ends([B.ground(p, 0, .1, smooth(i / 20)) for i, p in enumerate(d)], i0, None, 4), False, {})
    spec = dict(weak=[dict(ray=((0.0, -.2, .74), (0, 1, 0)), r=.14, bone="chest")],
                eyes=[((-.030, -.2, .932), (0, 1, 0)), ((.030, -.2, .932), (0, 1, 0))], eye_r=.022,
                shell=[((0, -.2, .74), (0, 1, 0), .16), ((.17, -.2, .81), (0, 1, 0), .12), ((-.17, -.2, .81), (0, 1, 0), .12)],
                data=dict(hp=1, damage=22, sight_m=12, dawn="rest"))
    return end(arm, mesh, rig, out, "drowned", spec)


# ------------------------------------------------------------------ the stone knight
def greatsword(length=1.75):
    """Local axes: grip at the origin, blade along -Y, edges +-Z."""
    bm = bmesh.new()
    rng = np.random.RandomState(5)

    def bar(rows):                                         # rows: (y, half thickness x, half width z)
        prev = None
        for y, a, b in rows:
            ring = [bm.verts.new((x * a, y, z * b)) for x, z in ((0, 1), (.8, .62), (1, 0), (.8, -.62), (0, -1), (-.8, -.62), (-1, 0), (-.8, .62))]
            if prev:
                for i in range(8):
                    bm.faces.new((prev[i], prev[(i + 1) % 8], ring[(i + 1) % 8], ring[i]))
            else:
                bm.faces.new(ring[::-1])
            prev = ring
        bm.faces.new(prev)
    n, L = 13, length - .42
    rows = [(-.20 - L * i / n, .030 - .012 * i / n, (.105 - .030 * i / n) * (1 + rng.uniform(-.13, .05))) for i in range(n)]
    bar([(-.16, .034, .07)] + rows + [(-.20 - L, .006, .008)])
    bar([(-.17, .045, .05), (-.145, .05, .30), (-.125, .05, .30), (-.10, .045, .05)])
    bar([(-.12, .026, .028), (.22, .024, .026)])
    bar([(.20, .03, .03), (.235, .06, .06), (.29, .055, .055), (.32, .02, .02)])
    me = bpy.data.meshes.new("WEAPON_greatsword")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("WEAPON_greatsword", me)
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=1.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = bpy.data.materials.new("M_greatsword")
    m.use_nodes = True
    b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    N = 256
    g = np.random.RandomState(3)
    im = np.zeros((N, N))
    for s in (4, 8, 16, 32, 64, 128):                      # stone: a few octaves of noise
        im += np.kron(g.rand(s, s), np.ones((N // s, N // s))) / (s ** .45)
    im = (im - im.min()) / (im.max() - im.min())
    px = np.ones((N, N, 4), np.float32)
    for c, (lo, hi) in enumerate(((.16, .46), (.16, .45), (.17, .43))):
        px[..., c] = lo + (hi - lo) * im
    t = bpy.data.images.new("greatsword_basecolor", N, N)
    t.pixels.foreach_set(px.ravel())
    t.filepath_raw = os.path.join(lm.OUT, "textures", "greatsword_basecolor.jpg")
    t.file_format = "JPEG"
    t.save()
    ti = m.node_tree.nodes.new("ShaderNodeTexImage")
    ti.image = t
    m.node_tree.links.new(ti.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .82
    me.materials.append(m)
    return o


def swmat(g, b, e):
    """Matrix of a weapon with its blade -Y along b and its edge +Z towards e."""
    b = b.normalized()
    e = (e - b * e.dot(b)).normalized()
    m = Matrix((-b.cross(e), -b, e)).transposed().to_4x4()
    m.translation = g
    return m


def knight():
    clips = {"idle": GIANT["idle"], "walk": GIANT["walk"], "run": "run", "hit": "hit_to_body_01", "die": GIANT["die"]}
    arm, mesh, rig, B, S, C = begin("knight", 2.25, clips, 14500)

    def grip(p, g=None, blade=None, two=0.0, edge=V((0, -1, 0))):
        """Right fist on the grip of the sword; blade = direction in the world, g = place of the fist (None = where it is)."""
        q = dict(p)
        M = rig.fk(q)
        if g is None:
            g = rig.delta(M, "R_Hand") @ S.hand["R"][2]
        W = swmat(g, blade, edge)
        r = W.to_3x3()
        b, e = -r.col[1], r.col[2]
        S.hand_to(q, M, "R", g, e * cos(D(20)) + b * sin(D(20)), b.cross(e), V((-.8, .5, -.3)))
        S.curl(q, "R", 1.0, .9)
        rig.refk(q, M, "R_Hand")
        if two > 0:
            q2, M2 = dict(q), dict(M)
            S.hand_to(q2, M2, "L", W @ V((0, .17, 0)), e, e.cross(b), V((.8, .4, -.4)))
            S.curl(q2, "L", 1.0, .9)
            q = la.mix_pose(q, q2, two)
        else:
            S.curl(q, "L", .8, .5)
        return q

    def swing(n, G, blade, edge, twist, pitch, sink, step):
        """A two-handed swing on keys (t, value) over n frames: place of the fist, blade, edge (None = across the blade),
        torso yaw and pitch, how deep the hips go and how far the left foot steps."""
        def k3(t, keys):
            return V([K(t, *[(a, v[i]) for a, v in keys]) for i in range(3)])
        M0 = rig.fk(i0)
        ft = {s: M0[s + "_Foot"].translation.copy() for s in "LR"}
        fr = {s: rig.delta(M0, s + "_Foot").to_3x3() for s in "LR"}
        kp = {s: (M0[s + "_Calf"].translation - M0[s + "_Thigh"].translation).cross(V((-1, 0, 0))) for s in "LR"}
        hp = B.hip(i0)
        out = []
        for i in range(n + 1):
            t = i / n
            dn, st, y, x = K(t, *sink), K(t, *step), K(t, *twist), K(t, *pitch)
            p = B.edit(i0, {"Hip": (y * .3, x * .15, 0), "Waist": (y * .3, x * .35, 0), "Spine01": (y * .2, x * .3, 0), "Spine02": (y * .2, x * .2, 0),
                            "Head": (-y * .55, -x * .45, 0)})
            p = B.shift(p, V((0, -.55 * st, -dn)))
            M = rig.fk(p)
            lift = .10 * max(0, sin(pi * min(1, max(0, st / max(.01, max(v for _, v in step)))))) if 0 < t < .6 else 0
            rig.ik2(p, M, "L_Thigh", "L_Calf", "L_Foot", ft["L"] + V((.05 * st, -st, lift)), V((.35, -1, .1)), fr["L"])
            rig.ik2(p, M, "R_Thigh", "R_Calf", "R_Foot", ft["R"] + V((-.05 * st, .25 * st, .25 * st * .3)), V((-.45, -1, .1)), R3(0, 30 * st, 0) @ fr["R"])
            b = k3(t, blade).normalized()
            out.append(grip(p, k3(t, G), b, K(t, (0, 0), (.14, 1), (.84, 1), (1, 0)), k3(t, edge) if edge else V((0, 0, 1)).cross(b)))
        return B.ends(out, i0, i0, 5, 7)
    low = V((-.10, -.60, -.62))                            # the tip hangs just over the ground
    idle = [grip(p, None, low) for p in B.close(B.anchor(C["idle"]))]
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    w, v = lm.cycle(B, C["walk"], 24, 70)
    w = [grip(p, None, low) for p in w]
    out["walk"] = (w, True, {"speed": round(v, 2), "foot_slide_m": round(B.slide(w, v), 3)})
    r, v = B.in_place(C["run"])
    r = [grip(p, None, V((-.15, .75, -.35))) for p in r]
    r = B.speed(r + [r[0]], .8)[:-1]
    out["run"] = (r, True, {"speed": round(v * .8, 2), "foot_slide_m": round(B.slide(r, v * .8), 3)})
    h0 = rig.delta(rig.fk(i0), "R_Hand") @ S.hand["R"][2]
    a = swing(50, [(0, h0), (.14, V((-.16, -.50, 1.35))), (.32, V((-.08, -.12, 2.20))), (.46, V((-.06, .02, 2.26))), (.56, V((-.04, -.86, .86))), (.76, V((-.04, -.84, .80))), (1, h0)],
              [(0, low), (.14, V((-.1, -.5, .8))), (.32, V((0, .55, .8))), (.46, V((.05, .9, .4))), (.56, V((0, -.93, -.36))), (.76, V((0, -.92, -.40))), (1, low)],
              [(0, V((0, -1, 0))), (.32, V((0, -1, .3))), (.5, V((0, -.8, -.4))), (.6, V((0, -.3, -1))), (.76, V((0, -.3, -1))), (1, V((0, -1, 0)))],
              [(0, 0), (.4, -8), (.56, 6), (1, 0)], [(0, 0), (.3, -14), (.46, -20), (.56, 44), (.76, 42), (1, 0)],
              [(0, 0), (.4, .0), (.56, .20), (.76, .20), (1, 0)], [(0, 0), (.42, 0), (.56, .38), (.78, .38), (1, 0)])
    out["attack"] = (a, False, {**at(.56 * 50 / la.FPS, .10), "lunge_m": .9, "weak_open": [1.2, 1.75]})
    a = swing(46, [(0, h0), (.18, V((-.62, -.30, 1.25))), (.42, V((-.66, .02, 1.30))), (.52, V((-.10, -.84, 1.10))), (.60, V((.50, -.46, 1.12))), (.74, V((.54, -.30, 1.16))), (1, h0)],
              [(0, low), (.18, V((-.9, -.1, .3))), (.42, V((-.55, .85, .15))), (.47, V((-.95, -.25, .05))), (.52, V((-.1, -1, 0))), (.57, V((.9, -.4, 0))), (.62, V((.9, .45, .05))), (.74, V((.8, .6, .08))), (.9, V((.1, -.8, -.4))), (1, low)],
              None, [(0, 0), (.42, -58), (.60, 52), (.74, 56), (1, 0)], [(0, 0), (.42, 4), (.54, 18), (.74, 12), (1, 0)],
              [(0, 0), (.42, .12), (.6, .16), (.74, .14), (1, 0)], [(0, 0), (.36, 0), (.52, .30), (.78, .30), (1, 0)])
    out["sweep"] = (a, False, {**at(.52 * 46 / la.FPS, .13), "lunge_m": .5, "weak_open": [1.15, 1.6]})

    # the statue: on one knee, both fists on the sword that stands in the ground; `wake` rises from it
    hz = rig.head("Hip").z
    p = {}
    M = rig.fk(p)
    m = (R3(0, 10, 0) @ rig.R["Hip"].to_3x3()).to_4x4()
    m.translation = V((0, .10, hz * .56))
    rig.set_matrix(p, M, "Hip", m, keep_loc=False)
    rig.refk(p, M, "Hip")
    az = rig.head("L_Foot").z
    rig.ik2(p, M, "L_Thigh", "L_Calf", "L_Foot", V((.24, -.42, az)), V((.2, -1, .3)), Matrix.Identity(3))
    rig.ik2(p, M, "R_Thigh", "R_Calf", "R_Foot", V((-.20, .62, az + .10)), V((-.1, -1, -.5)), R3(0, 62, 0))
    kn = B.edit(p, {"Waist": (0, 8, 0), "Spine01": (0, 8, 0), "Spine02": (0, 6, 0), "NeckTwist01": (0, 12, 0), "Head": (0, 22, 0)})
    kn = grip(kn, V((0, -.62, 1.12)), V((0, -.06, -1)), 1.0, V((1, 0, 0)))
    kn = B.ground(kn, .0, .1)
    out["statue"] = ([kn, kn, kn], True, {})
    n = 58
    wake = []
    for i in range(n + 1):
        t = i / n
        tr = K(t, (0, 0), (.06, 1), (.26, 1), (.4, 0))     # the stone trembles first
        p = la.mix_pose(kn, i0, K(t, (.30, 0), (.92, 1)))
        p = B.edit(p, {"Head": (4 * tr * sin(40 * t), -26 * K(t, (.12, 0), (.3, 1), (.8, 0)), 3 * tr * sin(63 * t)), "Spine01": (2 * tr * sin(55 * t), 0, 2 * tr * sin(47 * t))})
        wake.append(B.ground(p, 0, .1, K(t, (.3, 0), (.45, 1), (.9, 1), (1, 0))))
    out["wake"] = (wake, False, {"weak_open": [.7, 2.2]})
    out["hurt"] = (B.speed(B.ends([grip(p, None, low) for p in B.anchor(C["hit"])], i0, i0, 4, 10), 1.35), False, {})
    d = B.speed(B.anchor(C["die"][:84], .5), 1.25)
    d = [grip(p, None, V((-.35, -.8, -.25)).lerp(V((-.9, -.4, 0)), smooth(i / 30))) for i, p in enumerate(d)]
    out["death"] = (B.ends([B.ground(p, 0, .1, smooth(i / 20)) for i, p in enumerate(d)], i0, None, 5), False, {})
    # the sword in the hand: grip() turns the hand to the blade, so one offset fits every clip
    sw = greatsword()
    want = swmat(rig.delta(rig.fk(i0), "R_Hand") @ S.hand["R"][2], low, V((0, -1, 0)))
    spec = dict(weak=[dict(ray=((0, -.3, .90), (0, 1, 0)), r=.15, bone="head")],
                eyes=[((-.035, -.3, .905), (0, 1, 0)), ((.035, -.3, .905), (0, 1, 0))], eye_r=.035,
                shell=[((0, -.3, .962), (0, 1, 0), .13), ((0, -.3, .70), (0, 1, 0), .24)],      # the first one sits on the brow: the slit stays free
                data=dict(hp=1, damage=34, sight_m=13, dawn="statue"))
    rig2, conv = lm.condense(arm, mesh, rig, lm.biped_map(rig))
    cl = {k: (conv(ps), loop, ex) for k, (ps, loop, ex) in out.items()}
    hold(arm, rig2, sw, rig2.fk(cl["idle"][0][0])["hand_r"].inverted() @ want)
    return lm.finish("knight", arm, mesh, rig2, cl, spec, (sw,))


def hold(arm, rig2, weapon, rel):
    """SOCKET_hand on hand_r with the weapon in it; rel = the weapon in the space of the hand bone."""
    e = bpy.data.objects.new("SOCKET_hand", None)
    bpy.context.scene.collection.objects.link(e)
    e.parent, e.parent_type, e.parent_bone = arm, "BONE", "hand_r"
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    e.matrix_world = rig2.R["hand_r"] @ rel
    bpy.context.view_layer.update()
    arm.data.pose_position = "POSE"
    weapon.parent = e
    weapon.matrix_parent_inverse = Matrix.Identity(4)
    weapon.matrix_basis = Matrix.Identity(4)
    return e


# ------------------------------------------------------------------ the shade
LEG = ("Thigh", "Calf", "Foot", "ToeBase")


def robe(B, p, hip, fwd=0.0, side=0.0, w=0.0, amp=1.0):
    """The robe has no legs: both leg chains hang together and sway behind the movement. hip: (left, forward, up) offset."""
    rig = B.rig
    q = {k: v for k, v in p.items() if not k[2:].startswith(("Thigh", "Calf", "Foot", "Toe", "Knee"))}
    M = rig.fk(q)
    m = M["Hip"].copy()
    m.translation = rig.head("Hip") + V((hip[0], -hip[1], hip[2]))
    rig.set_matrix(q, M, "Hip", m, keep_loc=False)
    for i, b in enumerate(LEG):
        a = fwd * (.5 + .35 * i) + amp * (4 + 3 * i) * sin(w - .9 * i)
        s = side * (.5 + .3 * i) + amp * (2 + 2 * i) * sin(w + 1.3 - .8 * i)
        for sd in "LR":
            M = rig.fk(q)
            rig.set_world_rot(q, M, sd + "_" + b, R3(0, a, s))
    return q


def shade():
    clips = {"idle": "A zombie stands", "swipe": GIANT["swipe"], "grab": "A zombie raises"}
    arm, mesh, rig, B, S, C = begin("shade", 2.05, clips, 11000, origin="hip")
    for k in C:
        C[k] = [curl(S, p, .15, .1) for p in C[k]]
    FL = .16                                               # it hovers
    base = B.close(B.anchor(C["idle"]))
    n = len(base)

    def lean(p, a):
        return B.edit(p, {"Waist": (0, a, 0), "NeckTwist01": (0, -10, 0), "Head": (0, -a * .8 - 22, 0)})
    idle = [robe(B, lean(p, -14), (0, 0, FL + .05 * sin(2 * pi * i / n)), 6, 0, 4 * pi * i / n) for i, p in enumerate(base)]
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    m = 36
    walk = [robe(B, lean(base[0], 6), (.03 * sin(2 * pi * i / m), 0, FL + .04 * sin(4 * pi * i / m)), 24, 0, 2 * pi * i / m) for i in range(m)]
    out["walk"] = (walk, True, {"speed": 1.3})
    m = 20
    arms = C["grab"][len(C["grab"]) * 6 // 10]
    run = [robe(B, B.edit(lean(arms, 14), {"NeckTwist01": (0, -22, 0), "Head": (0, -24, 0)}), (0, 0, FL + .05 * sin(2 * pi * i / m)), 46, 6 * sin(2 * pi * i / m), 2 * pi * i / m, 1.5) for i in range(m)]
    out["run"] = (run, True, {"speed": 5.6})
    a = B.speed(C["swipe"][6:62], 1.35)
    nn = len(a)
    a = [robe(B, p, (0, .55 * K(i / nn, (0, 0), (.35, -.3), (.6, 1), (.75, 1), (1, 0)), FL), 20 * K(i / nn, (.2, 0), (.5, 1), (1, 0)), 0, 4 * pi * i / nn) for i, p in enumerate(a)]
    a = B.ends(a, i0, i0, 6, 9)
    t = B.fastest(a, ("R_Hand",), .3, .8)
    out["attack"] = (a, False, {**at(t, .13), "lunge_m": .55, "weak_open": [round(t - .55, 2), round(t + .6, 2)]})
    # special: it folds into its own shadow and comes out of it somewhere else (the shader lets the smoke eat it)
    f = 22
    tuck = curl(S, B.edit(base[0], {"Waist": (0, 34, 0), "Spine02": (0, 26, 0), "Head": (0, 24, 0), "L_Upperarm": (-60, 20, 0), "R_Upperarm": (60, 20, 0)}), .6)
    fade = []
    for i in range(f + 1):
        k = smooth(i / f)
        fade.append(robe(B, la.mix_pose(base[0], tuck, k), (0, 0, FL - 1.15 * k * k), 6 + 40 * k, 0, 3 * k))
    out["fade"] = (B.ends(fade, i0, None, 4), False, {})
    out["appear"] = (B.ends(fade[::-1], None, i0, 1, 6), False, {"weak_open": [.5, 1.0]})
    h = []
    for i in range(15):
        k = K(i / 14, (0, 0), (.25, 1), (1, 0))
        h.append(robe(B, B.edit(base[0], {"Waist": (14 * k, -34 * k, 10 * k), "Head": (20 * k, -30 * k, 12 * k), "L_Upperarm": (40 * k, -20 * k, 0), "R_Upperarm": (-40 * k, -20 * k, 0)}),
                      (0, -.25 * k, FL + .08 * k), 6 - 40 * k, 0, 6 * k))
    out["hurt"] = (B.ends(h, i0, i0, 2, 4), False, {})
    d = []
    for i in range(37):
        t = i / 36
        k, up = K(t, (0, 0), (.3, 1)), K(t, (.12, 0), (1, 1))
        d.append(robe(B, B.edit(base[0], {"Waist": (0, -26 * k, 0), "Spine02": (0, -18 * k, 0), "Head": (10 * sin(9 * t), -34 * k, 0),
                                          "L_Upperarm": (30 * k, 0, -46 * k), "R_Upperarm": (-30 * k, 0, 46 * k)}), (0, -.1 * k, FL + .5 * up), 6 - 30 * k, 0, 9 * t, 1.6))
    out["death"] = (B.ends(d, i0, None, 3), False, {"dissolve": [.35, 1.5]})
    spec = dict(weak=[dict(ray=((0, -.3, .73), (0, 1, 0)), r=.15, bone="chest")],
                eyes=[((-.022, -.3, .925), (0, 1, 0)), ((.022, -.3, .925), (0, 1, 0))], eye_r=.030,
                shell=[((0, -.3, .73), (0, 1, 0), .17)],
                data=dict(hp=1, damage=20, sight_m=15, dawn="vanish", fades=True))
    return end(arm, mesh, rig, out, "shade", spec)


# ------------------------------------------------------------------ Leshy, the first boss
def leshy():
    arm, mesh, rig, B, S, C = begin("leshy", 4.1, GIANT, 30000)
    for k in C:
        C[k] = [curl(S, p, .22, .2) for p in C[k]]
    idle = B.close(B.anchor(C["idle"]))
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    w, v = lm.cycle(B, C["walk"], 24, 70)
    out["walk"] = (w, True, {"speed": round(v, 2), "foot_slide_m": round(B.slide(w, v), 3)})
    r = [B.edit(p, {"Waist": (0, 14, 0), "Head": (0, -10, 0)}) for p in B.speed(w + [w[0]], 1.7)[:-1]]
    out["run"] = (r, True, {"speed": round(v * 1.7, 2), "foot_slide_m": round(B.slide(r, v * 1.7), 3)})
    a = B.ends(B.anchor(C["swipe"]), i0, i0, 6, 10)
    out["swipe"] = (a, False, at(B.fastest(a, ("R_Hand",), .3, .75), .16))
    a = B.ends(hands_up(B, B.anchor(C["slam"]), .78), i0, i0, 6, 12)
    t = B.fastest(a, a=.2, b=.6, down=True) + .06
    out["slam"] = (a, False, {**at(t, .10), "weak_open": [round(t + .15, 2), round(t + 1.6, 2)]})
    a = B.ends(B.anchor(C["stomp"]), i0, i0, 12, 12)
    t = B.fastest(a, ("R_Foot",), .3, .75, True) + .05
    out["stomp"] = (a, False, {**at(t, .10), "weak_open": [round(t + .1, 2), round(t + 1.1, 2)]})
    a = B.ends(B.anchor(C["summon"]), i0, i0, 10, 12)
    out["roots"] = (a, False, {"cast_time": round(.36 * len(a) / la.FPS, 2), "weak_open": [.8, 3.1]})
    out["roar"] = (B.ends(B.anchor(C["roar"]), i0, i0, 6, 12), False, {"weak_open": [.6, 3.2]})
    h = B.anchor(C["hit"])
    out["hurt"] = (B.speed(B.ends(h, i0, i0, 5, 10), 1.2), False, {})
    # the armour is gone or the fire has reached the heart: a long stagger with the chest open
    mid = B.anchor(C["roar"])[len(C["roar"]) // 2]
    sway = [B.edit(mid, {"Waist": (8 * sin(2 * pi * i / 40), -22 + 4 * sin(4 * pi * i / 40), 6 * sin(2 * pi * i / 40)), "Head": (0, -10, 12 * sin(2 * pi * i / 40)),
                         "L_Upperarm": (10, 0, 34), "R_Upperarm": (-10, 0, -34)}) for i in range(54)]
    out["stagger"] = (B.ends(sway, i0, i0, 12, 16), False, {"weak_open": [.4, 1.9]})
    d = B.anchor(C["die"], .5)
    out["death"] = (B.ends([B.ground(p, 0, .1, smooth(i / 24)) for i, p in enumerate(d)], i0, None, 6), False, {})
    spec = dict(weak=[dict(ray=((0, -.4, .60), (0, 1, 0)), r=.34, bone="chest"),
                      dict(ray=((0, 1.3, .68), (0, -1, 0)), r=.36, bone="chest"),
                      dict(ray=((0, -.4, .775), (0, 1, 0)), r=.30, bone="head")],
                eyes=[((-.030, -.4, .80), (0, 1, 0)), ((.030, -.4, .80), (0, 1, 0))], eye_r=.075,
                shell=[((0, -.4, .60), (0, 1, 0), .42), ((.17, -.4, .66), (0, 1, 0), .34), ((-.17, -.4, .66), (0, 1, 0), .34), ((0, 1.3, .68), (0, -1, 0), .42)],
                tex={"basecolor": 2048, "normal": 2048, "rm": 1024}, data=dict(boss=True, damage=34, **mo.PHASES["leshy"]))
    return end(arm, mesh, rig, out, "leshy", spec)


# ------------------------------------------------------------------ Mother Mire, the second boss
def mire():
    clips = {k: GIANT[k] for k in ("idle", "swipe", "slam", "roar", "summon")}
    arm, mesh, rig, B, S, C = begin("mire", 3.9, clips, 28000, origin="hip")
    hz = rig.head("Hip").z

    def stump(p, up=0.0, fwd=0.0, w=0.0, k=.45):
        """The trunk of roots stays in the mud; only a part of the bow of the hips is kept."""
        h = B.hip(p)
        return robe(B, p, (h.x * .4, fwd, min(0.0, (h.z - hz) * k) + up), 0, 0, w, .35)
    for k in C:
        C[k] = [curl(S, p, .22, .2) for p in B.anchor(C[k])]
    c0 = C["idle"][0]
    N = len(C["idle"])
    idle = B.close([stump(p, 0, 0, 4 * pi * i / N) for i, p in enumerate(C["idle"])])
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    m = 48
    drag = []
    for i in range(m):
        w = 2 * pi * i / m
        p = B.edit(c0, {"Waist": (10 * sin(w), 10, 5 * sin(w)), "Head": (-8 * sin(w), -8, 0), "L_Upperarm": (0, -34 * sin(w), 0), "R_Upperarm": (0, 34 * sin(w), 0)})
        drag.append(stump(p, .06 * sin(2 * w), 0, w))
    out["walk"] = (drag, True, {"speed": .9})
    a = B.ends([stump(p) for p in C["swipe"]], i0, i0, 6, 10)
    out["swipe"] = (a, False, at(B.fastest(a, ("R_Hand",), .3, .75), .16))
    a = B.ends(hands_up(B, [stump(p) for p in C["slam"]], .95), i0, i0, 6, 12)
    t = B.fastest(a, a=.2, b=.6, down=True) + .06
    out["slam"] = (a, False, {**at(t, .10), "weak_open": [round(t + .15, 2), round(t + 1.7, 2)]})
    a = B.ends([stump(p) for p in C["summon"]], i0, i0, 10, 12)
    out["wave"] = (a, False, {"cast_time": round(.36 * len(a) / la.FPS, 2), "weak_open": [.8, 3.1]})
    ro = [stump(p) for p in C["roar"]]
    out["roar"] = (B.ends(ro, i0, i0, 6, 12), False, {"weak_open": [.6, 3.2]})
    # spits mud: leans back with a full throat, then throws the head forward three times
    sp = []
    for i in range(61):
        t = i / 60
        b = K(t, (0, 0), (.22, 1), (.30, -1), (.38, .5), (.46, -1), (.54, .5), (.62, -1), (.8, 0))
        p = B.edit(c0, {"Waist": (0, -16 * b, 0), "Spine02": (0, -16 * b, 0), "Head": (0, -20 * b, 0), "L_Upperarm": (18 * max(b, 0), 0, 0), "R_Upperarm": (-18 * max(b, 0), 0, 0)})
        sp.append(stump(p, 0, 0, 6 * t))
    out["spit"] = (B.ends(sp, i0, i0, 5, 8), False, {"cast_times": [.75, 1.15, 1.55], "weak_open": [.4, 2.0]})
    n = 34
    tuck = curl(S, B.edit(c0, {"Waist": (0, 40, 0), "Spine02": (0, 25, 0), "Head": (0, 15, 0)}), .5)
    dive = [stump(la.mix_pose(c0, tuck, smooth(i / n * 1.5)), -4.0 * smooth(i / n) ** 1.5, 0, 5 * i / n) for i in range(n + 1)]
    out["dive"] = (B.ends(dive, i0, None, 5), False, {})
    reach = B.edit(ro[len(ro) // 2], {"L_Upperarm": (0, 0, -30), "R_Upperarm": (0, 0, 30)})
    rise = []
    for i in range(45):
        t = i / 44
        rise.append(stump(la.mix_pose(tuck, reach, K(t, (.05, 0), (.4, 1))), -4.0 * (1 - K(t, (0, 0), (.45, 1))) + .25 * sin(pi * min(1, t / .5)), 0, 8 * t))
    out["rise"] = (B.ends(rise, None, i0, 1, 16), False, {"hit_time": .55, "hit_window": [.3, .85], "weak_open": [.8, 1.8]})
    h = []
    for i in range(20):
        k = K(i / 19, (0, 0), (.25, 1), (1, 0))
        h.append(stump(B.edit(c0, {"Waist": (12 * k, -20 * k, 8 * k), "Head": (22 * k, -16 * k, 10 * k), "L_Upperarm": (20 * k, -30 * k, 0), "R_Upperarm": (-20 * k, -20 * k, 0)}), 0, 0, 5 * k))
    out["hurt"] = (B.ends(h, i0, i0, 2, 5), False, {})
    st = [stump(B.edit(ro[len(ro) // 2], {"Waist": (7 * sin(2 * pi * i / 40), -6 + 3 * sin(4 * pi * i / 40), 0), "Head": (0, -12, 9 * sin(2 * pi * i / 40))}), -.25, 0, i / 6) for i in range(54)]
    out["stagger"] = (B.ends(st, i0, i0, 12, 16), False, {"weak_open": [.4, 1.9]})
    d = []
    for i in range(85):
        t = i / 84
        p = la.mix_pose(reach, tuck, K(t, (.35, 0), (.8, 1)))
        p = B.edit(p, {"Head": (12 * sin(20 * t) * (1 - t), -20 * (1 - t), 0), "Waist": (9 * sin(14 * t) * (1 - t), 0, 0)})
        d.append(stump(p, -4.3 * K(t, (.25, 0), (1, 1)), 0, 14 * t))
    out["death"] = (B.ends(d, i0, None, 8), False, {})
    spec = dict(weak=[dict(ray=((0, -.4, .70), (0, 1, 0)), r=.30, bone="head"),
                      dict(ray=((0, -.4, .47), (0, 1, 0)), r=.34, bone="spine2"),
                      dict(ray=((0, 1.4, .62), (0, -1, 0)), r=.36, bone="chest")],
                eyes=[((-.030, -.4, .865), (0, 1, 0)), ((.030, -.4, .865), (0, 1, 0))], eye_r=.075,
                shell=[((0, -.4, .47), (0, 1, 0), .42), ((0, 1.4, .62), (0, -1, 0), .42)],
                tex={"basecolor": 2048, "normal": 2048, "rm": 1024}, data=dict(boss=True, damage=30, **mo.PHASES["mire"]))
    segs = []
    for s in "LR":
        h, m = rig.head(s + "_Hand"), rig.head(s + "_Mid1")
        segs += [(rig.head(s + "_Forearm"), h), (h, h + (m - h).normalized() * 1.3)]

    def roots(names, W, P):                                # the roots on the ground must not follow the arms
        arm_ = [j for j, n in enumerate(names) if n.startswith(("arm_", "hand_", "fingers_", "thumb_", "clavicle_"))]
        d = np.full(len(P), 9.0)
        for h, t in segs:
            h, ab = np.array(h[:]), np.array((t - h)[:])
            u = np.clip((P - h) @ ab / (ab @ ab), 0, 1)
            d = np.minimum(d, np.linalg.norm(P - h - u[:, None] * ab, axis=1))
        print("   roots: hand", segs[1])
        k = np.clip((d - .50) / .20, 0, 1) * np.clip((1.75 - P[:, 2]) / .35, 0, 1)
        W[:, arm_] *= (1 - k)[:, None]
        W[:, names.index("hips")] += (W.sum(1) < .5) * 1.0
        return W
    return end(arm, mesh, rig, out, "mire", spec, repaint=roots)


# ------------------------------------------------------------------ the mother of Selena and Leo
def blanket(P):
    """assets/props/mother_blanket.gltf: cloth laid over the sleeping body (P = its posed skin), same origin as the clip `sleep`."""
    import lib_geo as G
    nx, ny, x1, y0, y1 = 44, 56, .74, -1.27, .02
    X, Y = np.linspace(-x1, x1, nx + 1), np.linspace(y0, y1, ny + 1)
    H = np.zeros((nx + 1, ny + 1))
    for i, x in enumerate(X):
        for j, y in enumerate(Y):
            k = (np.abs(P[:, 0] - x) < .045) & (np.abs(P[:, 1] - y) < .045)
            H[i, j] = max(0.0, P[k, 2].max()) if k.any() else 0.0
    top = H.copy()
    for _ in range(9):                                     # the cloth hangs between the high places, it never cuts into the body
        q = np.pad(H, 1, mode="edge")
        H = np.maximum(top, (q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:]) / 4)
    for _ in range(3):
        q = np.pad(H, 1, mode="edge")
        H = (q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:] + 2 * H) / 6
    m = G.tex_material("M_blanket", color=(.115, .018, .028), rough=.92, double=True)
    trim = G.tex_material("M_blanket_trim", color=(.42, .27, .08), rough=.5, metal=.5, double=True)
    g = G.GB("mother_blanket")

    def at(i, j):
        x, y = X[i], Y[j]
        fold = .012 * sin(x * 21 + 3 * sin(y * 5)) + .010 * sin(y * 17 + x * 9)
        return (x + .02 * sin(y * 11), y + .015 * sin(x * 9), H[i, j] + .035 + fold)
    for i in range(nx):
        for j in range(ny):
            edge = j in (ny - 2, ny - 3) or i in (1, nx - 2) or j == 1
            g.face([at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)], trim if edge else m, uvs=[(0, 0)] * 4, smooth=True)
    o = g.obj()
    G.export(os.path.join(lm.ROOT, "assets", "props", "mother_blanket.gltf"), [o])
    print("BLANKET tris", G.tris([o]), "highest", round(float(H.max()), 2))


def palms(S):
    """Tripo's mother stands with her arms down and the palms to the body, while Selena() expects palms that look at the floor: the true
    direction is read off the fingers (with the wrong one every hand is turned by 60 degrees at the wrist: the broken hands of task 8)."""
    R = S.rig
    for s in "LR":
        h, m = R.head(s + "_Hand"), R.head(s + "_Mid1")
        f = (m - h).normalized()
        p = f.cross(R.head(s + "_Index1") - R.head(s + "_Pinky1")).normalized()
        if p.x * S.side(s) > 0:
            p = -p
        S.hand[s] = (f, p, h.lerp(m, .75) + p * .014)          # an open hand: the skin of the palm


def clean_cheeks(mesh, spots):
    """Tripo painted the shadow of loose hair on the cheeks: inside the spots (x, z, radius) everything becomes the skin tone."""
    path = os.path.join(lm.OUT, "textures", "mother_basecolor.jpg")
    im = bpy.data.images.load(path, check_existing=False)
    N = im.size[0]
    A = np.empty(N * N * 4, np.float32)
    im.pixels.foreach_get(A)
    A = A.reshape(N, N, 4)
    tree = lm.bvh_of(mesh)
    c = tree.ray_cast(V((.030, -1, 1.560)), V((0, 1, 0)))[0]
    skin = np.median(A[lb.paint_mask(mesh, N, [(c, .008, 1.5)]) > .5][:, :3], axis=0)
    for x, z, r in spots:
        c = tree.ray_cast(V((x, -1, z)), V((0, 1, 0)))[0]
        M = lb.paint_mask(mesh, N, [(c, r, 2.0)])
        off = np.abs(A[..., :3] - skin).max(-1)
        M = (M * np.clip((off - .06) / .10, 0, 1))[..., None]
        A[..., :3] = A[..., :3] * (1 - M) + skin * M
    out = bpy.data.images.new("mother_clean", N, N)
    out.pixels.foreach_set(A.ravel())
    out.filepath_raw = path
    out.file_format = "JPEG"
    out.save(quality=92)


def closed_eyes(mesh, eyes, w=.0235, h=.0165):
    """A second base colour with painted lids: she sleeps with it. w, h = half the width and height of the painted lid."""
    N = 2048
    tex = os.path.join(lm.OUT, "textures", "mother_%s.jpg")
    im = bpy.data.images.load(tex % "basecolor", check_existing=False)
    N = im.size[0]
    A = np.empty(N * N * 4, np.float32)
    im.pixels.foreach_get(A)
    A = A.reshape(N, N, 4)
    P = np.array([v.co[:] for v in mesh.data.vertices])
    for e in eyes:
        d = np.hypot(P[:, 0] - e.x, P[:, 2] - e.z)
        y = P[(d < .012) & (P[:, 1] < e.y + .02), 1].min()
        c = V((e.x, y + .004, e.z))
        face = P[P[:, 1] < e.y + .03]                          # the skin tone of the cheek under the eye
        k = V(face[np.argmin(np.hypot(face[:, 0] - e.x, face[:, 2] - e.z + .040))])
        cheek = lb.paint_mask(mesh, N, [(k, .008, 1.5)])
        skin = np.median(A[cheek > .5][:, :3], axis=0)

        def lid(Q):
            u, v = (Q[..., 0] - c.x) / w, (Q[..., 2] - c.z) / h
            return np.clip((1.15 - np.sqrt(u * u + v * v)) / .15, 0, 1)

        def lash(Q):
            u = (Q[..., 0] - c.x) / w
            z = c.z - .61 * h + .52 * h * u * u
            return np.clip(1.3 - np.abs(Q[..., 2] - z) / (.07 * w), 0, 1) * (np.abs(u) < 1.02)
        L = lb.paint_mask(mesh, N, [(c, .030, 1.3)], lid)[..., None]
        A[..., :3] = A[..., :3] * (1 - L) + skin * np.array((.93, .88, .88)) * L
        H = lb.paint_mask(mesh, N, [(c, .030, 1.3)], lash)[..., None] * .85
        A[..., :3] = A[..., :3] * (1 - H) + np.array((.12, .06, .05)) * H
    im = bpy.data.images.new("mother_asleep_basecolor", N, N)
    im.pixels.foreach_set(A.ravel())
    im.filepath_raw = tex % "asleep_basecolor"
    im.file_format = "JPEG"
    im.save(quality=92)


def mother():
    clips = {"idle": "standing_relax", "walk": "walk"}
    arm, mesh, rig, raw = lm.load("mother_rigged.glb", clips)
    c = (rig.head("L_Foot") + rig.head("R_Foot") + rig.head("L_ToeBase") + rig.head("R_ToeBase")) / 4
    zs = [v.co.z for v in mesh.data.vertices]
    T, C = lm.stand(arm, mesh, rig, 1.72 / (max(zs) - min(zs)), (c.x, c.y), raw)
    eye = (rig.head("L_Eye") + rig.head("R_Eye")) / 2
    hx = rig.head("L_Hand").x

    def keep(p):
        if abs(p.x - eye.x) < .12 and eye.z - .12 < p.z < eye.z + .10 and p.y < eye.y + .07:
            return .93
        if p.z > eye.z - .1:
            return .78
        return .75 if abs(p.x) > .97 * hx and .75 < p.z < .97 else .18
    bs.decimate(mesh, 38000, keep)
    B, S = lm.Body(rig, mesh), bs.Selena(rig, {})
    palms(S)
    for k in C:
        C[k] = [curl(S, p, .10, .05) for p in C[k]]
    skin0 = lm.bvh_of(mesh)
    belly = 1.05                                               # height of the folded hands: under the buckle
    front = {s: skin0.ray_cast(V((x, -1, belly)), V((0, 1, 0)))[0].y for s, x in (("R", -.03), ("L", .03))}
    idle = B.close(B.anchor(C["idle"])[:150])
    i0 = idle[0]
    out = {"idle": (idle, True, {})}
    w, v = B.in_place(C["walk"])
    out["walk"] = (w, True, {"speed": round(v, 2), "foot_slide_m": round(B.slide(w, v), 3)})
    # asleep on her back, the head to +Y (the head of the bed), hands folded on the belly; origin under the hips, on the mattress
    up = [B.turn(i0, R3(0, -90, 0), rig.head("Hip"))]
    h = B.hip(up[0])
    up[0] = B.shift(up[0], V((-h.x, -h.y, -h.z + .5)))

    def lying(breath=0.0, turn=0.0, sit=0.0):
        p = dict(up[0])
        for b in ("L_Thigh", "R_Thigh", "L_Calf", "R_Calf", "L_Foot", "R_Foot"):      # straight legs, relaxed feet
            p[b] = Matrix.Identity(4)
        p = B.edit(p, {"L_Foot": (0, 32, 0), "R_Foot": (0, 32, 0)})
        q = B.edit(p, {"Waist": (0, .5 * breath + 26 * sit, 0), "Spine01": (0, -.7 * breath + 26 * sit, 0), "Spine02": (0, 24 * sit, 0),
                       "NeckTwist01": (0, 9 + 6 * sit, 0), "Head": (turn, 5 - 10 * sit, 0)})
        M = rig.fk(q)
        r = rig.delta(M, "Spine01").to_3x3()
        ch, nrm, dn = M["Spine01"].translation.copy(), r @ V((0, -1, 0)), r @ V((0, 0, -1))
        d0 = rig.head("Spine01")
        for s, sg in (("R", -1), ("L", 1)):                    # the left hand lies on the right one
            pt = ch + nrm * (d0.y - front[s] + (.034 if s == "L" else .008)) + dn * (d0.z - belly - (.018 if s == "L" else 0)) + V((sg * .022, 0, 0))
            S.hand_to(q, M, s, pt, (V((-sg, 0, 0)) + dn * .45).normalized(), -nrm, V((sg, 0, -.25)) + dn * .2)
            S.curl(q, s, .10, .0)
            rig.refk(q, M, s + "_Hand")
        return q
    up[0] = B.shift(up[0], V((0, 0, -B.skin.lowest(lying(), 2.0))))
    out["sleep"] = ([lying(sin(2 * pi * i / 96)) for i in range(96)], True, {})
    n = 96
    out["wake"] = ([lying(sin(8 * i / n), 16 * K(i / n, (.05, 0), (.22, 1), (.36, -.7), (.5, 0)), K(i / n, (.45, 0), (.92, 1))) for i in range(n + 1)], False, {})
    out["sit"] = ([lying(1.5 * sin(2 * pi * i / 72), 4 * sin(2 * pi * i / 72), 1) for i in range(72)], True, {})

    def arms(p, k):
        """Both arms open to her children."""
        q = B.edit(p, {"Head": (0, 6 * k, 4 * k), "Spine01": (0, 5 * k, 0)})
        M = rig.fk(q)
        for s, sg in (("R", -1), ("L", 1)):
            sh = M[s + "_Upperarm"].translation
            S.hand_to(q, M, s, sh + V((sg * .16, -.44, -.17)), V((sg * .15, -.9, .1)), V((-sg * .55, 0, .8)), V((sg * .7, .5, -.6)))
            S.curl(q, s, .15, .1)
            rig.refk(q, M, s + "_Hand")
        return la.mix_pose(p, q, k)
    out["reach"] = ([arms(idle[i % len(idle)], K(i / 72, (0, 0), (.3, 1), (.75, 1), (1, 0))) for i in range(73)], False, {})
    out["hug"] = ([B.edit(arms(idle[0], 1), {"L_Upperarm": (-24, 0, 0), "R_Upperarm": (24, 0, 0), "L_Forearm": (-46, 0, 0), "R_Forearm": (46, 0, 0),
                                             "Head": (0, 16, 8), "Spine01": (0, 6 + 1.2 * sin(2 * pi * i / 60), 0)}) for i in range(60)], True, {})
    ez = eye.z / max(v.co.z for v in mesh.data.vertices)
    spec = dict(weak=[dict(ray=((0, -.3, .72), (0, 1, 0)), r=.12, bone="chest")], eyes=[((-.022, -.3, ez), (0, 1, 0)), ((.022, -.3, ez), (0, 1, 0))],
                eye_r=.0005, tex={"basecolor": 2048, "normal": 2048, "rm": 1024}, data=dict(height_m=1.72))
    ye = rig.head("L_Eye").y
    ey = [V((-.0366, ye, 1.6025)), V((.0188, ye, 1.6025))]     # read off a picture of the face
    lying_skin = lb.Skin(rig, mesh)(out["sleep"][0][48])      # before end() changes the skeleton
    d = end(arm, mesh, rig, out, "mother", spec)
    clean_cheeks(mesh, [(-.053, 1.577, .013), (-.056, 1.560, .012), (.036, 1.574, .012), (.038, 1.558, .012), (.034, 1.545, .010)])
    closed_eyes(mesh, ey, .0150, .0108)
    blanket(lying_skin)
    d["sleep_texture"] = "res://assets/characters/textures/mother_asleep_basecolor.jpg"
    d.pop("weak_spot")
    return d
