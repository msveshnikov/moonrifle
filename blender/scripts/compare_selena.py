"""Close-ups of the raw Tripo Selena next to the decimated one (rest pose): face, hair, hat, hands.
blender -b --factory-startup -P blender/scripts/compare_selena.py   -> renders/previews/selena_decimation.jpg"""
import math
import os
import subprocess
import sys
import tempfile

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_render as lr

OUT = os.path.join(tempfile.mkdtemp(), "cmp")
SHOTS = [("face", (0, -0.1, 1.57), 0, 5, 0.42), ("face34", (0, -0.1, 1.57), 40, 5, 0.42), ("hat", (0, 0, 1.78), -40, 12, 0.75),
         ("hair", (0, 0.1, 1.35), 150, 10, 1.1), ("body", (0, 0, 1.15), 0, 5, 0.9), ("hand", (0.62, 0, 1.40), 20, 40, 0.4)]
k = 0
for kind in ("raw", "game"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if kind == "raw":
        bpy.ops.import_scene.gltf(filepath=os.path.join(lr.ROOT, "blender", "tripo", "raw", "selena_rigged.glb"))
        arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        s = 1.70 / 0.845
        arm.rotation_mode = "XYZ"
        arm.rotation_euler = (0, 0, math.radians(-90))
        arm.scale = (s, s, s)
    else:
        bpy.ops.import_scene.gltf(filepath=os.path.join(lr.ROOT, "assets", "characters", "selena.gltf"))
        arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    arm.animation_data_clear()
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    for o in list(bpy.data.objects):
        if o.name.startswith(("Icos", "WEAPON")):
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()
    if kind == "raw":          # same origin as the game model
        P = lambda b: arm.matrix_world @ arm.data.bones[b].head_local
        c = (P("L_Foot") + P("R_Foot") + P("L_ToeBase") + P("R_ToeBase")) / 4
        me = next(o for o in bpy.data.objects if o.type == "MESH")
        z = min((me.matrix_world @ v.co).z for v in me.data.vertices)
        arm.location -= Vector((c.x, c.y, z))
        bpy.context.view_layer.update()
    lr.mood("studio")
    for n, at, az, el, size in SHOTS:
        cd = bpy.data.cameras.new("c")
        cd.type = "ORTHO"
        cd.ortho_scale = size
        cam = bpy.data.objects.new("c", cd)
        bpy.context.scene.collection.objects.link(cam)
        A, E = math.radians(az), math.radians(el)
        d = Vector((math.sin(A) * math.cos(E), -math.cos(A) * math.cos(E), math.sin(E)))
        cam.location = Vector(at) + d * 4
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.camera = cam
        lr.render(os.path.join(OUT, "%03d_%s_%s.png" % (k, kind, n)), None, (520, 520), samples=16)
        k += 1
subprocess.run(["python", os.path.join(os.path.dirname(os.path.abspath(__file__)), "sheet_grid.py"), OUT,
                os.path.join(lr.PREVIEWS, "selena_decimation.jpg"), str(len(SHOTS))], check=True)
print("DONE")
