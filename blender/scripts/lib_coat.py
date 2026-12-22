"""The long coat of Leo: finds the skirt of the coat in the body mesh, hangs bone chains into it and bakes a small cloth
simulation (verlet chains with leg collisions and wind of the run) into every clip.

The Tripo rig ties the skirt to the thighs, so it moved like two stiff plates. Here the skirt gets SIDES x CHAINS x SEGS
own bones under the Hip bone; everything above the belt keeps the weights of Tripo.
All positions are armature space, metres, front = -Y.
"""
import heapq
import math

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

import lib_anim as la

CHAINS = 5          # per side, from the front edge to the split on the back
SEGS = 3
LIMIT = np.radians([62, 58, 54])        # largest swing of the joints 1..3, seen from the belt
TOP, BOTTOM = 1.055, 0.375          # height of the first joint (under the belt) and of the hem


def name(side, c, k):
    return "%s_Coat%d_%d" % (side, c + 1, k + 1)


def label(mesh):
    """Bool per vertex: belongs to the coat (and everything the coat is sewn to). The skirt and the legs are one closed
    surface that meets inside at the waist, so two floods run over the edges, from the hem and from the boots."""
    n = len(mesh.vertices)
    co = np.empty(n * 3)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    _, idx = np.unique((co / 2e-5).round().astype(np.int64), axis=0, return_inverse=True)      # glTF splits at UV seams
    idx = idx.reshape(-1)
    m = idx.max() + 1
    P = np.zeros((m, 3))
    P[idx] = co
    ed = np.empty(len(mesh.edges) * 2, dtype=np.int64)
    mesh.edges.foreach_get("vertices", ed)
    ed = idx[ed.reshape(-1, 2)]
    nb = [[] for _ in range(m)]
    for a, b in ed:
        if a != b:
            nb[a].append(b)
            nb[b].append(a)
    dist = np.full(m, 1e9)
    lab = np.zeros(m, dtype=np.int8)
    heap = []
    for i in np.nonzero(P[:, 2] < 0.30)[0]:                 # boots
        dist[i] = 0
        lab[i] = 1
        heap.append((0.0, int(i)))
    r = np.hypot(P[:, 0], P[:, 1] + 0.03)
    hem = (P[:, 2] > 0.40) & (P[:, 2] < 0.52) & (r > 0.255)        # far outside of the calves
    for i in np.nonzero(hem)[0]:
        dist[i] = 0
        lab[i] = 2
        heap.append((0.0, int(i)))
    heapq.heapify(heap)
    speed = {1: 0.62, 2: 1.0}                                 # the legs are longer than the skirt
    while heap:
        d, a = heapq.heappop(heap)
        if d > dist[a]:
            continue
        s = speed[int(lab[a])]
        for b in nb[a]:
            q = d + s * math.dist(P[a], P[b])
            if q < dist[b]:
                dist[b] = q
                lab[b] = lab[a]
                heapq.heappush(heap, (q, b))
    return co, (lab == 2)[idx]


class Coat:
    def __init__(self, arm, body, rig):
        co, on = label(body.data)
        self.arm, self.rig = arm, rig
        sk = on & (co[:, 2] < TOP + 0.02)
        self.zs = np.linspace(TOP, BOTTOM, 12)
        self.edge = {}
        cen = (0.0, 0.02)
        ang = np.arctan2(co[:, 0] - cen[0], -(co[:, 1] - cen[1]))             # 0 = front, + = his left
        rad = np.hypot(co[:, 0] - cen[0], co[:, 1] - cen[1])
        self.rest = {}
        for s, sg in (("L", 1.0), ("R", -1.0)):
            fr, bk = [], []
            for z in self.zs:
                m = sk & (abs(co[:, 2] - z) < 0.035) & (ang * sg > 0)
                a = np.sort(ang[m] * sg)
                fr.append(a[int(len(a) * 0.004)])
                bk.append(a[int(len(a) * 0.996) - 1])
            self.edge[s] = (np.array(fr), np.array(bk))
            P = np.zeros((CHAINS, SEGS + 1, 3))
            for c in range(CHAINS):
                for k in range(SEGS + 1):
                    z = TOP + (BOTTOM - TOP) * k / SEGS
                    f, b = self.at(s, z)
                    u = 0.06 + 0.88 * c / (CHAINS - 1)
                    a = f + (b - f) * u
                    zz = max(z, BOTTOM + 0.05)
                    m = sk & (abs(co[:, 2] - zz) < 0.05) & (abs(ang * sg - a) < 0.14)
                    P[c, k] = (cen[0] + sg * math.sin(a) * rad[m].mean(), cen[1] - math.cos(a) * rad[m].mean(), z)
            self.rest[s] = P
        self._bones()
        self._weights(body, co, on, ang)

    def at(self, s, z):
        f, b = self.edge[s]
        x = (TOP - z) / (TOP - BOTTOM) * (len(self.zs) - 1)
        i = np.arange(len(self.zs))
        return np.interp(x, i, f), np.interp(x, i, b)

    def _bones(self):
        bpy.context.view_layer.objects.active = self.arm
        bpy.ops.object.mode_set(mode="EDIT")
        eb = self.arm.data.edit_bones
        for s in "LR":
            for c in range(CHAINS):
                par = eb["Hip"]
                for k in range(SEGS):
                    b = eb.new(name(s, c, k))
                    b.head, b.tail = self.rest[s][c, k], self.rest[s][c, k + 1]
                    b.parent = par
                    par = b
        bpy.ops.object.mode_set(mode="OBJECT")
        self.rig.refresh()

    def _weights(self, body, co, on, ang):
        vg = body.vertex_groups
        idx = {g.index: g.name for g in vg}
        hip = vg["Hip"].index
        for s in "LR":
            for c in range(CHAINS):
                for k in range(SEGS):
                    vg.new(name=name(s, c, k))
        gi = {g.name: g.index for g in vg}
        legs = {i for i, n in idx.items() if n[2:].startswith(("Thigh", "Calf", "Knee", "Foot", "Toe"))}
        n_on = 0
        for i in np.nonzero(on)[0]:
            i = int(i)
            v = body.data.vertices[i]
            W = {}
            for g in v.groups:
                j = hip if g.group in legs else g.group         # the belt and the skirt do not follow the thighs
                W[j] = W.get(j, 0) + g.weight
            z = co[i, 2]
            c = la.smooth((TOP + 0.035 - z) / 0.12)
            if c > 0:
                n_on += 1
                s = "L" if ang[i] > 0 else "R"
                f, b = self.at(s, max(z, BOTTOM))
                u = (abs(ang[i]) - f) / max(1e-3, b - f)
                x = min(max((u - 0.06) / 0.88 * (CHAINS - 1), 0), CHAINS - 1)
                y = min(max((TOP - z) / (TOP - BOTTOM) * SEGS - 0.5, 0), SEGS - 1)
                tot = sum(W.values()) or 1
                W = {j: w / tot * (1 - c) for j, w in W.items()}
                x0, y0 = min(int(x), CHAINS - 2), min(int(y), SEGS - 2)
                for dx, wx in ((0, 1 - (x - x0)), (1, x - x0)):
                    for dy, wy in ((0, 1 - (y - y0)), (1, y - y0)):
                        if wx * wy > 0:
                            W[gi[name(s, x0 + dx, y0 + dy)]] = c * wx * wy
            for g in [g.group for g in v.groups]:
                vg[g].remove([i])
            for j, w in W.items():
                if w > 0.002:
                    vg[j].add([i], w, "REPLACE")
        print("coat: skirt vertices", n_on, "of", len(co))

    # ---------------------------------------------------------------- simulation
    def bake(self, poses, fps, loop, wind=(0, 0, 0), cycles=4):
        """Adds the coat bones to every pose. wind: velocity of the air relative to the body (m/s), or f(t) -> vector."""
        rig = self.rig
        n = len(poses)
        Ms = [rig.fk(p) for p in poses]
        X0 = np.stack([self.rest["L"], self.rest["R"]]).reshape(-1, 3)              # side, chain, k
        hom = np.c_[X0, np.ones(len(X0))]
        G = np.stack([hom @ np.array(rig.delta(M, "Hip")).T[:, :3] for M in Ms])
        g0 = Vector((0, 0, -9.8))
        GR = np.array([list(g0 - rig.delta(M, "Hip").to_3x3() @ g0) for M in Ms])       # 0 while he stands upright
        caps = []
        for s in "LR":
            caps += [(s + "_Thigh", s + "_Calf", 0.098, 0.082), (s + "_Calf", s + "_Foot", 0.080, 0.062)]
        A = np.array([[list(M[a].translation) for a, b, _, _ in caps] for M in Ms])
        B = np.array([[list(M[b].translation) for a, b, _, _ in caps] for M in Ms])
        ra, rb = np.array([c[2] for c in caps]), np.array([c[3] for c in caps])
        S = (2, CHAINS, SEGS + 1)
        CL, SL = np.cos(LIMIT)[None, None, :, None], np.sin(LIMIT)[None, None, :, None]
        L = np.linalg.norm(np.diff(X0.reshape(*S, 3), axis=2), axis=-1)
        side = np.linalg.norm(np.diff(X0.reshape(*S, 3), axis=1), axis=-1)
        out0 = np.c_[X0[:, 0], X0[:, 1] - 0.02, np.zeros(len(X0))]
        out0 /= np.linalg.norm(out0, axis=1, keepdims=True)
        O = np.stack([out0 @ np.array(rig.delta(M, "Hip").to_3x3()).T for M in Ms])
        kshape = np.tile(np.array([0.0, 80.0, 45.0, 30.0]), 2 * CHAINS)[:, None]
        sub = max(1, int(round(384 / fps)))
        dt = 1.0 / (fps * sub)
        pre = int(fps * 1.0)
        seq = ([0] * pre + list(range(n))) if not loop else list(range(n)) * cycles
        rec0 = len(seq) - n
        P = G[0].copy()
        V = np.zeros_like(P)
        out = []
        prev = seq[0] if not loop else n - 1
        free = np.tile(np.arange(SEGS + 1) > 0, 2 * CHAINS)

        def collide(Q, a, b, o):
            """Q points; pushes them out of the leg capsules, along the way out of the coat."""
            for j in range(len(caps)):
                ab = b[j] - a[j]
                t = np.clip(((Q - a[j]) @ ab) / (ab @ ab), 0, 1)
                d = Q - (a[j] + t[:, None] * ab)
                r = ra[j] + (rb[j] - ra[j]) * t
                l = np.linalg.norm(d, axis=1)
                hit = l < r
                if hit.any():
                    dirn = d / np.maximum(l, 1e-6)[:, None] + 0.9 * o
                    dirn /= np.maximum(np.linalg.norm(dirn, axis=1), 1e-6)[:, None]
                    # distance along dirn to the surface
                    dd = np.einsum("ij,ij->i", d, dirn)
                    q = -dd + np.sqrt(np.maximum(dd * dd + r * r - l * l, 0))
                    Q = Q + (dirn * q[:, None]) * hit[:, None]
            return Q
        for step, f in enumerate(seq):
            w = np.array(wind(f / fps) if callable(wind) else wind, float)
            for u in range(sub):
                t = (u + 1) / sub
                mix = lambda Z: Z[prev] + (Z[f] - Z[prev]) * t
                g, gr, a, b, o = mix(G), mix(GR), mix(A), mix(B), mix(O)
                acc = gr + 3.2 * (w - V) + kshape * (g - P)
                old = P.copy()
                P = P + (V + acc * dt) * dt
                for _ in range(4):
                    q = P.reshape(*S, 3)
                    q[:, :, 0] = g.reshape(*S, 3)[:, :, 0]
                    for k in range(SEGS):                       # length, from the belt down
                        d = q[:, :, k + 1] - q[:, :, k]
                        q[:, :, k + 1] = q[:, :, k] + d * (L[:, :, k] / np.maximum(np.linalg.norm(d, axis=-1), 1e-6))[..., None]
                    d = q[:, 1:] - q[:, :-1]                      # neighbours of the same half
                    l = np.linalg.norm(d, axis=-1)
                    e = d * (0.35 * (1 - np.clip(l, side * 0.86, side * 1.10) / np.maximum(l, 1e-6)))[..., None]
                    e[:, :, 0] = 0
                    q[:, :-1] += e
                    q[:, 1:] -= e
                    d = q[:, :, 2:] - q[:, :, :-2]                # leather: it bends, but does not fold
                    l = np.linalg.norm(d, axis=-1)
                    full = L[:, :, 1:] + L[:, :, :-1]
                    e = d * (0.4 * np.maximum(0, full * 0.93 / np.maximum(l, 1e-6) - 1))[..., None]
                    q[:, :, 2:] += e
                    gq = g.reshape(*S, 3)                        # it never swings further than LIMIT from its place on the hip
                    r0 = gq[:, :, 1:] - gq[:, :, :1]
                    d = q[:, :, 1:] - q[:, :, :1]
                    lr, ld = np.linalg.norm(r0, axis=-1, keepdims=True), np.maximum(np.linalg.norm(d, axis=-1, keepdims=True), 1e-6)
                    u0, u1 = r0 / lr, d / ld
                    cs = np.sum(u0 * u1, axis=-1, keepdims=True)
                    side_ = u1 - u0 * cs
                    side_ /= np.maximum(np.linalg.norm(side_, axis=-1, keepdims=True), 1e-6)
                    q[:, :, 1:] = np.where(cs < CL, q[:, :, :1] + (u0 * CL + side_ * SL) * ld, q[:, :, 1:])
                    P = q.reshape(-1, 3)
                    P = np.where(free[:, None], collide(P, a, b, o), P)
                    q = P.reshape(*S, 3)                         # middles of the segments and between the chains
                    for (i0, i1) in (((slice(None), slice(None), slice(0, -1)), (slice(None), slice(None), slice(1, None))),
                                     ((slice(None), slice(0, -1), slice(1, None)), (slice(None), slice(1, None), slice(1, None)))):
                        mid = (q[i0] + q[i1]) / 2
                        sh = mid.shape
                        oo = ((o.reshape(*S, 3)[i0] + o.reshape(*S, 3)[i1]) / 2).reshape(-1, 3)
                        mv = (collide(mid.reshape(-1, 3), a, b, oo) - mid.reshape(-1, 3)).reshape(sh)
                        q[i0] += mv * 0.7
                        q[i1] += mv * 0.7
                    P = q.reshape(-1, 3)
                    P[:, 2] = np.maximum(P[:, 2], 0.025)
                q = P.reshape(*S, 3)
                q[:, :, 0] = g.reshape(*S, 3)[:, :, 0]
                for k in range(SEGS):
                    d = q[:, :, k + 1] - q[:, :, k]
                    q[:, :, k + 1] = q[:, :, k] + d * (L[:, :, k] / np.maximum(np.linalg.norm(d, axis=-1), 1e-6))[..., None]
                P = q.reshape(-1, 3)
                V = (P - old) / dt
                sp = np.linalg.norm(V, axis=1, keepdims=True)
                V *= np.minimum(1, 6.0 / np.maximum(sp, 1e-6)) * 0.9985
            prev = f
            if step >= rec0:
                out.append(P.copy())
        res = []
        for i, (p, M, q) in enumerate(zip(poses, Ms, out)):
            q = q.reshape(*S, 3)
            p = dict(p)
            for si, s in enumerate("LR"):
                for c in range(CHAINS):
                    lo, hi = max(0, c - 1), min(CHAINS - 1, c + 1)
                    par = M["Hip"]
                    for k in range(SEGS):
                        def fr(Z):
                            d = Vector(Z[c, k + 1] - Z[c, k])
                            nl = Vector(Z[hi, k] + Z[hi, k + 1] - Z[lo, k] - Z[lo, k + 1])
                            return la.frame(d, nl)
                        nme = name(s, c, k)
                        rot = fr(q[si]) @ fr(self.rest[s]).transposed()
                        base = par @ rig.rel[nme]
                        want = rot @ rig.R[nme].to_3x3()
                        bs = (base.to_3x3().inverted() @ want).to_quaternion().normalized().to_matrix().to_4x4()
                        p[nme] = bs
                        par = base @ bs
            res.append(p)
        return res
