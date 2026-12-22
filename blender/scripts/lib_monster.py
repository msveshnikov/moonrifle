"""Shared steps for the beasts and bosses of the thicket, the swamp and the Heart (build_monsters.py).

A raw Tripo GLB is loaded, turned to the front -Y and scaled; the clips are posed on the full Tripo skeleton; `condense`
then merges twist, finger and helper bones into a small game skeleton and carries the clips over.
"""
import json
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import build_selena as bs
import lib_anim as la
import lib_beast as lb
import lib_render as lr
from build_creatures import bvh_of, save_mask, save_textures, socket
from lib_anim import smooth

ROOT = lr.ROOT
RAW = os.path.join(ROOT, "blender", "tripo", "raw")
OUT = os.path.join(ROOT, "assets", "characters")
D = math.radians
V = Vector
I4 = la.I4


def load(name, clips=None):
    """-> armature (or None), mesh, rig, {short name: poses at 24 fps}. clips: {short: beginning of the action name}."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = la.FPS
    objs = bs.import_raw(name)
    arm = next((o for o in objs if o.type == "ARMATURE"), None)
    mesh = max((o for o in objs if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    mw = mesh.matrix_world.copy()
    if arm is None:
        mesh.parent = None
        mesh.matrix_world = Matrix.Identity(4)
        mesh.data.transform(mw)
    for o in objs:
        if o not in (arm, mesh):
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(mesh.data.color_attributes):
        mesh.data.color_attributes.remove(a)
    if arm is None:
        return None, mesh, None, {}
    for b in arm.data.bones:
        b.name = b.name.split("::")[-1]
    rig = la.Rig(arm)
    out = {}
    for short, start in (clips or {}).items():
        act = next((a for a in bpy.data.actions if a.name == start or (" " in start and a.name.startswith(start))), None)
        assert act is not None, (name, start, [a.name for a in bpy.data.actions])
        n = int(round(act.frame_range[1]))
        out[short] = [rig.sample(act, f * act.frame_range[1] / n) for f in range(n + 1)]
    arm.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    return arm, mesh, rig, out


def stand(arm, mesh, rig, scale, origin, clips, yaw=-90, up=0.0):
    """Raw front +X -> front -Y, `origin` (raw x, y) -> 0, the lowest point -> z 0. up: first raises the raw nose by that many degrees."""
    P = Matrix.Rotation(D(-up), 4, "Y") @ Matrix.Translation(V((-origin[0], -origin[1], 0)))
    zmin = min((P @ v.co).z for v in mesh.data.vertices)
    T = Matrix.Scale(scale, 4) @ Matrix.Rotation(D(yaw), 4, "Z") @ Matrix.Translation(V((0, 0, -zmin))) @ P
    if arm is None:
        mesh.data.transform(T)
        return T, {}
    old = la.snapshot(rig)
    la.transform_rig(arm, [mesh], T)
    rig.refresh()
    return T, {k: la.convert_samples(old, rig, T, v) for k, v in clips.items()}


def weights(mesh):
    me = mesh.data
    names = [g.name for g in mesh.vertex_groups]
    W = np.zeros((len(me.vertices), len(names)), np.float32)
    for v in me.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    return names, W


def set_weights(mesh, names, W, limit=4):
    k = np.argsort(-W, axis=1)[:, :limit]
    Z = np.zeros_like(W)
    np.put_along_axis(Z, k, np.take_along_axis(W, k, 1), 1)
    Z[Z < 0.01] = 0
    Z /= np.maximum(Z.sum(1, keepdims=True), 1e-9)
    mesh.vertex_groups.clear()
    for j, n in enumerate(names):
        g = mesh.vertex_groups.new(name=n)
        for i in np.nonzero(Z[:, j])[0]:
            g.add([int(i)], float(Z[i, j]), "REPLACE")


def smooth_weights(mesh, W, n=2, k=0.5, mask=None):
    """Averages the weights over the edges (works on the welded mesh)."""
    e = np.array([x.vertices[:] for x in mesh.data.edges])
    for _ in range(n):
        S = np.zeros_like(W)
        c = np.zeros(len(W), np.float32)
        np.add.at(S, e[:, 0], W[e[:, 1]])
        np.add.at(S, e[:, 1], W[e[:, 0]])
        np.add.at(c, e[:, 0], 1)
        np.add.at(c, e[:, 1], 1)
        A = S / np.maximum(c, 1)[:, None]
        m = k if mask is None else (k * mask)[:, None]
        W = W * (1 - m) + A * m
    return W


def condense(arm, mesh, rig, names, parents=None, extra=None, repaint=None):
    """names: {old bone: new name}; bones that are not listed go to the nearest listed ancestor (or to the first bone).
    parents: {new: new parent}; extra: {new: (head, tail, parent)} bones without an old one; repaint(names, W, P) -> W.
    -> the new rig and a function that carries poses over."""
    old = la.snapshot(rig)
    first = {}
    target = {}
    for b in old.order:
        p = old.parent[b]
        target[b] = names.get(b) or (target[p] if p else next(iter(names.values())))
        if b in names:
            first.setdefault(names[b], b)
    par = {}
    for n, b in first.items():
        p = old.parent[b]
        while p and target[p] == n:
            p = old.parent[p]
        par[n] = target[p] if p else None
    par.update(parents or {})
    seg = {n: (old.head(b).copy(), (old.R[b] @ V((0, max(0.02, arm.data.bones[b].length), 0))).copy(), old.R[b].copy()) for n, b in first.items()}
    vn, W = weights(mesh)
    new = list(first) + list(extra or {})
    U = np.zeros((len(W), len(new)), np.float32)
    for j, g in enumerate(vn):
        if g in target:
            U[:, new.index(target[g])] += W[:, j]
    P = np.array([v.co[:] for v in mesh.data.vertices])
    if repaint:
        U = repaint(new, U, P)
    set_weights(mesh, new, U)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for b in list(eb):
        eb.remove(b)
    for n, (h, t, m) in seg.items():
        b = eb.new(n)
        b.head, b.tail = h, t
        b.matrix = m
        b.length = max(0.02, (t - h).length)
    for n, (h, t, p) in (extra or {}).items():
        b = eb.new(n)
        b.head, b.tail = h, t
        par[n] = p
    for n in new:
        if par[n]:
            eb[n].parent = eb[par[n]]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    rig2 = la.Rig(arm)

    def conv(poses):
        out = []
        for p in poses:
            M = old.fk(p)
            N = {}
            for b in rig2.order:
                q = rig2.parent[b]
                if b in first:
                    m = M[first[b]] @ old.Ri[first[b]] @ rig2.R[b]
                    N[b] = Matrix.LocRotScale(m.translation, m.to_quaternion(), None)
                else:
                    N[b] = N[q] @ rig2.rel[b]
            out.append(rig2.from_matrices(N))
        return out
    return rig2, conv


def new_armature(name, bones):
    """bones: {name: (head, tail, parent)} in order."""
    a = bpy.data.armatures.new(name)
    o = bpy.data.objects.new(name, a)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t, p) in bones.items():
        b = a.edit_bones.new(n)
        b.head, b.tail = V(h), V(t)
        if p:
            b.parent = a.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in o.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return o


def bind(mesh, arm):
    mesh.parent = arm
    m = mesh.modifiers.new("Armature", "ARMATURE")
    m.object = arm


def capsule_weights(P, bones, power=4.0, soft=0.0):
    """Weights from the distance to the bone segments. bones: {name: (head, tail, radius factor)}."""
    names = list(bones)
    d = np.zeros((len(P), len(names)), np.float32)
    for j, n in enumerate(names):
        a, b, r = bones[n]
        a, b = np.array(a[:]), np.array(b[:])
        ab = b - a
        t = np.clip(((P - a) @ ab) / max(1e-9, ab @ ab), 0, 1)
        d[:, j] = np.linalg.norm(P - a - t[:, None] * ab, axis=1) / r + soft
    w = 1.0 / np.maximum(d, 1e-4) ** power
    return names, w / w.sum(1, keepdims=True)


# ------------------------------------------------------------------ poses of the human-like ones
class Body:
    """Helpers on the full Tripo biped skeleton."""

    def __init__(self, rig, mesh):
        self.rig = rig
        self.skin = lb.Skin(rig, mesh)
        self.root = rig.order[0]

    def shift(self, p, off):
        rig = self.rig
        q = dict(p)
        par = rig.fk(p)[rig.parent["Hip"]].to_3x3()
        m = (par @ rig.rel["Hip"].to_3x3()).inverted() @ V(off)
        b = q.get("Hip", I4).copy()
        b.translation = b.translation + m
        q["Hip"] = b
        return q

    def turn(self, p, R3, pivot=(0, 0, 0)):
        """Turns the whole body about a point."""
        rig = self.rig
        q = dict(p)
        M = rig.fk(p)
        T = Matrix.Translation(V(pivot)) @ R3.to_4x4() @ Matrix.Translation(-V(pivot))
        m = T @ M["Hip"]
        rig.set_matrix(q, M, "Hip", m, keep_loc=False)
        return q

    def hip(self, p):
        return self.rig.fk(p)["Hip"].translation

    def in_place(self, poses, loop=True):
        P = [self.hip(p) for p in poses]
        n = len(poses) - 1
        d = P[-1] - P[0]
        mean = sum(((P[i] - d * i / n) for i in range(n)), V((0, 0, 0))) / n
        out = [self.shift(p, V((-d.x * i / n - mean.x, -d.y * i / n - mean.y, 0))) for i, p in enumerate(poses)]
        return (out[:-1] if loop else out), -d.y / n * la.FPS

    def anchor(self, poses, k=1.0):
        """Takes the drift of a standing clip away: the hip starts and ends at the same place."""
        P = [self.hip(p) for p in poses]
        n = len(poses) - 1
        d = P[-1] - P[0]
        s = P[0]
        return [self.shift(p, V((-s.x - k * d.x * smooth(i / n), -s.y - k * d.y * smooth(i / n), 0))) for i, p in enumerate(poses)]

    def ends(self, poses, a, b, na=6, nb=10):
        """Blends the beginning from pose a and the end into pose b (None = leave)."""
        out = list(poses)
        n = len(out)
        if a is not None:
            for i in range(min(na, n)):
                out[i] = la.mix_pose(a, out[i], smooth(i / na))
        if b is not None:
            for i in range(min(nb, n)):
                out[n - 1 - i] = la.mix_pose(b, out[n - 1 - i], smooth(i / nb))
        return out

    def close(self, poses, nb=14):
        """A long clip -> a loop: the tail fades into the beginning."""
        seq = poses[nb:]
        return seq[:-nb] + [la.mix_pose(seq[len(seq) - nb + i], poses[i], smooth(i / nb)) for i in range(nb)]

    def speed(self, poses, k):
        """k times as fast."""
        return la.retime(self.rig, poses, max(3, int(round((len(poses) - 1) / k)) + 1))

    def ground(self, p, z=0.0, q=0.1, k=1.0):
        return self.shift(p, V((0, 0, (z - self.skin.lowest(p, q)) * k)))

    def edit(self, p, rots):
        """{bone: (yaw left, pitch forward, roll to its right)} in degrees, added in world axes before the pose of the bone."""
        rig = self.rig
        q = dict(p)
        for b, (y, x, r) in rots.items():
            R = Matrix.Rotation(D(y), 3, "Z") @ Matrix.Rotation(D(x), 3, "X") @ Matrix.Rotation(D(r), 3, "Y")
            M = rig.fk(q)
            m3 = R @ M[b].to_3x3()
            m = m3.to_4x4()
            m.translation = M[b].translation
            rig.set_matrix(q, M, b, m)
        return q

    def fastest(self, poses, bones=("L_Hand", "R_Hand"), a=0.15, b=0.85, down=False):
        """Time (s) at which one of the hands moves fastest: the moment of the hit."""
        n = len(poses)
        P = {h: [self.rig.fk(p)[h].translation for p in poses] for h in bones}
        best = (0, 0)
        for i in range(max(1, int(a * n)), int(b * n)):
            for h in bones:
                d = P[h][i] - P[h][i - 1]
                s = -d.z if down else d.length
                best = max(best, (s, i))
        return best[1] / la.FPS

    def slide(self, poses, speed):
        f = {}
        for s in "LR":
            b = s + "_ToeBase"
            f[s] = (b, V((self.rig.head(b).x, self.rig.head(b).y, 0)))
        return la.slide(self.rig, poses, f, speed)


BIPED = {"BoneRoot": "root", "Hip": "hips", "Waist": "spine1", "Spine01": "spine2", "Spine02": "chest", "NeckTwist01": "neck", "Head": "head"}
for _s, _t in (("L", "l"), ("R", "r")):
    BIPED.update({_s + "_Clavicle": "clavicle_" + _t, _s + "_Upperarm": "arm_%s_up" % _t, _s + "_Forearm": "arm_%s_low" % _t,
                  _s + "_Hand": "hand_" + _t, _s + "_Mid1": "fingers_%s1" % _t, _s + "_Mid2": "fingers_%s2" % _t,
                  _s + "_Thumb1": "thumb_" + _t, _s + "_Thigh": "leg_%s_up" % _t, _s + "_Calf": "leg_%s_low" % _t,
                  _s + "_Foot": "foot_" + _t, _s + "_ToeBase": "toe_" + _t})
for _s, _t in (("L", "l"), ("R", "r")):                  # the other fingers follow the middle one
    for _f in ("Index", "Ring", "Pinky"):
        BIPED[_s + "_%s1" % _f] = "fingers_%s1" % _t
        BIPED[_s + "_%s2" % _f] = "fingers_%s2" % _t


def biped_map(rig, drop=()):
    m = {k: v for k, v in BIPED.items() if k in rig.R and v not in drop}
    order = {b: i for i, b in enumerate(rig.order)}
    pre = {k: v for k, v in m.items() if "_Mid" in k}     # Mid must be the first with its name
    out = {**pre, **{k: v for k, v in m.items() if k not in pre}}
    return {k: out[k] for k in sorted(out, key=lambda b: (0 if "_Mid" in b else 1, order[b]))} if pre else m


# ------------------------------------------------------------------ output
def ray(mesh, bvh, spec):
    """spec: (origin, direction) with the origin in units of the body box (x from the middle, y 0 front .. 1 back, z 0 .. 1)."""
    P = np.array([v.co[:] for v in mesh.data.vertices])
    lo, hi = P.min(0), P.max(0)
    if spec[0] == "abs":
        hit, n, face, _ = bvh.ray_cast(V(spec[1]), V(spec[2]).normalized())
        assert hit is not None, ("ray missed", spec)
        return hit, n, face, V(spec[2]).normalized()
    (ox, oy, oz), d = spec
    o = V((ox * (hi[0] - lo[0]), lo[1] + oy * (hi[1] - lo[1]), lo[2] + oz * (hi[2] - lo[2])))
    d = V(d).normalized()
    hit, n, face, _ = bvh.ray_cast(o, d)
    assert hit is not None, ("ray missed", spec)
    return hit, n, face, d


def bone_at(mesh, face, skip=("leg_", "foot_", "toe_")):
    w = {}
    for v in mesh.data.polygons[face].vertices:
        for g in mesh.data.vertices[v].groups:
            n = mesh.vertex_groups[g.group].name
            if not n.startswith(skip):
                w[n] = w.get(n, 0) + g.weight
    return max(w, key=w.get) if w else None


def g3(v):
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


def tris(mesh):
    return sum(len(p.vertices) - 2 for p in mesh.data.polygons)


def finish(name, arm, mesh, rig, clips, S, extra_objs=()):
    """clips: {name: (poses, loop, info)}. Bakes, places the sockets, writes textures, masks and the glTF; returns the data."""
    mesh.name = mesh.data.name = name + "_body"
    arm.name = arm.data.name = name + "_rig"
    skin = lb.Skin(rig, mesh)
    acts, info = [], {}
    for k, (ps, loop, ex) in clips.items():
        acts.append(rig.bake(k, ps, loop))
        info[k] = dict({"length": round((len(ps) - (0 if loop else 1)) / la.FPS, 3), "loop": loop}, **ex)
        low = [skin.lowest(p) for p in ps[::3]]
        print("   %-9s %-10s lowest %.3f .. %.3f  %s" % (name, k, min(low), max(low), {a: b for a, b in ex.items()}))
    rig.nla(acts)
    bvh = bvh_of(mesh)
    P = np.array([v.co[:] for v in mesh.data.vertices])
    lo, hi = P.min(0), P.max(0)
    spots = []
    for i, w in enumerate(S["weak"]):
        hit, n, face, d = ray(mesh, bvh, w["ray"])
        n = (n - d * 0.6).normalized()
        bone = w.get("bone") or bone_at(mesh, face) or "chest"
        r = w["r"]
        nm = "WEAK_spot" + ("" if i == 0 else str(i + 1))
        socket(arm, nm, bone, hit + n * 0.12 * r, n, r)
        spots.append({"socket": nm, "bone": bone, "rest_position": g3(hit), "normal": g3(n), "radius": r, "_hit": hit})
    eyes = []
    for e in S["eyes"]:
        eyes.append(ray(mesh, bvh, e)[0])
    ec = sum(eyes, V((0, 0, 0))) / len(eyes)
    for nm, e in zip(("MARK_eye_r", "MARK_eye_l"), sorted(eyes, key=lambda e: e.x)):
        socket(arm, nm, "head", e, V((e.x - ec.x, -abs(e.x - ec.x) - 0.001, 0)).normalized())
    m = ray(mesh, bvh, S["mouth"])[0] if "mouth" in S else V((ec.x, ec.y, ec.z - 0.8 * (eyes[0] - eyes[-1]).length))
    socket(arm, "MARK_mouth", S.get("mouth_bone", "head"), m, V((0, -1, 0)))
    shell = []
    for i, s in enumerate(S.get("shell", [])):            # where plates of armour sit when the beast is crusted
        hit, n, face, d = ray(mesh, bvh, s[0] if s[0][0] == "abs" else s[:2])
        bone = bone_at(mesh, face, ()) or "chest"
        nm = "SHELL_%d" % (i + 1)
        socket(arm, nm, bone, hit, n.lerp(-d, 0.5).normalized(), s[-1])
        shell.append({"socket": nm, "radius": s[-1]})
    bpy.context.view_layer.update()
    save_textures(mesh, name, S.get("tex", {"basecolor": 1024, "normal": 1024, "rm": 512}))
    R = lb.paint_mask(mesh, 1024, [(e, S["eye_r"] * .55, 1.7) for e in eyes])
    G = lb.paint_mask(mesh, 1024, [(spots[0]["_hit"], spots[0]["radius"] * 0.25, 5.0)])
    if S.get("glow"):                                      # parts that burn with the eyes: (test of the colour -> 0..1)
        R = np.maximum(R, S["glow"](mesh, 1024))
    save_mask(name, R, G)
    if len(spots) > 1:                                     # bosses: the glow of each spot is kept in the vertex colours
        ca = mesh.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        C = np.zeros((len(P), 4), np.float32)
        C[:, 3] = 1
        for i, s in enumerate(spots[:3]):
            d = np.linalg.norm(P - np.array(s["_hit"][:]), axis=1) / s["radius"]
            C[:, i] = np.clip(1.25 - d, 0, 1) ** 1.5
        li = np.empty(len(mesh.data.loops), np.int32)
        mesh.data.loops.foreach_get("vertex_index", li)
        ca.data.foreach_set("color", C[li].ravel())
        mesh.data.color_attributes.active_color = ca
    la.export_gltf(os.path.join(OUT, name + ".gltf"), arm, vcol=len(spots) > 1)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", name + "_reskin.blend"), compress=True)
    for s in spots:
        del s["_hit"]
    size = hi - lo
    data = {"scene": "res://assets/characters/%s.gltf" % name, "tris": tris(mesh) + sum(tris(o) for o in extra_objs), "bones": len(rig.order),
            "size_m": [round(float(x), 2) for x in (size[0], size[2], size[1])]}
    if "walk" in info:
        data["walk_speed"] = info["walk"].get("speed", 0)
    if "run" in info or "fly" in info:
        data["run_speed"] = info.get("run", info.get("fly")).get("speed", 0)
    data["weak_spot"] = spots[0]
    if len(spots) > 1:
        data["weak_spots"] = spots
    if shell:
        data["shell"] = shell
    data.update(json.loads(json.dumps(S.get("data", {}))))
    data["clips"] = info
    for ph in data.get("phases", []):                       # the wind-up of an attack is the time of the hit in its clip
        for a in ph["attacks"]:
            c = info[a["clip"]]
            t = c.get("hit_time", c.get("cast_time", c.get("cast_times", [c.get("shot_time")])[0]))
            if t is not None and "then" not in a:
                a["windup"] = t
        assert all(i < len(spots) for i in ph["weak"]) and all(i < len(shell) for i in ph["shell"] or []), (name, ph["name"])
        assert ph["open"] == "always" or any("weak_open" in info[a["clip"]] for a in ph["attacks"]), (name, ph["name"], "never open")
    print("MONSTER", name, {k: data[k] for k in ("tris", "bones", "size_m")}, "walk", data.get("walk_speed"), "run", data.get("run_speed"))
    return data


def store(path, name, data, order=None):
    db = json.load(open(path, encoding="utf8")) if os.path.exists(path) else {}
    db[name] = data
    if order:
        db = {k: db[k] for k in sorted(db, key=lambda k: order.index(k) if k in order else -1)}
    json.dump(db, open(path, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)


def cycle(B, poses, lo=16, hi=64, first=8, nb=6):
    """Cuts one seamless step cycle out of a long walk. -> looping poses in place, speed (m/s)."""
    rig = B.rig
    d = B.hip(poses[-1]) - B.hip(poses[0])
    a = math.degrees(math.atan2(d.x, -d.y))                # heading against -Y
    poses = [B.turn(p, Matrix.Rotation(D(-a), 3, "Z")) for p in poses]
    use = [b for b in rig.order if b.endswith(("Hand", "Foot", "Calf", "ToeBase", "Forearm", "Head", "Spine02", "Thigh"))]
    F = []
    for p in poses:
        M = rig.fk(p)
        h = M["Hip"].translation
        F.append(np.array([list(M[b].translation - V((h.x, h.y, 0))) for b in use]))
    F = np.array(F)
    n = len(F)
    best = None
    for i in range(max(first, nb), n - lo - 1):
        for j in range(i + lo, min(n - 1, i + hi)):
            e = np.linalg.norm(F[i] - F[j], axis=1).mean() + np.linalg.norm((F[i + 1] - F[i - 1]) - (F[j + 1] - F[j - 1]), axis=1).mean() * 2
            if best is None or e < best[0]:
                best = (e, i, j)
    e, i, j = best
    seq = poses[i:j + 1]
    L = B.hip(poses[j]) - B.hip(poses[i])
    for k in range(nb):                                    # the end runs into the beginning
        q = B.shift(poses[i - nb + 1 + k], L)
        seq[len(seq) - nb + k] = la.mix_pose(seq[len(seq) - nb + k], q, smooth((k + 1) / nb))
    out, v = B.in_place(seq)
    print("   cycle: frames %d..%d error %.3f speed %.2f" % (i, j, e, v))
    return out, v
