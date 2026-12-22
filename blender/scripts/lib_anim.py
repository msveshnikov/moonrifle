"""Skeleton maths for the character builders: FK / IK on armature-space matrices, clip baking, foot-slide measurement.

A *pose* is a dict bone -> matrix_basis (missing = rest). `Rig.fk(pose)` gives armature-space matrices.
"Delta" of a bone = M_pose @ M_rest^-1: how the bone moves the mesh, independent of how the bone itself is oriented.
"""
import math
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 24
I4 = Matrix.Identity(4)


def rot_between(a, b):
    return a.normalized().rotation_difference(b.normalized())


def frame(d, n):
    """Orthonormal 3x3 with columns d, n', d x n'."""
    x = d.normalized()
    y = (n - x * n.dot(x)).normalized()
    m = Matrix((x, y, x.cross(y)))
    m.transpose()
    return m


def smooth(u):
    u = max(0.0, min(1.0, u))
    return u * u * (3 - 2 * u)


def mix_pose(a, b, w):
    if w <= 0:
        return dict(a)
    if w >= 1:
        return dict(b)
    out = {}
    for k in set(a) | set(b):
        la, qa, _ = a.get(k, I4).decompose()
        lb, qb, _ = b.get(k, I4).decompose()
        if qa.dot(qb) < 0:
            qb = -qb
        out[k] = Matrix.LocRotScale(la.lerp(lb, w), qa.slerp(qb, w), None)
    return out


def add_pose(base, extra):
    """base followed by a small local extra rotation / translation per bone."""
    out = dict(base)
    for k, m in extra.items():
        out[k] = out.get(k, I4) @ m
    return out


class Rig:
    def __init__(self, arm):
        self.arm = arm
        self.refresh()

    def refresh(self):
        self.order, self.parent, self.R, self.Ri, self.rel = [], {}, {}, {}, {}

        def walk(b):
            self.order.append(b.name)
            self.parent[b.name] = b.parent.name if b.parent else None
            self.R[b.name] = b.matrix_local.copy()
            for c in b.children:
                walk(c)
        for b in self.arm.data.bones:
            if b.parent is None:
                walk(b)
        for n in self.order:
            self.Ri[n] = self.R[n].inverted()
        for n in self.order:
            p = self.parent[n]
            self.rel[n] = self.Ri[p] @ self.R[n] if p else self.R[n]

    def head(self, b):
        return self.R[b].translation.copy()

    def children(self, b, deep=True):
        out = []
        for n in self.order:
            p = self.parent[n]
            if p == b or (deep and p in out):
                out.append(n)
        return out

    # --- evaluation
    def fk(self, pose):
        M = {}
        for n in self.order:
            p = self.parent[n]
            m = (M[p] @ self.rel[n]) if p else self.rel[n].copy()
            if n in pose:
                m = m @ pose[n]
            M[n] = m
        return M

    def from_matrices(self, M):
        """Pose (rotation of every bone, translation only where it is not explained by the parent)."""
        pose = {}
        for n in self.order:
            p = self.parent[n]
            base = (M[p] @ self.rel[n]) if p else self.rel[n]
            pose[n] = base.inverted() @ M[n]
        return pose

    def delta(self, M, b):
        return M[b] @ self.Ri[b]

    def sample(self, act, f):
        ad = self.arm.animation_data or self.arm.animation_data_create()
        ad.use_nla = False
        if ad.action != act:
            for pb in self.arm.pose.bones:
                pb.matrix_basis.identity()
            ad.action = act
            if act.slots:
                ad.action_slot = act.slots[0]
        fi = math.floor(f)
        bpy.context.scene.frame_set(int(fi), subframe=f - fi)
        return {pb.name: pb.matrix_basis.copy() for pb in self.arm.pose.bones}

    # --- editing a pose
    def rot(self, b, x=0, y=0, z=0):
        """Basis that turns bone b about the armature axes (as seen in the rest pose), like animals.py."""
        r = self.R[b].to_3x3()
        return (r.inverted() @ Euler((x, y, z), "XYZ").to_matrix() @ r).to_4x4()

    def loc(self, b, v):
        return Matrix.Translation(self.R[b].to_3x3().inverted() @ Vector(v))

    def set_matrix(self, pose, M, b, m, keep_loc=True):
        """Puts bone b at armature-space matrix m; updates pose and M of b (children are stale)."""
        p = self.parent[b]
        base = (M[p] @ self.rel[b]) if p else self.rel[b]
        bs = base.inverted() @ m
        if keep_loc:
            old = pose.get(b, I4).translation.copy()
            bs = bs.to_quaternion().to_matrix().to_4x4()
            bs.translation = old
        else:
            bs = Matrix.LocRotScale(bs.translation, bs.to_quaternion(), None)
        pose[b] = bs
        M[b] = base @ bs

    def refk(self, pose, M, b):
        for n in [b] + self.children(b):
            p = self.parent[n]
            m = (M[p] @ self.rel[n]) if p else self.rel[n].copy()
            M[n] = m @ pose[n] if n in pose else m

    def set_world_rot(self, pose, M, b, q3):
        """Bone b gets delta rotation q3 (3x3 or quaternion, armature axes); position comes from the parent."""
        if isinstance(q3, Quaternion):
            q3 = q3.to_matrix()
        p = self.parent[b]
        base = (M[p] @ self.rel[b]) if p else self.rel[b]
        m = (q3 @ self.R[b].to_3x3()).to_4x4()
        m.translation = base.translation
        self.set_matrix(pose, M, b, m)

    def ik2(self, pose, M, up, low, end, target, pole=None, end_rot=None, reach=0.998, rest_pole=None):
        """Two-bone IK: moves joint `end` (head of that bone) to target. pole: direction the middle joint points to
        (default: the rest bend carried by the parent). end_rot: delta rotation (3x3) of `end`, default = keep delta of
        the current pose. Returns the distance by which the target was out of reach."""
        point = None
        if isinstance(end, Vector):                     # no third bone: `end` is a rest point fixed to `low`
            point, end = end, None
        keep = None if end is None else (self.delta(M, end).to_3x3() if end_rot is None else
                (end_rot.to_matrix() if isinstance(end_rot, Quaternion) else end_rot))
        S0, K0, A0 = self.head(up), self.head(low), (point if end is None else self.head(end))
        p = self.parent[up]
        Dp = self.delta(M, p)
        base = M[p] @ self.rel[up] @ Matrix.Translation(pose.get(up, I4).translation)
        S = base.translation
        a, b = (K0 - S0).length, (A0 - K0).length
        d0 = A0 - S0
        n0 = (K0 - S0) - d0 * ((K0 - S0).dot(d0) / d0.length_squared)       # rest bend direction
        if rest_pole is not None:
            n0 = rest_pole - d0 * (rest_pole.dot(d0) / d0.length_squared)
        if pole is None:
            pole = Dp.to_3x3() @ n0
        d = target - S
        L = d.length
        mx, mn = (a + b) * reach, abs(a - b) * 1.02 + 1e-5
        miss = max(0.0, L - mx, mn - L)
        L = min(max(L, mn), mx)
        dn = d.normalized()
        n = (pole - dn * pole.dot(dn))
        n = n.normalized() if n.length > 1e-6 else dn.orthogonal()
        ca = (a * a + L * L - b * b) / (2 * a * L)
        ca = max(-1.0, min(1.0, ca))
        K = S + dn * (a * ca) + n * (a * math.sqrt(1 - ca * ca))
        A = S + dn * L
        q_up = frame(K - S, n) @ frame(K0 - S0, n0).transposed()
        self.set_world_rot(pose, M, up, q_up)
        self.refk(pose, M, low)
        q_low = frame(A - K, n) @ frame(A0 - K0, n0).transposed()
        self.set_world_rot(pose, M, low, q_low)
        self.refk(pose, M, low)
        if end is not None:
            self.set_world_rot(pose, M, end, keep)
        for c in self.children(up):
            if c not in (low, end):
                self.refk(pose, M, c)
        if end is not None:
            self.refk(pose, M, end)
        return miss

    # --- output
    def bake(self, name, poses, loop=False, loc_bones=None):
        """poses: one pose per frame (24 fps). loop: the first pose is repeated as the last key."""
        poses = list(poses)
        if loop:
            poses.append(poses[0])
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        n = len(poses)
        ad = self.arm.animation_data or self.arm.animation_data_create()
        ad.action = act
        for b in self.order:
            qs, prev = [], None
            ls = []
            for p in poses:
                l, q, _ = p.get(b, I4).decompose()
                if prev is not None and prev.dot(q) < 0:
                    q = -q
                prev = q
                qs.append(q)
                ls.append(l)
            chans = [("rotation_quaternion", i, [q[i] for q in qs]) for i in range(4)]
            if max(l.length for l in ls) > 1e-5:
                chans += [("location", i, [l[i] for l in ls]) for i in range(3)]
            for path, i, vals in chans:
                fc = act.fcurve_ensure_for_datablock(self.arm, 'pose.bones["%s"].%s' % (b, path), index=i)
                if len(vals) > 2 and max(vals) - min(vals) < 1e-7:
                    vals = [vals[0], vals[-1]]
                    frames = [0, n - 1]
                else:
                    frames = range(len(vals))
                fc.keyframe_points.add(len(vals))
                co = [c for f, v in zip(frames, vals) for c in (f, v)]
                fc.keyframe_points.foreach_set("co", co)
                fc.keyframe_points.foreach_set("interpolation", [1] * len(vals))
                fc.update()
        ad.action = None
        return act

    def nla(self, acts):
        ad = self.arm.animation_data
        ad.action = None
        ad.use_nla = True
        for t in list(ad.nla_tracks):
            ad.nla_tracks.remove(t)
        for a in acts:
            t = ad.nla_tracks.new()
            t.name = a.name
            s = t.strips.new(a.name, 0, a)
            if a.slots:
                s.action_slot = a.slots[0]
            t.mute = False
        for pb in self.arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.matrix_basis.identity()


def slide(rig, poses, feet, speed, fwd=Vector((0, -1, 0)), loop=True, lift=0.006):
    """Worst drift (m) of a foot point during one contact while the ground moves back at `speed` m/s.
    feet: {name: (bone, rest point)}. A foot is in contact while its point is within `lift` of its lowest height."""
    n = len(poses)
    Ms = [rig.fk(p) for p in poses]
    worst = 0.0
    for name, (b, pt) in feet.items():
        P = [rig.delta(M, b) @ pt for M in Ms]
        zmin = min(p.z for p in P)
        on = [p.z < zmin + lift for p in P]
        if all(on):
            start = 0
        else:
            start = next(i for i in range(n) if not on[i])
        run = []
        for k in range(n + 1):
            i = (start + k) % n
            if on[i] and k < n:
                run.append(P[i] + fwd * (speed * k / FPS))
            elif run:
                c = sum(run, Vector()) / len(run)
                worst = max(worst, max(((q - c) * 1).xy.length for q in run) * 2)
                run = []
    return worst


def retime(rig, poses, count):
    """Resample a pose list to `count` frames (inclusive ends)."""
    n = len(poses)
    out = []
    for i in range(count):
        t = i * (n - 1) / (count - 1)
        k = min(int(t), n - 2)
        out.append(mix_pose(poses[k], poses[k + 1], t - k))
    return out


def transform_rig(arm, meshes, T):
    """Applies a similarity transform to the rest armature and meshes (objects must have identity transforms)."""
    arm.data.transform(T)
    for m in meshes:
        m.data.transform(T)
        m.data.update()


def convert_samples(old, new, T, poses):
    """Poses sampled on `old` (before transform_rig / reparenting) -> the same motion on `new`."""
    Ti = T.inverted()
    out = []
    for p in poses:
        M = old.fk(p)
        M2 = {}
        for b in new.order:
            d = T @ M[b] @ old.Ri[b] @ Ti
            m = d @ new.R[b]
            M2[b] = Matrix.LocRotScale(m.translation, m.to_quaternion(), None)
        out.append(new.from_matrices(M2))
    return out


def snapshot(rig):
    class S(Rig):
        def __init__(self):
            pass
    s = S()
    s.arm, s.order, s.parent = rig.arm, list(rig.order), dict(rig.parent)
    s.R, s.Ri, s.rel = dict(rig.R), dict(rig.Ri), dict(rig.rel)
    return s


def export_gltf(path, arm, extra=(), vcol=False):
    """glTF Separate with every NLA track as a clip; textures stay where they are."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in [arm] + list(arm.children_recursive) + list(extra):
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.context.scene.frame_set(0)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLTF_SEPARATE", use_selection=True, export_yup=True, export_apply=False,
        export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True, export_influence_nb=4,
        export_force_sampling=True, export_reset_pose_bones=True, export_optimize_animation_size=True,
        export_optimize_animation_keep_anim_armature=True, export_keep_originals=True, export_extras=False,
        export_tangents=False, export_lights=False, export_cameras=False, export_rest_position_armature=True,
        export_anim_slide_to_zero=True, export_leaf_bone=False,
        **({"export_vertex_color": "ACTIVE"} if vcol else {}))
