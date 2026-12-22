"""Selena and her rifle: raw Tripo GLBs -> assets/characters/selena.gltf, assets/characters/rifle.gltf, selena.json

blender -b --factory-startup -P blender/scripts/build_selena.py -- [--quick] [--strip clip1,clip2] [--no-render]
--quick: strong decimation and no export, only to look at poses.

1.70 m to the crown of the head (the hat reaches ~1.94 m), front -Y, feet on z = 0, in-place clips at 24 fps.
Clips marked *_rifle hold the rifle in both hands; for the plain ones the rifle belongs on the back (SOCKET_back).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_anim as la
import lib_render as lr
from lib_anim import smooth

ROOT = lr.ROOT
RAW = os.path.join(ROOT, "blender", "tripo", "raw")
OUT = os.path.join(ROOT, "assets", "characters")
TEX = os.path.join(OUT, "textures")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
QUICK = "--quick" in ARGS
SCALE = 1.70 / 0.845            # raw height of the crown under the hat = 0.845
TRIS = 35000
RIFLE_LEN = 0.78 * 1.70
RIFLE_TRIS = 5200
D = math.radians


def V(*a):
    return Vector(a)


def Rz(a):
    return Matrix.Rotation(D(a), 3, "Z")


def Rx(a):
    return Matrix.Rotation(D(a), 3, "X")


def Ry(a):
    return Matrix.Rotation(D(a), 3, "Y")


# ------------------------------------------------------------------ meshes
def import_raw(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(RAW, name))
    new = [o for o in bpy.data.objects if o not in before]
    for o in [o for o in new if o.name.startswith("Icosphere")]:
        new.remove(o)
        bpy.data.objects.remove(o, do_unlink=True)
    return new


def decimate(o, target, weight=None):
    """Collapse to `target` triangles; weight(vertex) in 0..1 = how much detail to keep there. Shading normals are
    copied from the full mesh, so the baked normal map still fits."""
    hi = o.copy()
    hi.data = o.data.copy()
    bm = bmesh.new()                    # glTF splits the vertices at UV seams: weld them, or the seams tear open
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5 * max(o.dimensions))
    bm.to_mesh(o.data)
    bm.free()
    bpy.context.scene.collection.objects.link(hi)
    for m in list(hi.modifiers):
        hi.modifiers.remove(m)
    bpy.context.view_layer.objects.active = o
    arm_mods = [(m.object) for m in o.modifiers if m.type == "ARMATURE"]
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    vg = None
    if weight:
        vg = o.vertex_groups.new(name="__dec")
        for v in o.data.vertices:
            vg.add([v.index], 1.0 - weight(v.co), "REPLACE")
    for _ in range(3):
        n = sum(len(p.vertices) - 2 for p in o.data.polygons)
        if n <= target * 1.02:
            break
        d = o.modifiers.new("dec", "DECIMATE")
        d.ratio = target / n
        d.use_collapse_triangulate = True
        if vg:
            d.vertex_group = "__dec"
            d.vertex_group_factor = 1.0
        bpy.ops.object.modifier_apply(modifier="dec")
    if vg:
        o.vertex_groups.remove(o.vertex_groups["__dec"])
    for p in o.data.polygons:
        p.use_smooth = True
    t = o.modifiers.new("nrm", "DATA_TRANSFER")
    t.object = hi
    t.use_loop_data = True
    t.data_types_loops = {"CUSTOM_NORMAL"}
    t.loop_mapping = "POLYINTERP_NEAREST"
    bpy.ops.object.modifier_apply(modifier="nrm")
    for a in arm_mods:
        m = o.modifiers.new("Armature", "ARMATURE")
        m.object = a
    bpy.data.objects.remove(hi, do_unlink=True)
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def save_textures(o, prefix, size, matname):
    """basecolor / rm / normal of the Tripo material as JPEG in assets/characters/textures."""
    os.makedirs(TEX, exist_ok=True)
    m = o.data.materials[0]
    m.name = matname
    for n in m.node_tree.nodes:
        if n.type != "TEX_IMAGE":
            continue
        kind = next(k for k in ("basecolor", "normal", "rm") if n.image.name.endswith(k) or k in n.image.name)
        im = n.image
        cs = im.colorspace_settings.name
        if im.size[0] > size[kind]:
            im.scale(size[kind], size[kind])
        path = os.path.join(TEX, "%s_%s.jpg" % (prefix, kind))
        im.file_format = "JPEG"
        im.filepath_raw = path
        im.save(quality=92 if kind != "rm" else 88)
        new = bpy.data.images.load(path)
        new.colorspace_settings.name = cs
        n.image = new
    return m


def build_rifle():
    o = next(x for x in import_raw("rifle.glb") if x.type == "MESH")
    s = RIFLE_LEN / 0.981
    grip = V(0, 0.375, 0.135)
    o.data.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-grip) @ o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
    n = decimate(o, 3000 if QUICK else RIFLE_TRIS)
    save_textures(o, "rifle", {"basecolor": 1024, "rm": 512, "normal": 1024}, "M_rifle")
    for a in list(o.data.color_attributes):
        o.data.color_attributes.remove(a)
    o.name = o.data.name = "WEAPON_rifle"
    marks = {"MARK_muzzle": (V(0, -0.4905, 0.203) - grip) * s, "MARK_grip": V(0, 0, 0),
             "MARK_hand_l": (V(0, 0.11, 0.138) - grip) * s, "MARK_scope": (V(0, 0.44, 0.272) - grip) * s}
    for k, p in marks.items():
        e = bpy.data.objects.new(k, None)
        e.empty_display_size = 0.05
        bpy.context.scene.collection.objects.link(e)
        e.parent = o
        e.location = p
    print("rifle tris", n, {k: tuple(round(x, 3) for x in v) for k, v in marks.items()})
    return o, marks


# ------------------------------------------------------------------ posing helpers
UPPER = ["Waist", "Spine01", "Spine02", "NeckTwist01", "NeckTwist02", "Head"]
FEET = ("L", "R")


class Selena:
    def __init__(self, rig, marks):
        self.rig = rig
        self.marks = marks
        R = rig
        self.hand = {}
        for s in "LR":
            h, m = R.head(s + "_Hand"), R.head(s + "_Mid1")
            f = (m - h).normalized()
            p = V(0, 0, -1)
            p = (p - f * p.dot(f)).normalized()
            palm = h.lerp(m, 0.62) + p * 0.032        # centre of a closed fist
            self.hand[s] = (f, p, palm)

    def side(self, s):
        return 1.0 if s == "L" else -1.0       # her left is +X

    def curl(self, pose, s, amount=1.0, thumb=1.0, index=1.0):
        """Closes the fingers (they are straight in every Tripo clip)."""
        f, p, _ = self.hand[s]
        ax = f.cross(p)
        for fn in ("Index", "Mid", "Ring", "Pinky"):
            k = amount * (index if fn == "Index" else 1.0)
            for i, a in ((1, 62), (2, 78), (3, 45)):
                self.turn(pose, "%s_%s%d" % (s, fn, i), ax, a * k)
        for i, a in ((1, 22), (2, 28), (3, 30)):
            self.turn(pose, "%s_Thumb%d" % (s, i), ax, a * thumb)

    def turn(self, pose, b, axis, deg):
        r = self.rig.R[b].to_3x3()
        pose[b] = (r.inverted() @ Matrix.Rotation(D(deg), 3, axis) @ r).to_4x4()

    def hand_to(self, pose, M, s, point, f, p, pole):
        """Puts the closed fist at `point`: fingers along f, palm facing p."""
        f0, p0, c0 = self.hand[s]
        q = la.frame(f, p) @ la.frame(f0, p0).transposed()
        wrist = point - q @ (c0 - self.rig.head(s + "_Hand"))
        miss = self.rig.ik2(pose, M, s + "_Upperarm", s + "_Forearm", s + "_Hand", wrist, pole, q, rest_pole=V(0, 1, 0))
        self.untwist(pose, M, s)
        return miss

    def untwist(self, pose, M, s):
        """Spreads the twist of the hand over the two forearm twist bones."""
        rig = self.rig
        fa = rig.delta(M, s + "_Forearm").to_3x3()
        ha = rig.delta(M, s + "_Hand").to_3x3()
        axis0 = (rig.head(s + "_Hand") - rig.head(s + "_Forearm")).normalized()
        q = (fa.transposed() @ ha).to_quaternion()
        tw = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(axis0), q.w)
        tw = (tw + math.pi) % (2 * math.pi) - math.pi
        self.tw = getattr(self, "tw", {})
        self.tw[s] = round(math.degrees(tw))
        self.turn(pose, s + "_ForearmTwist01", axis0, math.degrees(tw) * 0.45)
        self.turn(pose, s + "_ForearmTwist02", axis0, math.degrees(tw) * 0.45)
        rig.refk(pose, M, s + "_ForearmTwist01")

    def foot_to(self, pose, M, s, ankle, yaw=0.0, pitch=0.0, pole=None):
        """Ankle at `ankle`, sole flat (plus yaw about Z and pitch, heel up = positive)."""
        q = Rz(yaw) @ Rx(-pitch) @ self.flat[s]
        pole = pole or (Rz(yaw) @ V(0, -1, 0))
        miss = self.rig.ik2(pose, M, s + "_Thigh", s + "_Calf", s + "_Foot", ankle, pole, q)
        pose[s + "_ToeBase"] = Matrix.Identity(4)
        self.rig.refk(pose, M, s + "_Foot")
        return miss

    def rifle(self, pose, M, W, left=True, lpoint=None):
        """Both hands on the rifle whose matrix is W."""
        r = W.to_3x3()
        miss = self.hand_to(pose, M, "R", W @ V(0.0, 0.0, 0.0), r @ V(0.30, -0.90, -0.12), r @ V(0.90, 0.30, 0.10),
                            r @ V(-0.75, 0.35, -0.75))
        self.curl(pose, "R", 0.95, 0.9, 0.55)
        ml = 0.0
        if left:
            lp = lpoint or self.marks["MARK_hand_l"]
            for k in range(28):                # slide the hand back along the stock until the arm reaches it
                q = W @ V(lp.x, lp.y * (1 - 0.02 * k), lp.z) + r @ V(0, 0, -0.012)
                ml = self.hand_to(pose, M, "L", q, r @ V(-0.70, -0.68, 0.20), r @ V(-0.50, 0.25, 0.83), r @ V(0.55, 0.2, -0.85))
                if ml < 0.012:
                    break
            self.curl(pose, "L", 0.72, 0.9)
        self.rig.refk(pose, M, "R_Hand")
        self.rig.refk(pose, M, "L_Hand")
        self.miss = (round(miss, 3), round(ml, 3))
        return max(miss, ml)


def wmat(pos, yaw=0.0, pitch=0.0, roll=0.0):
    """Rifle matrix: barrel along -Y turned by yaw (left +) and pitch (up +)."""
    m = (Rz(yaw) @ Rx(-pitch) @ Ry(roll)).to_4x4()
    m.translation = pos
    return m


# ------------------------------------------------------------------ main
def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = la.FPS
    objs = import_raw("selena_rigged.glb")
    arm = next(o for o in objs if o.type == "ARMATURE")
    body = next(o for o in objs if o.type == "MESH")
    for o in objs:
        if o not in (arm, body):
            bpy.data.objects.remove(o, do_unlink=True)
    rig = la.Rig(arm)
    old = la.snapshot(rig)
    names = {"idle": "idle", "walk": "walk", "run": "run", "A person": "aim_fire", "shoot": "shoot", "hurt": "sit_hurt",
             "jump_down": "jump_down", "fall": "death", "defeat_02": "defeat", "cast_a_spell": "cast",
             "victory_celebration": "joy"}
    raw = {}
    for act in list(bpy.data.actions):
        key = next((v for k, v in names.items() if act.name == k or (k == "A person" and act.name.startswith(k))), None)
        if key is None:
            continue
        n = int(round(act.frame_range[1]))
        raw[key] = [rig.sample(act, f * act.frame_range[1] / n) for f in range(n + 1)]
    arm.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()

    # orientation, scale, origin between the feet
    c = (old.head("L_Foot") + old.head("R_Foot") + old.head("L_ToeBase") + old.head("R_ToeBase")) / 4
    zmin = min(v.co.z for v in body.data.vertices)
    T = Matrix.Scale(SCALE, 4) @ Matrix.Rotation(D(-90), 4, "Z") @ Matrix.Translation(V(-c.x, -c.y, -zmin))
    la.transform_rig(arm, [body], T)
    rig.refresh()
    clips = {k: la.convert_samples(old, rig, T, v) for k, v in raw.items()}
    print("rest height with hat", round(max(v.co.z for v in body.data.vertices), 3))

    # --- mesh
    head = rig.head("Head")
    eye = (rig.head("L_Eye") + rig.head("R_Eye")) / 2

    def keep(p):
        if abs(p.x - eye.x) < 0.16 and p.z > head.z - 0.06 and p.z < eye.z + 0.16 and p.y < eye.y + 0.05:
            return 0.93                 # face
        if p.z > eye.z + 0.08:
            return 0.45                 # hat
        if abs(p.x) > 1.15 * rig.head("L_Hand").x:
            return 0.55                 # fingers
        return 0.15
    tris = decimate(body, 12000 if QUICK else TRIS, keep)
    save_textures(body, "selena", {"basecolor": 2048, "rm": 1024, "normal": 2048}, "M_selena")
    for a in list(body.data.color_attributes):
        body.data.color_attributes.remove(a)
    body.name = body.data.name = "selena_body"
    arm.name = arm.data.name = "selena_rig"
    print("selena tris", tris)
    rifle, marks = build_rifle()
    S = Selena(rig, marks)
    # soles are flat on the ground in the rest pose: only the toe-out angle is taken away
    M0 = rig.fk(clips["idle"][0])
    S.flat = {}
    ankle_z = {}
    for s in "LR":
        toe = rig.head(s + "_ToeBase") - rig.head(s + "_Foot")
        S.flat[s] = Rz(-math.degrees(math.atan2(toe.x, -toe.y)))
        ankle_z[s] = rig.head(s + "_Foot").z - 0.004
    make = {}

    def in_place(poses, loop):
        """Removes the constant horizontal velocity of the hip."""
        P = [rig.fk(p)["Hip"].translation for p in poses]
        n = len(poses) - 1
        d = P[-1] - P[0]
        mean = sum(((P[i] - d * i / n) for i in range(n)), V(0, 0, 0)) / n
        out = []
        for i, p in enumerate(poses):
            M = rig.fk(p)
            off = V(-d.x * i / n - mean.x, -d.y * i / n - mean.y, 0) if loop else V(P[0].x - P[i].x, P[0].y - P[i].y, 0)
            out.append(shift(p, off))
        return out[:-1] if loop else out, -d.y / n * la.FPS

    def shift(p, off):
        q = dict(p)
        r = rig.R["Hip"].to_3x3()
        par = rig.fk(p)["BoneRoot"].to_3x3()
        m = (par @ rig.rel["Hip"].to_3x3()).inverted() @ off
        b = q["Hip"].copy()
        b.translation = b.translation + m
        q["Hip"] = b
        return q

    def hip_at(p, M, v, q=None):
        """Hip at armature position v with delta rotation q."""
        m = ((q or Matrix.Identity(3)) @ rig.R["Hip"].to_3x3()).to_4x4()
        m.translation = v
        rig.set_matrix(p, M, "Hip", m, keep_loc=False)
        rig.refk(p, M, "Hip")

    def relax(p, k=0.35):
        for s in "LR":
            S.curl(p, s, k, 0.4)
        return p

    # ---------------------------------------------------------- plain clips (rifle on the back)
    make["idle"] = ([relax(p) for p in clips["idle"][:-1]], True)
    w, vw = in_place(clips["walk"], True)
    make["walk"] = ([relax(p) for p in w], True)
    r, vr = in_place(clips["run"], True)
    make["run"] = ([relax(p, 0.8) for p in r], True)
    make["cast"] = ([relax(p, 0.3) for p in clips["cast"]], False)
    make["joy"] = ([relax(p) for p in clips["joy"]], False)
    make["defeat"] = ([relax(p) for p in clips["defeat"]], False)
    make["sit_hurt"] = ([relax(p) for p in clips["sit_hurt"][:120]], False)
    make["death"] = ([relax(p) for p in clips["death"]], False)

    # jump_down of the raw clip starts on a 0.9 m high platform: cut into take-off, air loop and landing. The game moves
    # the body in the air, so the height above the supporting foot is kept and the platform / flight is removed.
    jd = clips["jump_down"]
    soles = []
    for p in jd:
        M = rig.fk(p)
        soles.append(min((rig.delta(M, s + "_" + b) @ rig.head(s + "_" + b)).z - rig.head(s + "_" + b).z
                         for s in "LR" for b in ("ToeBase", "Foot")))
    hip = [rig.fk(p)["Hip"].translation for p in jd]
    base = min(soles[-10:])

    def local(i):
        off = V(-hip[i].x, -hip[i].y, -(soles[i] - base))
        return relax(shift(jd[i], off), 0.5)
    n = len(jd)
    top = max(range(n), key=lambda i: hip[i].z)
    land = next(i for i in range(top, n) if soles[i] - base < 0.03)
    crouch = min(range(10, top), key=lambda i: hip[i].z)
    print("jump_down: frames", n, "crouch", crouch, "top", top, "land", land)
    make["jump"] = ([local(i) for i in range(crouch - 1, top + 1)], False)
    air = [local(i) for i in range(top, land)]
    a0, a1 = air[len(air) // 3], air[min(len(air) - 1, len(air) * 2 // 3)]
    make["fall"] = ([la.mix_pose(a0, a1, 0.68 - 0.14 * math.cos(2 * math.pi * i / 24)) for i in range(24)], True)
    # landing: from the fall pose to contact, feet planted afterwards
    make["jump_down"] = ([la.mix_pose(make["fall"][0][0], local(land), smooth(i / 3)) for i in range(3)] +
                         [local(i) for i in range(land, n)], False)

    # ---------------------------------------------------------- rifle poses
    idle0 = clips["idle"][0]

    def stance(hip_pos, hip_yaw, feet, lean=0.0):
        p = {}
        M = rig.fk(p)
        hip_at(p, M, hip_pos, Rz(hip_yaw))
        ms = 0
        for s, (x, y, yaw) in feet.items():
            ms = max(ms, S.foot_to(p, M, s, V(x, y, ankle_z[s]), yaw))
        if ms > 0.005:
            print("  stance out of reach", round(ms, 3))
        return p

    hz = rig.fk(idle0)["Hip"].translation.z
    aim_feet = {"L": (0.10, -0.17, 8), "R": (-0.12, 0.17, -42)}
    aim_hip = V(0.0, 0.0, hz - 0.035)
    aim_legs = stance(aim_hip, -28, aim_feet)
    ready_legs = stance(V(0.0, 0.0, hz - 0.012), -14, {"L": (0.09, -0.08, 8), "R": (-0.10, 0.10, -30)})

    def torso(p, M, waist, chest, neck, hd):
        """World rotations (yaw, pitch forward, roll to her right) of the upper body."""
        def q(t):
            return Rz(t[0]) @ Rx(t[1]) @ Ry(t[2])
        rig.set_world_rot(p, M, "Waist", q(waist))
        rig.refk(p, M, "Spine01")
        rig.set_world_rot(p, M, "Spine01", q([(a + b) / 2 for a, b in zip(waist, chest)]))
        rig.refk(p, M, "Spine02")
        rig.set_world_rot(p, M, "Spine02", q(chest))
        rig.refk(p, M, "Spine02")
        rig.set_world_rot(p, M, "NeckTwist01", q([a * 0.6 + b * 0.4 for a, b in zip(chest, hd)]))
        rig.refk(p, M, "NeckTwist02")
        rig.set_world_rot(p, M, "NeckTwist02", q(neck))
        rig.refk(p, M, "Head")
        rig.set_world_rot(p, M, "Head", q(hd))
        rig.refk(p, M, "Spine02")

    def shoulders(p, M, rf=0.0, lf=0.0, up=0.0):
        """Clavicles: forward / up in degrees."""
        for s, k in (("R", rf), ("L", lf)):
            sg = S.side(s)
            r3 = rig.R[s + "_Clavicle"].to_3x3()
            m = Rz(-sg * k) @ Ry(-sg * up)
            p[s + "_Clavicle"] = (r3.inverted() @ m @ r3).to_4x4()
            rig.refk(p, M, s + "_Clavicle")

    AIM_T = ((-34, 4, 0), (-40, 7, 0), (-20, 10, 6), (-6, 9, 11))
    READY_T = ((-16, 1, 0), (-20, 2, 0), (-10, 3, 0), (-2, 3, 0))

    def aim_pose(legs, W=None, t=AIM_T, dz=0.0, kick=0.0):
        p = dict(legs)
        M = rig.fk(p)
        t = [list(x) for x in t]
        t[1][1] -= 5 * kick
        t[2][1] -= 5 * kick
        t[3][1] -= 6 * kick
        torso(p, M, *t)
        shoulders(p, M, 14, 22, 4)
        eye_r = rig.delta(M, "Head") @ rig.head("R_Eye")
        if W is None:
            sc = marks["MARK_scope"]
            W = wmat(V(eye_r.x, eye_r.y - 0.045 - sc.y, eye_r.z - sc.z))
            W.translation.z = max(W.translation.z, 0)
        if kick:
            W = W @ wmat(V(0, 0.055 * kick, 0.012 * kick), 0, 5.5 * kick)
        miss = S.rifle(p, M, W)
        return p, W, miss

    aim, W_aim, miss = aim_pose(aim_legs)
    print("aim: reach miss", S.miss, "forearm twist", S.tw, "rifle at", [round(x, 3) for x in W_aim.translation])
    M_aim = rig.fk(aim)
    SOCK = M_aim["R_Hand"].inverted() @ W_aim

    # low ready: rifle across the body, muzzle down-left
    def ready_pose(legs, sway=0.0, W=None, t=READY_T):
        p = dict(legs)
        M = rig.fk(p)
        torso(p, M, *t)
        shoulders(p, M, 8, 16, 0)
        if W is None:
            ch = rig.delta(M, "Spine02") @ rig.head("Spine02")
            W = wmat(ch + V(-0.18, -0.225, -0.10 + 0.004 * sway), 60, -24 + 0.6 * sway, -8)
        # the left hand holds closer to the body than when aiming
        miss = S.rifle(p, M, W, lpoint=marks["MARK_hand_l"] * 0.80)
        return p, W, miss

    ready, W_ready, miss = ready_pose(ready_legs)
    print("ready: reach miss", S.miss, S.tw)

    legs_only = [b for b in rig.order if b not in set(UPPER + rig.children("Waist"))]

    def strip_upper(p):
        return {b: p[b] for b in legs_only if b in p}

    def breathe(i, n, k=1.0):
        return k * math.sin(2 * math.pi * i / n)

    N = 72
    seq = []
    for i in range(N):
        b = breathe(i, N)
        t = [list(x) for x in READY_T]
        t[1][1] += 0.8 * b
        t[3][0] += 6 * math.sin(2 * math.pi * i / N)
        seq.append(ready_pose(ready_legs, b, t=t)[0])
    make["idle_rifle"] = (seq, True)
    seq = []
    for i in range(N):
        b = breathe(i, N)
        t = [list(x) for x in AIM_T]
        t[1][1] += 0.5 * b
        seq.append(aim_pose(aim_legs, t=t)[0])
    make["aim"] = (seq, True)

    def overlay(poses, kind, yaw_k=0.35, loop=True):
        """Lower body of a clip + rifle upper body that keeps a part of the clip's chest swing."""
        out = []
        Y = []
        for p in poses:
            d = rig.delta(rig.fk(p), "Spine02").to_3x3() @ V(0, -1, 0)
            Y.append(math.degrees(math.atan2(d.x, -d.y)))
        ym = sum(Y) / len(Y)
        worst = 0
        for p, y in zip(poses, Y):
            k = (y - ym) * yaw_k
            t = [list(x) for x in (AIM_T if kind == "aim" else READY_T)]
            lean = {"run": 9, "walk": 2}.get(kind, 0)
            for a, f in zip(t, (0.6, 1, 0.5, 0.0)):
                a[0] += k * f
                a[1] += lean * (1 if a is not t[3] else 0.4)
            if kind == "aim":
                q, _, m = aim_pose(strip_upper(p), t=t)
            else:
                q, _, m = ready_pose(strip_upper(p), t=t)
            worst = max(worst, m)
            out.append(q)
        print("  overlay", kind, "reach miss", round(worst, 3))
        return out

    walk0, run0 = make["walk"][0], make["run"][0]
    make["walk_rifle"] = (overlay(walk0, "walk"), True)
    make["run_rifle"] = (overlay(run0, "run", 0.6), True)
    make["aim_walk"] = (overlay(walk0, "aim", 0.15), True)
    make["jump_rifle"] = (overlay(make["jump"][0], "ready", 0), False)
    make["fall_rifle"] = (overlay(make["fall"][0], "ready", 0), True)
    make["jump_down_rifle"] = (overlay(make["jump_down"][0], "ready", 0), False)

    # shot: 0.5 s from the aim pose and back, kick after 1 frame
    def kick_curve(i):
        return 0.0 if i == 0 else (1.0 if i == 2 else (0.75 if i == 1 else math.exp(-(i - 2) / 2.6)))
    make["shoot"] = ([aim_pose(aim_legs, kick=kick_curve(i) if i < 12 else 0.0)[0] for i in range(13)], False)
    # recoil: the same kick as a difference to the first frame of `aim`, for an Add2 node (first frame = rest pose)
    rec = []
    for p in make["shoot"][0]:
        q = {}
        for b in UPPER + rig.children("Waist"):
            if b in p or b in aim:
                q[b] = aim.get(b, la.I4).inverted() @ p.get(b, la.I4)
        rec.append(q)
    make["recoil"] = (rec, False)

    # aim_fire: the long text-to-motion clip (aim - shot - turn aside, muzzle up - aim again): its torso turns are
    # added to the aim pose and the hands are put on the rifle.
    src = clips["aim_fire"]
    ref = rig.fk(src[-1])
    refq = {b: rig.delta(ref, b).to_quaternion() for b in ("Waist", "Spine01", "Spine02", "Head")}
    seq = []
    worst = 0
    nf = len(src)
    for i, p in enumerate(src):
        Ms = rig.fk(p)
        blend = smooth(i / 8) * smooth((nf - 1 - i) / 8)
        q = dict(aim_legs)
        M = rig.fk(q)
        t = AIM_T
        torso(q, M, *t)
        for b in ("Waist", "Spine01", "Spine02", "Head"):
            dq = rig.delta(Ms, b).to_quaternion() @ refq[b].inverted()
            dq = Quaternion().slerp(dq, 0.62 * blend)
            rig.set_world_rot(q, M, b, dq.to_matrix() @ rig.delta(M, b).to_3x3())
            rig.refk(q, M, b)
        shoulders(q, M, 14, 22, 4)
        # rifle follows the chest
        Mb = rig.fk(aim)
        dch = rig.delta(M, "Spine02") @ rig.delta(Mb, "Spine02").inverted()
        ax = dch.to_3x3() @ V(0, -1, 0)
        yaw = math.degrees(math.atan2(ax.x, -ax.y))
        piv = rig.head("Spine02")
        c0, c1 = rig.delta(Mb, "Spine02") @ piv, rig.delta(M, "Spine02") @ piv
        W = Matrix.Translation(c1) @ Rz(yaw).to_4x4() @ Matrix.Translation(-c0) @ W_aim
        k = kick_curve(i - 6) if i >= 6 else 0.0
        if k > 0.02:
            W = W @ wmat(V(0, 0.055 * k, 0.012 * k), 0, 5.5 * k)
        up = smooth((i - 18) / 10) * smooth((66 - i) / 12)       # muzzle up while she turns aside
        W = W @ wmat(V(0.0, 0.03 * up, -0.05 * up), 0, 20 * up)
        worst = max(worst, S.rifle(q, M, W))
        seq.append(q)
    print("aim_fire: reach miss", round(worst, 3))
    make["aim_fire"] = (seq, False)

    # hurt: stagger of 0.55 s, feet planted
    def hurt(legs_hip, feet, hip_yaw, upper):
        out = []
        for i in range(14):
            u = i / 13
            k = math.sin(math.pi * min(1, u * 1.0) ** 0.55) ** 1.2 if 0 < u < 1 else 0.0
            p = stance(legs_hip + V(-0.015, 0.055, -0.06) * k, hip_yaw - 6 * k, feet)
            out.append(upper(p, k))
        return out

    def hurt_rifle(p, k):
        t = [list(x) for x in READY_T]
        t[0][1] -= 6 * k
        t[1][1] -= 15 * k
        t[1][0] -= 14 * k
        t[2][1] += 4 * k
        t[3][1] += 16 * k
        t[3][2] += 10 * k
        return ready_pose(p, t=t)[0]

    ifeet = {}
    for s in "LR":
        d = rig.delta(M0, s + "_Foot")
        pt = d @ rig.head(s + "_Foot")
        toe = d @ rig.head(s + "_ToeBase") - pt
        ifeet[s] = (pt.x, pt.y, math.degrees(math.atan2(toe.x, -toe.y)))
    ih = M0["Hip"].translation

    def hurt_plain(p, k):
        q = dict(idle0)
        relax(q, 0.35 + 0.4 * k)
        for b, m in p.items():
            q[b] = m
        ex = {"Waist": rig.rot("Waist", D(-7 * k), 0, D(-6 * k)), "Spine01": rig.rot("Spine01", D(-6 * k), 0, D(-6 * k)),
              "Spine02": rig.rot("Spine02", D(-5 * k)), "Head": rig.rot("Head", D(18 * k), D(8 * k)),
              "L_Upperarm": rig.rot("L_Upperarm", D(-14 * k), D(-20 * k)), "R_Upperarm": rig.rot("R_Upperarm", D(-14 * k), D(20 * k)),
              "L_Forearm": rig.rot("L_Forearm", 0, 0, D(-40 * k)), "R_Forearm": rig.rot("R_Forearm", 0, 0, D(40 * k))}
        return la.add_pose(q, ex)
    make["hurt"] = (hurt(ih.copy(), ifeet, 0, hurt_plain), False)
    make["hurt_rifle"] = (hurt(V(0, 0, hz - 0.012), {"L": (0.09, -0.08, 8), "R": (-0.10, 0.10, -30)}, -14, hurt_rifle), False)

    # ---------------------------------------------------------- bake
    order = ["idle", "walk", "run", "idle_rifle", "walk_rifle", "run_rifle", "aim", "aim_walk", "aim_fire", "shoot", "recoil",
             "jump", "fall", "jump_down", "jump_rifle", "fall_rifle", "jump_down_rifle", "hurt", "hurt_rifle", "death",
             "cast", "joy", "defeat", "sit_hurt"]
    acts = []
    info = {}
    # soles: the lowest skin points of each foot in the rest pose
    sole = {}
    for s in "LR":
        for b in ("Foot", "ToeBase"):
            sole[s + b] = (s + "_" + b, rig.head(s + "_" + b))
    for k in order:
        poses, loop = make[k]
        acts.append(rig.bake(k, poses, loop))
        info[k] = {"length": round((len(poses) - (0 if loop else 1)) / la.FPS, 3), "loop": loop}
    for k, v in (("walk", vw), ("run", vr), ("walk_rifle", vw), ("run_rifle", vr), ("aim_walk", vw)):
        info[k]["speed"] = round(v, 2)
        info[k]["foot_slide_m"] = round(la.slide(rig, make[k][0], sole, v), 3)
        print("slide", k, info[k])
    for k in ("idle", "idle_rifle", "aim", "aim_fire", "shoot", "hurt", "hurt_rifle"):
        info[k]["foot_slide_m"] = round(la.slide(rig, make[k][0], {a: b for a, b in sole.items()}, 0.0), 3)
        print("slide", k, info[k])

    # ---------------------------------------------------------- sockets
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()

    def socket(name, bone, m):
        e = bpy.data.objects.new(name, None)
        e.empty_display_size = 0.08
        bpy.context.scene.collection.objects.link(e)
        e.parent = arm
        e.parent_type = "BONE"
        e.parent_bone = bone
        bpy.context.view_layer.update()
        e.matrix_world = arm.matrix_world @ rig.R[bone] @ m
        bpy.context.view_layer.update()
        return e
    hand = socket("SOCKET_hand", "R_Hand", SOCK)
    # back: slung diagonally, barrel up past the left shoulder and under the hat brim, scope away from the back
    ch = rig.head("Spine02")
    back_rot = (la.frame(V(0.74, 0.03, 0.67), V(0, 1, 0)))           # columns: barrel, scope up, side
    b, u, sd = back_rot.col[0], back_rot.col[1], back_rot.col[2]
    m3 = Matrix((u.cross(b) * -1, -b, u)).transposed()
    if m3.determinant() < 0:
        m3.col[0] = -m3.col[0]
    Wb = m3.to_4x4()
    Wb.translation = ch + V(-0.36, 0.24, -0.36)
    back = socket("SOCKET_back", "Spine02", rig.Ri["Spine02"] @ Wb)
    rifle.parent = hand
    rifle.matrix_parent_inverse = Matrix.Identity(4)
    rifle.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()

    rig.nla(acts)
    total = sum(len(p.vertices) - 2 for p in body.data.polygons)
    data = {
        "_note": "written by blender/scripts/build_selena.py. Positions are Godot local coordinates (metres).",
        "height_crown": 1.70, "height_hat": round(max(v.co.z for v in body.data.vertices), 3), "tris": total,
        "eye_height": round(eye.z, 3), "capsule": {"radius": 0.32, "height": 1.75}, "clips": info,
        "upper_body_bones": UPPER + [b for b in rig.children("Waist") if b not in UPPER],
        "sockets": {}, "rifle": {k: [round(v.x, 4), round(v.z, 4), round(-v.y, 4)] for k, v in marks.items()}}
    C = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
    for e, bone in ((hand, "R_Hand"), (back, "Spine02")):
        m = rig.Ri[bone] @ e.matrix_world
        # bone axes in glTF are the Blender ones turned like the scene; the node itself is exported in the glTF too
        data["sockets"][e.name] = {"bone": bone, "position": [round(x, 4) for x in m.translation],
                                   "quaternion_xyzw": [round(x, 4) for x in (*[getattr(m.to_quaternion(), a) for a in "xyzw"],)]}
    if not QUICK:
        os.makedirs(OUT, exist_ok=True)
        la.export_gltf(os.path.join(OUT, "selena.gltf"), arm)
        json.dump(data, open(os.path.join(OUT, "selena.json"), "w"), indent=1)
        # the rifle alone, for the wall bracket and pick-ups
        rifle.parent = None
        rifle.matrix_world = Matrix.Identity(4)
        bpy.ops.object.select_all(action="DESELECT")
        for o in [rifle] + list(rifle.children):
            o.select_set(True)
        bpy.context.view_layer.objects.active = rifle
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "rifle.gltf"), export_format="GLTF_SEPARATE", use_selection=True,
                                  export_animations=False, export_keep_originals=True, export_yup=True)
        rifle.parent = hand
        rifle.matrix_basis = Matrix.Identity(4)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", "selena_reskin.blend"), compress=True)
    low = {k: min((rig.delta(rig.fk(p), s + "_ToeBase") @ V(rig.head(s + "_ToeBase").x, rig.head(s + "_ToeBase").y, 0)).z
                  for p in make[k][0] for s in "LR") for k in order if k != "recoil"}
    print("lowest sole height", {k: round(v, 3) for k, v in low.items()})
    print("DONE selena")


if __name__ == "__main__":
    main()
