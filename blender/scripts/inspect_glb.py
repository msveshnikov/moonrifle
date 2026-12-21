"""Print bounds, meshes, bones and animations of GLB files.

blender -b --factory-startup -P blender/scripts/inspect_glb.py -- a.glb b.glb ...
"""
import sys
import bpy
from mathutils import Vector

files = sys.argv[sys.argv.index("--") + 1:]
for path in files:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3); tris = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            for c in o.bound_box:
                w = o.matrix_world @ Vector(c)
                lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
            tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
    arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    print("=" * 60)
    print(path)
    print("  size xyz:", tuple(round(v, 3) for v in (hi - lo)), "min:", tuple(round(v, 3) for v in lo))
    print("  tris:", tris, "meshes:", [o.name for o in bpy.context.scene.objects if o.type == "MESH"])
    for a in arms:
        print("  armature", a.name, len(a.data.bones), "bones:", ", ".join(b.name for b in a.data.bones)[:900])
    print("  actions:", [(a.name, round(a.frame_range[1] - a.frame_range[0])) for a in bpy.data.actions])
