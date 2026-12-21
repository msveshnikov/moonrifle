"""Felix the black cat -> assets/characters/felix.gltf, textures/felix_*.jpg, felix_fx.png (R = amber eyes), felix.json

blender -b --factory-startup -P blender/scripts/build_felix.py -- [--no-export]

Body: blender/tripo/raw/felix_rigged.glb. Tripo's rig has no right hind leg, so the cat gets a skeleton of its own with the bone names
of the forest beasts and all clips are made here with lib_beast (feet locked by IK).
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_creatures as bc
import lib_anim as la
import lib_beast as lb
from beast_clips import seq
from lib_beast import K

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
sin, cos, pi = math.sin, math.cos, math.pi
YAW = -79                    # the raw cat looks along +X with the body turned 11 degrees
BACK = 0.475                 # raw height of the back behind the mane
SHOULDER = 0.35

# joints in raw units, front = -Y: bone -> (parent, head, tail)
J = {
    "root": (None, (0, .05, .30), (0, -.05, .30)),
    "hips": ("root", (0, .28, .36), (0, .12, .38)),
    "spine1": ("root", (0, .12, .38), (0, -.06, .40)),
    "spine2": ("spine1", (0, -.06, .40), (0, -.16, .47)),
    "neck": ("spine2", (0, -.16, .47), (.03, -.21, .56)),
    "head": ("neck", (.03, -.21, .56), (.06, -.27, .78)),
    "ear_l": ("head", (.21, -.20, .72), (.23, -.20, .82)),
    "ear_r": ("head", (-.01, -.34, .73), (-.01, -.36, .83)),
    "tail1": ("hips", (.005, .345, .39), (.017, .43, .48)),
    "tail2": ("tail1", (.017, .43, .48), (.01, .43, .63)),
    "tail3": ("tail2", (.01, .43, .63), (0, .47, .80)),
    "leg_fl_up": ("spine2", (.10, -.17, .32), (.11, -.15, .18)),
    "leg_fl_low": ("leg_fl_up", (.11, -.15, .18), (.125, -.19, .05)),
    "leg_fl_paw": ("leg_fl_low", (.125, -.19, .05), (.13, -.26, .015)),
    "leg_fr_up": ("spine2", (-.09, -.19, .32), (-.105, -.175, .18)),
    "leg_fr_low": ("leg_fr_up", (-.105, -.175, .18), (-.11, -.215, .05)),
    "leg_fr_paw": ("leg_fr_low", (-.11, -.215, .05), (-.10, -.285, .015)),
    "leg_bl_up": ("hips", (.09, .24, .33), (.11, .19, .19)),
    "leg_bl_low": ("leg_bl_up", (.11, .19, .19), (.105, .315, .08)),
    "leg_bl_paw": ("leg_bl_low", (.105, .315, .08), (.10, .23, .015)),
    "leg_br_up": ("hips", (-.09, .22, .33), (-.125, .15, .19)),
    "leg_br_low": ("leg_br_up", (-.125, .15, .19), (-.145, .27, .08)),
    "leg_br_paw": ("leg_br_low", (-.145, .27, .08), (-.155, .185, .015)),
}


def vertex_colors(mesh, im):
    """Base colour under every vertex."""
    w, h = im.size
    px = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)[..., :3]
    C = np.zeros((len(mesh.data.vertices), 3))
    for l, d in zip(mesh.data.loops, mesh.data.uv_layers.active.data):
        C[l.vertex_index] = px[int(d.uv.y * h) % h, int(d.uv.x * w) % w]
    return C, px


def amber(c):
    return (c[..., 0] > 0.45) & (c[..., 1] > 0.25) & (c[..., 2] < 0.45 * c[..., 0])


def skeleton():
    ad = bpy.data.armatures.new("felix_rig")
    arm = bpy.data.objects.new("felix_rig", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (p, h, t) in J.items():
        b = ad.edit_bones.new(n)
        b.head, b.tail = h, t
        b.parent = ad.edit_bones[p] if p else None
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def bind(arm, mesh, C):
    """Heat weights; what the solver misses copies the nearest solved vertex. Head, collar and pendant are rigid."""
    mesh.parent = None
    mesh.modifiers.clear()
    mesh.vertex_groups.clear()
    w = bpy.data.objects.new("weld", mesh.data.copy())                  # the glTF mesh is split along UV seams: solve on a welded copy
    bpy.context.scene.collection.objects.link(w)
    bm = bmesh.new()
    bm.from_mesh(w.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(w.data)
    bm.free()
    bpy.ops.object.select_all(action="DESELECT")
    w.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names = [g.name for g in w.vertex_groups]
    Q = np.array([v.co[:] for v in w.data.vertices])
    V = np.zeros((len(Q), len(names)))
    for v in w.data.vertices:
        for g in v.groups:
            V[v.index, g.group] = g.weight
    ok = V.sum(1) > 0.2

    def tree(ix):
        kd = KDTree(len(ix))
        for i in ix:
            kd.insert(Vector(Q[i]), int(i))
        kd.balance()
        return kd
    kd = tree(np.where(ok)[0])
    for i in np.where(~ok)[0]:
        V[i] = V[kd.find(Vector(Q[i]))[1]]
    e = np.array([e.vertices[:] for e in w.data.edges])
    for _ in range(6):                                                  # smoother joints
        S, n = V.copy(), np.ones(len(V))
        for a, b in (e.T, e.T[::-1]):
            np.add.at(S, a, V[b])
            np.add.at(n, a, 1)
        V = S / n[:, None]
    P = np.array([v.co[:] for v in mesh.data.vertices])
    kd = tree(range(len(Q)))
    W = V[[kd.find(Vector(p))[1] for p in P]]
    bpy.data.objects.remove(w, do_unlink=True)
    mesh.parent = arm
    mesh.modifiers.new("Armature", "ARMATURE").object = arm
    W /= W.sum(1, keepdims=True)
    col = names.index
    # above the collar plane everything belongs to the head
    d = P[:, 2] - (0.615 - 0.36 * P[:, 0] + 0.48 * P[:, 1])
    k = np.clip(d / 0.04, 0, 1) * (P[:, 1] < 0.02)
    k = (k * k * (3 - 2 * k))[:, None]
    ears = [col("ear_l"), col("ear_r")]
    H = np.zeros_like(W)
    e = np.clip(W[:, ears] * (P[:, 2:3] > 0.72), 0, 1)
    H[:, ears] = e
    H[:, col("head")] = 1 - e.sum(1)
    W = W * (1 - k) + H * k
    metal = (C.min(1) > 0.30) & (abs(d) < 0.13) & (P[:, 1] < 0.0) & (P[:, 2] > 0.33)
    W[metal] = 0
    W[metal, col("neck")] = 1
    for i, n in enumerate(names):
        g = mesh.vertex_groups.new(name=n)
        for j in np.where(W[:, i] > 0.01)[0]:
            g.add([int(j)], float(W[j, i]), "REPLACE")
    print("   heat missed", int((~ok).sum()), "metal", int(metal.sum()), "head", int((k[:, 0] > .5).sum()))


def clips(B, yaw):
    h = B.lh

    def body(d=None):
        """The head of the model is turned to its left: every pose turns it back."""
        d = dict(d or {})
        for b, s in (("neck", .4), ("head", .6)):
            a = d.get(b, (0, 0, 0))
            d[b] = (a[0], a[1] + yaw * s, a[2])
        return d

    def wag(t, n=1, a=12):
        return B.tail(2 * pi * n * t, a, 3)

    def flick(t, c):
        return sin(pi * min(1, max(0, (t - c) / 0.05))) * 22

    def idle(t):
        w = 2 * pi * t
        look = K(t, (.15, 0), (.30, 1), (.55, 1), (.68, 0))
        return B.pose(body({"spine1": (.8 * sin(2 * w), 0, 0), "spine2": (.8 * sin(2 * w), 0, 0), "neck": (0, 10 * look, 0), "head": (2 * sin(w), 14 * look, 5 * look),
                            "ear_l": (0, 0, flick(t, .4)), "ear_r": (0, 0, -flick(t, .75)), **wag(t, 1, 13)}), (0, 0, -.008 * h * (1 - cos(2 * w))))

    def walk(p):
        w = 2 * pi * p
        return ((.02 * h * sin(w), 0, .014 * h * cos(2 * w)), (.7 * sin(2 * w), 0, 1.6 * sin(w)),
                body({"spine1": (0, 3 * sin(w), 0), "spine2": (0, 2.5 * sin(w), 0), "hips": (0, -4 * sin(w), 0),
                      "neck": (-3 + 2 * sin(2 * w + .6), -2.5 * sin(w), 0), "head": (2, -3 * sin(w), 0), **B.tail(w, 9, 4)}))
    wp, v = B.gait(0.67, 0.85 * h, 0.62, {"bl": 0, "fl": .25, "br": .5, "fr": .75}, .16 * h, .07 * h, walk)

    front = Vector((0, (B.leg["fl"]["c"].y + B.leg["fr"]["c"].y) / 2, h))

    def sat(k, x=None, up=0.0):
        """k: 0 standing .. 1 sitting."""
        x = x or {}
        tr = 34 * k
        d = {"hips": (-4 * k, 0, 0), "spine1": (2 * k, 0, 0), "spine2": (4 * k, 0, 0), "neck": (-14 * k, 0, 0), "head": (-22 * k, 0, 0),
             "tail1": (24 * k, 14 * k, 0), "tail2": (8 * k, 24 * k, 0), "tail3": (0, 30 * k, 0)}
        for b, a in x.items():
            c = d.get(b, (0, 0, 0))
            d[b] = tuple(p + q for p, q in zip(c, a))
        ft = {"fl": (0, -.16 * h * k, 0, 0), "fr": (0, -.10 * h * k, 0, 0), "bl": (.10 * h * k, .50 * h * k, 0, 0), "br": (-.10 * h * k, .62 * h * k, 0, 0)}
        return B.pose(body(d), (0, -.12 * h * k, (-.05 * sin(pi * k) - .02 * k) * h + up), (tr, 0, 0), front, ft)

    def sit_idle(t):
        w = 2 * pi * t
        look = K(t, (.08, 0), (.20, 1), (.42, 1), (.55, -.5), (.80, -.5), (.94, 0))
        fl = K(t, (.30, 0), (.36, 1), (.44, -.4), (.52, 0)) + K(t, (.70, 0), (.76, 1), (.84, -.4), (.92, 0))
        return sat(1, {"neck": (0, 10 * look, 0), "head": (1.5 * sin(w), 18 * look, 7 * look), "spine2": (.8 * sin(3 * w), 0, 0),
                       "tail2": (0, 10 * fl, 0), "tail3": (-12 * fl, 26 * fl, 0), "ear_l": (0, 0, flick(t, .25)), "ear_r": (0, 0, -flick(t, .62))}, .004 * h * sin(3 * w))

    z = -B.belly() - .03 * h

    def lain(k, x=None, up=0.0):
        """k: 0 standing .. 1 lying on the belly with the paws in front."""
        a, b = K(k, (0, 0), (.65, 1)), K(k, (.25, 0), (1, 1))          # the front goes down first
        d = {"spine2": (-2 * b, 0, 0), "neck": (4 * k, 0, 0), "head": (-2 * k, 0, 0), "tail1": (52 * k, 22 * k, 0), "tail2": (22 * k, 34 * k, 0), "tail3": (8 * k, 38 * k, 0)}
        for n, q in (x or {}).items():
            c = d.get(n, (0, 0, 0))
            d[n] = tuple(p + r for p, r in zip(c, q))
        ft = {"fl": (0, .42 * h * a, 0, 0), "fr": (0, .34 * h * a, 0, 0), "bl": (.14 * h * b, .42 * h * b, 0, 0), "br": (-.14 * h * b, .50 * h * b, 0, 0)}
        return B.pose(body(d), (0, 0, z * (a + b) / 2 + up), (-14 * (a - b) + 15 * b, 0, 0), front, ft)

    def lie(t):
        w = 2 * pi * t
        nod = .5 - .5 * cos(w)
        return lain(1, {"neck": (-6 * nod, 0, 0), "head": (-9 * nod, 0, 3 * nod), "spine1": (.8 * sin(3 * w), 0, 0), "tail3": (0, 14 * sin(2 * w), 0),
                        "ear_l": (0, 0, flick(t, .55))}, .006 * h * sin(3 * w))

    def stretch(t):
        """A long cat stretch: chest to the floor, rump up, then back."""
        k = K(t, (0, 0), (.30, 1), (.66, 1), (1, 0))
        q = sin(26 * pi * t) * K(t, (.35, 0), (.42, 1), (.58, 1), (.66, 0))
        d = {"spine1": (-3 * k, 0, 0), "spine2": (9 * k, 0, 0), "neck": (20 * k, 0, 0), "head": (16 * k + .8 * q, 0, 0),
             "tail1": (-22 * k, 0, 0), "tail2": (-10 * k, 6 * q, 0), "tail3": (10 * k, 6 * q, 0), "ear_l": (-14 * k, 0, 0), "ear_r": (-14 * k, 0, 0)}
        ft = {"fl": (0, .62 * h * k, 0, 0), "fr": (0, .55 * h * k, 0, 0), "bl": (0, 0, 0, 0), "br": (0, 0, 0, 0)}
        back = Vector((0, B.leg["bl"]["c"].y, h))
        return B.pose(body(d), (0, .02 * h * k, -.04 * h * k), (-25 * k, 0, 0), back, ft)

    return {"idle": ([idle(i / 96) for i in range(96)], True, {}),
            "walk": (wp, True, {"speed": round(v, 2), "foot_slide_m": round(B.contact_drift(wp, v), 4)}),
            "sit": (seq(.9, lambda t: sat(la.smooth(t))), False, {"next": "sit_idle"}),
            "sit_idle": ([sit_idle(i / 120) for i in range(120)], True, {}),
            "lie_down": (seq(1.2, lain), False, {"next": "lie"}),
            "lie": ([lie(i / 120) for i in range(120)], True, {}),
            "stretch": (seq(2.4, stretch), False, {})}


def main():
    src, mesh, rig, _ = bc.load(os.path.join(bc.ROOT, "blender", "tripo", "raw", "felix_rigged.glb"))
    la.transform_rig(src, [mesh], Matrix.Rotation(math.radians(YAW), 4, "Z"))
    im = next(n.image for n in mesh.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and "basecolor" in n.image.name)
    C, px = vertex_colors(mesh, im)
    P = np.array([v.co[:] for v in mesh.data.vertices])
    E = P[amber(C) & (P[:, 2] > .5) & (P[:, 1] < -.1)]
    m = E.mean(0)
    ax = np.linalg.svd((E - m)[:, :2])[2][0]
    ax = ax if ax[0] > 0 else -ax                                       # from its right eye to the left one
    side = (E - m)[:, :2] @ ax
    eyes = [Vector(E[side < 0].mean(0)), Vector(E[side > 0].mean(0))]
    yaw = -math.degrees(math.atan2(ax[1], ax[0]))
    print("   eyes", [tuple(round(x, 3) for x in e) for e in eyes], "head yaw", round(yaw, 1))

    arm = skeleton()
    bind(arm, mesh, C)
    bpy.data.objects.remove(src, do_unlink=True)
    s = SHOULDER / BACK
    T = Matrix.Scale(s, 4)
    la.transform_rig(arm, [mesh], T)
    eyes = [T @ e for e in eyes]
    mesh.name = mesh.data.name = "felix_body"
    rig = la.Rig(arm)
    B = lb.Beast(rig, mesh)
    out = clips(B, yaw)
    info = bc.finish("felix", arm, rig, B, out, tuple(out))

    f = Vector((ax[1], -ax[0], 0))                                       # where the face looks in the rest pose
    for n, e in zip(("MARK_eye_r", "MARK_eye_l"), eyes):
        bc.socket(arm, n, "head", e, f, 0.03)
    bc.socket(arm, "MARK_head_top", "head", Vector((eyes[0].x, eyes[0].y, .84 * s)) - f * 0.1, f, 0.03)
    size = 1024
    R = lb.paint_mask(mesh, size, [(e, .075 * s, 1.5) for e in eyes])
    st = max(1, px.shape[0] // size)
    R *= amber(px[st // 2::st, st // 2::st][:size, :size])
    bc.save_textures(mesh, "felix", {"basecolor": 1024, "normal": 1024, "rm": 512})
    bc.save_mask("felix", R, np.zeros_like(R))
    if "--no-export" not in ARGS:
        la.export_gltf(os.path.join(bc.OUT, "felix.gltf"), arm)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(bc.ROOT, "blender", "felix_reskin.blend"), compress=True)
    P = np.array([v.co[:] for v in mesh.data.vertices])
    sz = np.ptp(P, axis=0)
    data = {"scene": "res://assets/characters/felix.gltf", "tris": sum(len(p.vertices) - 2 for p in mesh.data.polygons), "bones": len(rig.order),
            "shoulder_m": SHOULDER, "size_m": [round(float(x), 2) for x in (sz[0], sz[2], sz[1])], "walk_speed": info["walk"]["speed"],
            "eye_color": [1.0, 0.62, 0.10], "clips": info}
    json.dump(data, open(os.path.join(bc.OUT, "felix.json"), "w"), indent=1)
    print("FELIX", {k: v for k, v in data.items() if k != "clips"}, "walk", info["walk"], "eye px", int((R > .5).sum()))


if __name__ == "__main__":
    main()
