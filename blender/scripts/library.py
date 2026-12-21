"""blender/library.blend: every exported prop and module, one collection per location, laid out in rows.

blender -b --factory-startup -P blender/scripts/library.py
Only for looking and kit-bashing: the source of truth is the scripts and the glTF files.
"""
import json
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import lib_geo as G

G.reset()
B = os.path.join(G.ROOT, "blender")
rows = {}
for src, stats in (("props", "props_stats.json"), ("architecture", "kit_stats.json"), ("architecture", "exterior_stats.json")):
    for n, s in json.load(open(os.path.join(B, stats))).items():
        rows.setdefault((src, s.get("group", "outside").split(",")[0]), []).append((n, s["size"]))
rows.setdefault(("architecture", "outside"), []).extend([("outside_terrain", [130, 160, 18]), ("moat", [144, 105, 0])])
y = 0.0
for (src, grp), items in rows.items():
    col = bpy.data.collections.new("%s_%s" % (src, grp))
    bpy.context.scene.collection.children.link(col)
    x, deep = 0.0, 0.0
    for n, size in items:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(G.ROOT, "assets", src, n + ".gltf"), export_import_convert_lighting_mode="RAW")
        new = [o for o in bpy.data.objects if o not in before]
        sub = bpy.data.collections.new(n)
        col.children.link(sub)
        for o in new:
            for c in list(o.users_collection):
                c.objects.unlink(o)
            sub.objects.link(o)
            if "colonly" in o.name:
                o.hide_render = True
                o.hide_set(True)
            if o.parent is None and grp != "outside":       # outside pieces share one origin, keep them assembled
                o.location.x += x + size[0] / 2
                o.location.y += y
        x += size[0] + 1
        deep = max(deep, size[1])
    y -= (deep + 3) if grp != "outside" else 0
# merge images imported once per file
first = {}
for im in list(bpy.data.images):
    if im.source != "FILE":
        continue
    if im.packed_file:
        im.unpack(method="REMOVE")          # keep the .blend small: textures stay in assets/
    p = os.path.normpath(bpy.path.abspath(im.filepath))
    if p in first:
        im.user_remap(first[p])
        bpy.data.images.remove(im)
    else:
        first[p] = im
out = os.path.join(B, "library.blend")
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True, relative_remap=True)
print("DONE library", len(bpy.data.objects), "objects", os.path.getsize(out) // 1024, "KB")
