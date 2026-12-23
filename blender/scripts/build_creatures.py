"""Forest beasts -> assets/characters/<name>.gltf, textures/<name>_fx.png (R eyes, G weak spot), creatures.json

blender -b --factory-startup -P blender/scripts/build_creatures.py -- [wolf fox bear hare squirrel hedgehog boar] [--no-export]

Six animals come from assets/characters/animals/*.glb (Tripo bodies of the `forest` game, clips idle, walk, run, eat, sleep, jump),
the boar from blender/tripo/raw/boar_rigged.glb. Meshes are kept; idle, eat, sleep and jump are kept (feet re-planted); walk and
run are re-made with locked feet; attack, hurt, death (bear: roar, boar: charge) come from beast_clips.py.
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_anim as la
import lib_beast as lb
import lib_render as lr
from beast_clips import clips_for
from lib_beast import LEGS

ROOT = lr.ROOT
OUT = os.path.join(ROOT, "assets", "characters")
TEX = os.path.join(OUT, "textures")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
D = math.radians
sin, cos, pi = math.sin, math.cos, math.pi

BOAR = {"Root": "root", "Spine_0": "hips", "Spine_1": "spine1", "Head_0": "spine2", "Head_1": "neck", "Head_2": "head",
        "Head_3": "ear_l", "bone_8": "ear_r", "bone_9": "leg_fl_up", "bone_10": "leg_fl_low", "0_Left_Limb_0": "leg_fl_paw",
        "bone_13": "leg_fr_up", "bone_14": "leg_fr_low", "0_Right_Limb_0": "leg_fr_paw", "bone_17": "leg_bl_up",
        "bone_18": "leg_bl_low", "1_Left_Limb_0": "leg_bl_paw", "bone_22": "leg_br_up", "1_Right_Limb_0": "leg_br_low",
        "1_Right_Limb_1": "leg_br_paw", "bone_27": "tail1", "bone_29": "tail2", "Tail_0": "tail3"}

# size: ("withers"|"head"|"top", metres). walk: (period s, stride / leg height). run: (period, stride, share of the cycle on the ground).
# eyes: picks in head pictures (view azimuth, u, v) around eye_bone, pic = picture size in raw units, eye_r = radius in raw units.
# weak: (ray origin, ray direction), origin in units of the body box: x from the middle, y 0 (nose) .. 1 (tail), z 0 .. 1.
SPEC = {
    "wolf": dict(size=("withers", 0.90), reparent=["x_bone_21", "x_bone_26"], chest="spine2", eye_bone="head", pic=0.30,
                 eyes=[(-50, .585, .474), (50, .397, .474)], eye_r=0.014, weak=((0, -.2, .52), (0, 1, .02)), weak_r=0.13,
                 walk=(.9, .80), run=(.46, 1.25, .30), damage=18, sight=16),
    "fox": dict(size=("withers", 0.60), reparent=["x_bone_25", "x_Spine_5", "x_bone_30", "x_bone_31"], chest="spine2",
                eye_bone="x_bone_11", pic=0.22, eyes=[(-50, .48, .398), (50, .508, .398)], eye_r=0.011,
                weak="forehead", weak_r=0.10, walk=(.75, .78), run=(.42, 1.35, .28), damage=12, sight=14),
    "bear": dict(size=("withers", 1.40), reparent=["leg_fl_up", "leg_fr_up", "x_bone_16", "x_bone_17"], chest="spine2",
                 eye_bone="head", pic=0.45, eyes=[(-50, .777, .570), (50, .235, .570)], eye_r=0.017,
                 weak=((0, -.2, .40), (0, 1, .02)), weak_r=0.18, walk=(1.2, .72), run=(.62, .95, .34), damage=40, sight=13),
    "hare": dict(size=("head", 0.45), reparent=["leg_fl_up", "leg_fr_up"], chest="spine1", eye_bone="head", pic=0.17,
                 eyes=[(-50, .36, .398), (50, .64, .398)], eye_r=0.015, weak=((0, .60, 1.2), (0, 0, -1)), weak_r=0.09, hop=True,
                 walk=(.62, .9), run=(.40, 1.6, .12), damage=6, sight=12),
    "squirrel": dict(size=("head", 0.30), reparent=[], chest="spine2", eye_bone="head", pic=0.12,
                     eyes=[(-50, .444, .346), (50, .55, .346)], eye_r=0.0105, weak="tail", weak_r=0.075, hop=True,
                     walk=(.5, .9), run=(.34, 1.7, .12), damage=5, sight=12),
    "hedgehog": dict(size=("top", 0.30), reparent=["leg_fl_up", "leg_fr_up"], chest="spine1", eye_bone="head", pic=0.15,
                     eyes=[(-50, .39, .544), (50, .589, .54)], eye_r=0.0085, weak=((0, .48, -.6), (0, .0, 1)), weak_r=0.08,
                     walk=(.46, 1.1), run=(.25, 1.5, .4), damage=8, sight=9),
    "boar": dict(size=("withers", 0.90), reparent=[], chest="spine2", eye_bone="head", pic=0.40, raw="boar_rigged.glb", map=BOAR,
                 eyes=[(-50, .363, .50), (50, .709, .504)], eye_r=0.013, weak="forehead", weak_r=0.12,
                 walk=(.9, .74), run=(.44, 1.25, .30), damage=28, sight=14),
}


def shoulder_height(rig, mesh):
    """Withers: top of the back above the front legs."""
    P = np.array([v.co[:] for v in mesh.data.vertices])
    y = (rig.head("leg_fl_up").y + rig.head("leg_fr_up").y) / 2
    L = P[:, 1].max() - P[:, 1].min()
    w = P[(abs(P[:, 1] - y - 0.03 * L) < 0.05 * L) & (abs(P[:, 0]) < 0.05 * L)]
    return float(np.percentile(w[:, 2], 90))


def load(path, rename=None):
    """Raw GLB -> armature, mesh, Rig, sampled clips; the scene is left without actions."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = la.FPS
    bpy.ops.import_scene.gltf(filepath=path)
    for o in list(bpy.data.objects):
        if o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o, do_unlink=True)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    if rename is not None:
        for b in arm.data.bones:
            s = b.name.split("::")[-1]
            b.name = rename.get(s, "x_" + s)
    rig = la.Rig(arm)
    samples = {}
    for act in list(bpy.data.actions):
        a, b = act.frame_range
        samples[act.name] = [rig.sample(act, f) for f in range(int(a), int(b) + 1)]
    arm.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    for a in list(mesh.data.color_attributes):
        mesh.data.color_attributes.remove(a)
    return arm, mesh, rig, samples


def save_textures(mesh, name, sizes):
    m = mesh.data.materials[0]
    m.name = "M_creature_" + name
    os.makedirs(TEX, exist_ok=True)
    for n in m.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            kind = next((k for k in ("basecolor", "normal", "rm") if k in n.image.name), "basecolor")
            cs = n.image.colorspace_settings.name
            if n.image.size[0] > sizes[kind]:
                n.image.scale(sizes[kind], sizes[kind])
            p = os.path.join(TEX, "%s_%s.jpg" % (name, kind))
            n.image.file_format = "JPEG"
            n.image.filepath_raw = p
            n.image.save(quality=90)
            new = bpy.data.images.load(p)
            new.colorspace_settings.name = cs
            n.image = new


def save_mask(name, R, G):
    n = R.shape[0]
    px = np.zeros((n, n, 4), np.float32)
    px[..., 0], px[..., 1], px[..., 3] = R, G, 1
    im = bpy.data.images.new(name + "_fx", n, n, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = os.path.join(TEX, name + "_fx.png")
    im.file_format = "PNG"
    im.save()


def socket(arm, name, bone, pos, front, size=0.1):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = size
    bpy.context.scene.collection.objects.link(e)
    e.parent = arm
    e.parent_type = "BONE"
    e.parent_bone = bone
    arm.data.pose_position = "REST"                        # the NLA clips must not move the bone while the socket is placed
    bpy.context.view_layer.update()
    e.matrix_world = Matrix.Translation(pos) @ front.to_track_quat("-Y", "Z").to_matrix().to_4x4()
    bpy.context.view_layer.update()
    arm.data.pose_position = "POSE"
    return e


def bvh_of(mesh, T=None):
    return BVHTree.FromPolygons([(T @ v.co) if T else v.co for v in mesh.data.vertices], [p.vertices[:] for p in mesh.data.polygons])


def finish(name, arm, rig, B, out, order):
    """Bakes the clips and returns their description."""
    acts, info = [], {}
    for k in [k for k in order if k in out]:
        ps, loop, extra = out[k]
        acts.append(rig.bake(k, ps, loop))
        info[k] = dict({"length": round((len(ps) - (0 if loop else 1)) / la.FPS, 3), "loop": loop}, **extra)
        low = [B.skin.lowest(p) for p in ps[::2]]
        print("   %-9s %-9s lowest skin %.3f .. %.3f" % (name, k, min(low), max(low)))
    rig.nla(acts)
    return info


def build(name):
    S = SPEC[name]
    raw = "raw" in S
    path = os.path.join(ROOT, "blender", "tripo", "raw", S["raw"]) if raw else os.path.join(OUT, "animals", name + ".glb")
    arm, mesh, rig, samples = load(path, S.get("map"))
    old = la.snapshot(rig)
    if raw:
        samples = {}

    # --- eyes, in raw units with the front at -Y
    turn = Matrix.Rotation(D(-90 if raw else 180), 4, "Z")
    bvh = bvh_of(mesh, turn)
    c = turn @ rig.head(S["eye_bone"]) + Vector((0, -S["pic"] * 0.3, 0))
    eyes = []
    for az, u, v in S["eyes"]:
        d = Vector((sin(D(az)), -cos(D(az)), 0.1)).normalized()
        q = (-d).to_track_quat("-Z", "Y")
        o = c + q @ Vector(((u - 0.5) * S["pic"] * 1.5, (0.5 - v) * S["pic"] * 1.5, 0)) + d * 3
        eyes.append(bvh.ray_cast(o, -d)[0])

    # --- size, front -Y, the middle of the four legs at the origin
    la.transform_rig(arm, [mesh], turn)
    rig.refresh()
    P = np.array([v.co[:] for v in mesh.data.vertices])
    kind, target = S["size"]
    if kind == "withers":
        cur = shoulder_height(rig, mesh)
    elif kind == "head":                                   # top of the skull between the ears
        cur = rig.head("ear_l").lerp(rig.head("ear_r"), 0.5).z
    else:
        cur = P[:, 2].max()
    zmin = P[:, 2].min()
    s = target / (cur - zmin)
    mid = sum((rig.head("leg_%s_up" % l) for l in LEGS), Vector()) / 4
    T2 = Matrix.Scale(s, 4) @ Matrix.Translation(Vector((-mid.x, -mid.y, -zmin)))
    la.transform_rig(arm, [mesh], T2)
    eyes = [T2 @ e for e in eyes]
    lb.reparent(arm, [(b, S["chest"]) for b in S["reparent"]])
    rig.refresh()
    clips = {k: la.convert_samples(old, rig, T2 @ turn, v) for k, v in samples.items()}
    mesh.name = mesh.data.name = name + "_body"
    arm.name = arm.data.name = name + "_rig"
    B = lb.Beast(rig, mesh)

    # --- clips
    out = {}
    for k in ("idle", "eat", "sleep", "jump"):
        if k in clips:
            ps = clips[k]
            if k in ("idle", "eat") or (k == "sleep" and name in ("hare", "squirrel", "hedgehog")):
                ps = [B.plant(p) for p in ps]
            elif k == "sleep":
                ps = [B.ground(p, -0.01 * B.lh) for p in ps]
            loop = k != "jump"
            out[k] = (ps[:-1] if loop else ps, loop, {})
    out.update(clips_for(name, S, B, need_idle="idle" not in out))
    info = finish(name, arm, rig, B, out, ("idle", "walk", "run", "charge", "attack", "roar", "hurt", "death", "eat", "sleep", "jump"))

    # --- weak spot: a ray on the skin
    P = np.array([v.co[:] for v in mesh.data.vertices])
    lo, hi = P.min(0), P.max(0)
    bvh = bvh_of(mesh)
    if S["weak"] == "forehead":
        e = (eyes[0] + eyes[1]) / 2
        w = (eyes[0] - eyes[1]).length
        o = Vector((e.x, e.y - 1.2 * w, e.z + 1.9 * w))
        dr = e + Vector((0, 0.25 * w, 0.55 * w)) - o
    elif S["weak"] == "tail":                              # root of the tail, from the side, behind and above
        t = rig.head("x_Spine_0")
        o = t + Vector((0.30, 0.10, 0.12))
        dr = t - o
    else:
        (ox, oy, oz), dr = S["weak"]
        o = Vector((ox * (hi[0] - lo[0]), lo[1] + oy * (hi[1] - lo[1]), lo[2] + oz * (hi[2] - lo[2])))
        dr = Vector(dr)
    dr.normalize()
    hit, nrm, face, _ = bvh.ray_cast(o, dr)
    assert hit is not None, (name, "weak spot ray missed")
    wsum = {}
    for v in mesh.data.polygons[face].vertices:
        for g in mesh.data.vertices[v].groups:
            n = mesh.vertex_groups[g.group].name
            if not n.startswith("leg_"):
                wsum[n] = wsum.get(n, 0) + g.weight
    bone = max(wsum, key=wsum.get) if wsum else S["chest"]
    nrm = (nrm - dr * 0.6).normalized()
    r = S["weak_r"]
    socket(arm, "WEAK_spot", bone, hit + nrm * 0.12 * r, nrm, r)
    ec = (eyes[0] + eyes[1]) / 2
    for nm, e in zip(("MARK_eye_r", "MARK_eye_l"), sorted(eyes, key=lambda e: e.x)):
        socket(arm, nm, "head", e, Vector((e.x - ec.x, -abs(e.x - ec.x) - 0.001, 0)).normalized())
    socket(arm, "MARK_mouth", "head", Vector((ec.x, lo[1], ec.z - 0.6 * (eyes[0] - eyes[1]).length)), Vector((0, -1, 0)))
    bpy.context.view_layer.update()

    # --- textures
    save_textures(mesh, name, {"basecolor": 1024, "normal": 1024, "rm": 512})
    R = lb.paint_mask(mesh, 1024, [(e, S["eye_r"] * s * 0.8, 1.55) for e in eyes])
    G = lb.paint_mask(mesh, 1024, [(hit, r * 0.25, 5.0)])
    save_mask(name, R, G)

    if "--no-export" not in ARGS:
        la.export_gltf(os.path.join(OUT, name + ".gltf"), arm)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", name + "_reskin.blend"), compress=True)
    size = hi - lo

    def g(v):
        return [round(v.x, 3), round(v.z, 3), round(-v.y, 3)]
    data = {"scene": "res://assets/characters/%s.gltf" % name, "tris": sum(len(p.vertices) - 2 for p in mesh.data.polygons),
            "bones": len(rig.order), "scale_from_source": round(s, 3), "shoulder_m": round(shoulder_height(rig, mesh), 2),
            "size_m": [round(float(x), 2) for x in (size[0], size[2], size[1])],
            "walk_speed": info["walk"]["speed"], "run_speed": info["run"]["speed"],
            "weak_spot": {"socket": "WEAK_spot", "bone": bone, "rest_position": g(hit), "normal": g(nrm), "radius": r},
            "hp": 1, "stars": 3 if name == "bear" else 1, "damage": S["damage"], "sight_m": S["sight"], "clips": info}
    print("CREATURE", name, {k: data[k] for k in ("tris", "scale_from_source", "size_m", "shoulder_m")}, "walk", info["walk"], "run", info["run"],
          "weak", bone, g(hit), "eye px", int((R > .5).sum()), "spot px", int((G > .3).sum()))
    return data


def main():
    names = [a for a in ARGS if a in SPEC] or list(SPEC)
    p = os.path.join(OUT, "creatures.json")
    db = json.load(open(p)) if os.path.exists(p) else {}
    for n in names:
        db[n] = build(n)
    json.dump({**{k: db[k] for k in SPEC if k in db}, **{k: v for k, v in db.items() if k not in SPEC}}, open(p, "w"), indent=1)      # the others: build_monsters.py
    print("DONE creatures")


if __name__ == "__main__":
    main()
