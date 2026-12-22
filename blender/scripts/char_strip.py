"""Frames of character clips from a saved .blend (NLA tracks = clips), for looking at them and for the preview strips.

blender -b <file.blend> -P blender/scripts/char_strip.py -- OUTDIR [--az 60] [--el 8] [--res 300] [--n 6] [--zoom 1.0]
        [--at x,y,z] [--back clip,clip] [--flat 1] [clip ...]        clip or clip:0,0.25,0.5 (fractions)
--flat 1: quick workbench pictures.  --back: in these clips the weapon sits in SOCKET_back.  Then: python sheet_grid.py OUTDIR out.jpg cols
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_render as lr

a = sys.argv[sys.argv.index("--") + 1:]
opt = {"--az": "60", "--el": "8", "--res": "300", "--n": "6", "--zoom": "1", "--at": "", "--back": "", "--lens": "0", "--flat": "0"}
rest = []
i = 0
while i < len(a):
    if a[i] in opt:
        opt[a[i]] = a[i + 1]
        i += 2
    else:
        rest.append(a[i])
        i += 1
out, clips = rest[0], rest[1:]
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Ground"]
body = [o for o in meshes if any(m.type == "ARMATURE" for m in o.modifiers)]
tracks = {t.name: t.strips[0].action for t in arm.animation_data.nla_tracks}
clips = clips or list(tracks)
arm.animation_data.use_nla = False
lr.mood("studio")
bpy.ops.mesh.primitive_plane_add(size=8)
g = bpy.context.object
g.name = "Ground"
mat = bpy.data.materials.new("g")
mat.use_nodes = True
next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0].default_value = (0.13, 0.14, 0.15, 1)
g.data.materials.append(mat)
for pb in arm.pose.bones:
    pb.matrix_basis.identity()
bpy.context.view_layer.update()
lo, hi = lr.bounds(body)
size = max(hi - lo) * 1.35 / float(opt["--zoom"])
at = Vector([float(x) for x in opt["--at"].split(",")]) if opt["--at"] else Vector((0, 0, (hi.z) * 0.47))
cd = bpy.data.cameras.new("c")
cd.type = "ORTHO"
cd.ortho_scale = size
cam = bpy.data.objects.new("c", cd)
bpy.context.scene.collection.objects.link(cam)
A, E = math.radians(float(opt["--az"])), math.radians(float(opt["--el"]))
d = Vector((math.sin(A) * math.cos(E), -math.cos(A) * math.cos(E), math.sin(E)))
cam.location = at + d * size * 4
cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
bpy.context.scene.camera = cam
rifle = bpy.data.objects.get("WEAPON_rifle") or bpy.data.objects.get("WEAPON_sword")
back = opt["--back"].split(",") if opt["--back"] else []
flat = opt["--flat"] == "1"
if flat:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = sc.render.resolution_y = int(opt["--res"])
    sc.render.film_transparent = False
os.makedirs(out, exist_ok=True)
k = 0
res = int(opt["--res"])
for c in clips:
    name, _, fr = c.partition(":")
    act = tracks[name]
    n = int(opt["--n"])
    fr = [float(x) for x in fr.split(",")] if fr else [j / max(1, n - 1) for j in range(n)]
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    arm.animation_data.action = act
    if act.slots:
        arm.animation_data.action_slot = act.slots[0]
    if rifle:
        rifle.parent = bpy.data.objects["SOCKET_back" if name in back else "SOCKET_hand"]
        rifle.matrix_basis = Matrix.Identity(4)
    s, e = act.frame_range
    for t in fr:
        bpy.context.scene.frame_set(int(round(s + (e - s) * t)))
        if flat:
            bpy.context.scene.render.filepath = os.path.join(out, "%03d_%s_%.2f.png" % (k, name, t))
            bpy.ops.render.render(write_still=True)
            k += 1
            continue
        lr.render(os.path.join(out, "%03d_%s_%.2f.png" % (k, name, t)), None, (res, res), samples=8)
        k += 1
