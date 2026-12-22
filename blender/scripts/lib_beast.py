"""Four-legged animation on the forest bone names (root, hips, spine1/2, neck, head, ear_l/r, tail1-3, leg_<fl|fr|bl|br>_<up|low|paw>).

Every clip is a function t (0..1) -> body offsets + foot targets; the legs are solved with IK, so a planted foot cannot slide
and walk / run have an exact ground speed. Front = -Y, the animal's left = +X. Angles in degrees: pitch + = nose up,
yaw + = to its left, roll + = leans to its right side.
"""
import math
import numpy as np
from mathutils import Matrix, Vector
import lib_anim as la
from lib_anim import smooth

LEGS = ("fl", "fr", "bl", "br")
D = math.radians


def E3(pitch=0.0, yaw=0.0, roll=0.0):
    return (Matrix.Rotation(D(yaw), 3, "Z") @ Matrix.Rotation(D(-pitch), 3, "X") @ Matrix.Rotation(D(roll), 3, "Y"))


def K(t, *keys):
    """Smooth piecewise curve: keys (time, value)."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (a, va), (b, vb) in zip(keys, keys[1:]):
        if t <= b:
            u = smooth((t - a) / (b - a)) if b > a else 1.0
            return va + (vb - va) * u
    return keys[-1][1]


def step(t, *keys, h=0.12):
    """Foot path: keys (time, forward shift); between different shifts the foot travels in an arc of height h.
    Returns (forward, height)."""
    v = K(t, *keys)
    z = 0.0
    for (a, va), (b, vb) in zip(keys, keys[1:]):
        if a < t < b and abs(va - vb) > 1e-6:
            z = h * math.sin(math.pi * (t - a) / (b - a))
    return v, z


class Skin:
    """Linear blend skinning in numpy, to put a pose on the ground."""

    def __init__(self, rig, mesh):
        me = mesh.data
        n = len(me.vertices)
        co = np.empty(n * 3)
        me.vertices.foreach_get("co", co)
        self.co = np.c_[co.reshape(-1, 3), np.ones(n)]
        self.bones = [g.name for g in mesh.vertex_groups if g.name in rig.R]
        ix = {g.index: self.bones.index(g.name) for g in mesh.vertex_groups if g.name in rig.R}
        self.W = np.zeros((n, len(self.bones)))
        for v in me.vertices:
            for g in v.groups:
                if g.group in ix:
                    self.W[v.index, ix[g.group]] = g.weight
        s = self.W.sum(1, keepdims=True)
        self.W /= np.where(s > 0, s, 1)
        self.rig = rig

    def __call__(self, pose):
        M = self.rig.fk(pose)
        Ds = np.array([np.array(self.rig.delta(M, b)) for b in self.bones])
        T = np.tensordot(self.W, Ds, axes=(1, 0))
        return np.einsum("nij,nj->ni", T, self.co)[:, :3]

    def lowest(self, pose, q=0.15):
        """Height below which q % of the skin lies."""
        return float(np.percentile(self(pose)[:, 2], q))


class Beast:
    def __init__(self, rig, mesh, legs=LEGS):
        self.rig = rig
        self.legs = legs
        self.skin = Skin(rig, mesh)
        self.leg = {}
        R = rig
        P = self.skin.co[:, :3]
        for l in legs:
            up, low, paw = ("leg_%s_%s" % (l, k) for k in ("up", "low", "paw"))
            has = paw in R.R
            tail = [paw] + R.children(paw) if has else [low] + R.children(low)
            cols = [self.skin.bones.index(b) for b in tail if b in self.skin.bones]
            w = self.skin.W[:, cols].sum(1)
            near = np.where(w > 0.5)[0]
            z0 = P[near, 2].min()
            hz = R.head(up).z
            low_v = near[P[near, 2] < z0 + 0.035 * hz]
            c = P[low_v].mean(0)
            self.leg[l] = dict(up=up, low=low, paw=paw if has else None, c=Vector((c[0], c[1], z0)))
        self.lh = sum(R.head(self.leg[l]["up"]).z for l in legs) / len(legs)        # hip / shoulder height
        self.has = lambda b: b in R.R
        self.miss = {}                                   # leg -> how far the last target was out of reach

    def pose(self, body=None, move=(0, 0, 0), turn=(0, 0, 0), pivot=None, feet=None, fk=None):
        """body {bone: (pitch, yaw, roll)}; move (left, forward, up) and turn (pitch, yaw, roll about pivot) of the whole body;
        feet {leg: (left, forward, up, heel pitch)} relative to the rest contact; legs in fk are posed by angles instead."""
        rig = self.rig
        p = {b: rig.R[b].to_3x3().inverted().to_4x4() @ E3(*a).to_4x4() @ rig.R[b].to_3x3().to_4x4()
             for b, a in (body or {}).items() if self.has(b)}
        off = Vector((move[0], -move[1], move[2]))
        pv = Vector(pivot) if pivot is not None else Vector((0, 0, self.lh))
        d = Matrix.Translation(pv + off) @ E3(*turn).to_4x4() @ Matrix.Translation(-pv)
        M = rig.fk(p)
        rig.set_matrix(p, M, "root", d @ rig.R["root"], keep_loc=False)
        M = rig.fk(p)
        fk = fk or {}
        for l, L in self.leg.items():
            if l in fk:
                for k, a in zip(("up", "low", "paw"), fk[l]):
                    b = L[k]
                    if b:
                        r3 = rig.R[b].to_3x3()
                        p[b] = (r3.inverted() @ E3(*(a if isinstance(a, tuple) else (a,))) @ r3).to_4x4()
                rig.refk(p, M, L["up"])
                continue
            f = (feet or {}).get(l, (0, 0, 0, 0))
            c = L["c"] + Vector((f[0], -f[1], f[2]))
            if L["paw"]:
                q = Matrix.Rotation(D(f[3]), 3, "X")
                a = c + q @ (rig.head(L["paw"]) - L["c"])
                self.miss[l] = rig.ik2(p, M, L["up"], L["low"], L["paw"], a, end_rot=q)
            else:
                self.miss[l] = rig.ik2(p, M, L["up"], L["low"], L["c"], c)
        return p

    def ground(self, p, z=0.0, q=0.15):
        """Moves the root so that the lowest skin point is at z."""
        dz = z - self.skin.lowest(p, q)
        q = dict(p)
        rig = self.rig
        m = rig.fk(p)["root"].copy()
        m.translation.z += dz
        q["root"] = rig.R["root"].inverted() @ m
        return q

    def settle(self, p):
        """Tips a body that lies on its side so that both the shoulders and the hips touch the ground."""
        rig = self.rig
        cols = [i for i, b in enumerate(self.skin.bones) if b in ("root", "hips", "spine1", "spine2") or b.endswith("_up")]
        on = self.skin.W[:, cols].sum(1) > 0.6
        q = dict(p)
        for _ in range(3):
            P = self.skin(q)[on]
            f, b = P[P[:, 1] < np.percentile(P[:, 1], 30)], P[P[:, 1] > np.percentile(P[:, 1], 70)]
            a = -math.atan2(np.percentile(b[:, 2], 4) - np.percentile(f[:, 2], 4), b[:, 1].mean() - f[:, 1].mean())
            m = rig.fk(q)["root"]
            q["root"] = rig.R["root"].inverted() @ (Matrix.Rotation(a, 4, "X") @ m)
        return q

    def belly(self):
        """Rest height of the underside of the trunk."""
        cols = [i for i, b in enumerate(self.skin.bones) if b in ("root", "hips", "spine1", "spine2")]
        w = self.skin.W[:, cols].sum(1)
        return float(np.percentile(self.skin.co[w > 0.6, 2], 1))

    def tail(self, w, side=10, up=3, base=0, curl=0):
        return {"tail%d" % (i + 1): (base * (1 if i == 0 else 0.4) + up * math.sin(w - i * 0.8), side * math.sin(w - i * 0.9) + curl, 0)
                for i in range(3)}

    # ------------------------------------------------------------ gaits
    def gait(self, T, stride, duty, phase, lift, drop, body_fn, heel=28, shift=(0, 0)):
        """Foot-locked cycle: returns (poses, speed). shift: middle of the front / hind steps relative to the rest footprint. The stride shrinks until every leg reaches its footprints."""
        n = max(6, round(T * la.FPS))
        s = stride
        for _ in range(60):
            worst = 0.0
            out = []
            for i in range(n):
                p = i / n
                feet = {}
                for l in self.legs:
                    u = (p - phase[l]) % 1.0
                    if u < duty:
                        k = u / duty
                        y = s / 2 - s * k
                        z = 0.0
                        a = heel * max(0.0, (k - 0.6) / 0.4) ** 1.5
                    else:
                        k = (u - duty) / (1 - duty)
                        y = -s / 2 + s * (k - math.sin(2 * math.pi * k) / (2 * math.pi) * 0.9)
                        z = lift * math.sin(math.pi * k) ** 1.2
                        a = heel * (1 - k) ** 1.5 + heel * 0.9 * math.sin(math.pi * k)
                    feet[l] = (0, y + shift[l[0] == "b"], z, a)
                move, turn, body = body_fn(p)
                out.append(self.pose(body, (move[0], move[1], move[2] - drop), turn, feet=feet))
                worst = max([worst] + [self.miss[l] for l in self.legs if (p - phase[l]) % 1.0 < duty])
            if worst < 0.004:
                break
            s *= 0.95
        self.stride = s
        return out, s / (duty * n / la.FPS)

    def contact_drift(self, poses, speed):
        """Largest slide of any sole while it is on the ground (metres), measured on the finished poses."""
        rig = self.rig
        Ms = [rig.fk(p) for p in poses]
        worst = 0
        n = len(poses)
        for l, L in self.leg.items():
            b = L["paw"] or L["low"]
            P = [rig.delta(M, b) @ L["c"] for M in Ms]
            zm = min(p.z for p in P)
            on = [p.z < zm + 0.008 * self.lh for p in P]
            for i in range(n):
                j = (i + 1) % n
                if on[i] and on[j] and not all(on):
                    d = (P[j] - P[i]) - Vector((0, speed / la.FPS, 0))
                    worst = max(worst, d.xy.length)
        return worst

    def plant(self, pose):
        """Puts all four feet of a finished pose back on their rest footprints."""
        p = dict(pose)
        M = self.rig.fk(p)
        for l, L in self.leg.items():
            if L["paw"]:
                self.rig.ik2(p, M, L["up"], L["low"], L["paw"], self.rig.head(L["paw"]), end_rot=Matrix.Identity(3))
            else:
                self.rig.ik2(p, M, L["up"], L["low"], L["c"], L["c"])
        return p


def reparent(arm, pairs):
    """[(bone, new parent)] in the rest armature."""
    import bpy
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for b, p in pairs:
        eb[b].use_connect = False
        eb[b].parent = eb[p]
    bpy.ops.object.mode_set(mode="OBJECT")


def paint_mask(mesh, size, spots, test=None):
    """Greyscale mask in UV space (row 0 = bottom): 1 inside radius r of a rest-pose point, falling to 0 at r * soft.
    spots: [(point, r, soft)]. test(P) -> bool array can narrow it down."""
    me = mesh.data
    me.calc_loop_triangles()
    out = np.zeros((size, size), np.float32)
    co = np.array([v.co[:] for v in me.vertices])
    tv = np.array([t.vertices[:] for t in me.loop_triangles])
    tl = np.array([t.loops[:] for t in me.loop_triangles])
    U = np.array([d.uv[:] for d in me.uv_layers.active.data])
    A = co[tv]
    rad = np.linalg.norm(A - A.mean(1, keepdims=True), axis=2).max(1)
    for c, r, soft in spots:
        c = np.array(c[:])
        for i in np.where(np.linalg.norm(A.mean(1) - c, axis=1) < r * soft + rad)[0]:
            t = U[tl[i]] * size
            lo = np.floor(t.min(0) - 1.5).astype(int)
            hi = np.ceil(t.max(0) + 1.5).astype(int)
            d = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
            if (hi - lo).max() > size / 2 or abs(d) < 1e-9:
                continue
            X, Y = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
            a = ((t[1, 1] - t[2, 1]) * (X - t[2, 0]) + (t[2, 0] - t[1, 0]) * (Y - t[2, 1])) / d
            b = ((t[2, 1] - t[0, 1]) * (X - t[2, 0]) + (t[0, 0] - t[2, 0]) * (Y - t[2, 1])) / d
            g = 1 - a - b
            e = 1.5 / max(1.0, math.sqrt(abs(d)))                   # a margin of ~1.5 texels against seams
            ok = (a > -e) & (b > -e) & (g > -e)
            P = a[..., None] * A[i, 0] + b[..., None] * A[i, 1] + g[..., None] * A[i, 2]
            v = np.clip((soft - np.linalg.norm(P - c, axis=2) / r) / (soft - 1), 0, 1)
            v = v * v * (3 - 2 * v) * ok
            if test is not None:
                v = v * test(P)
            np.maximum.at(out, (np.floor(Y).astype(int) % size, np.floor(X).astype(int) % size), v.astype(np.float32))
    return out
