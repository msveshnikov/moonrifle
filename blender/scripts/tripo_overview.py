"""Quick look at raw Tripo GLBs: triangles, size, preview from the Tripo front (+X) and 3/4 view.

blender -b --factory-startup -P blender/scripts/tripo_overview.py -- [name ...]
"""
import os, sys, glob
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import lib_render as R

raw = os.path.join(R.ROOT, "blender", "tripo", "raw", "props")
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
files = [os.path.join(raw, n + ".glb") for n in names] or sorted(glob.glob(raw + "/*.glb"))
out = os.path.join(R.PREVIEWS, "raw")
for f in files:
    n = os.path.splitext(os.path.basename(f))[0]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f)
    ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    tris = sum(len(p.vertices) - 2 for o in ms for p in o.data.polygons)
    lo, hi = R.bounds(ms)
    s = hi - lo
    texs = [(i.name, tuple(i.size)) for i in bpy.data.images]
    print("RAW %-14s tris %7d size %.2f %.2f %.2f mats %d tex %s" % (n, tris, *s, len(bpy.data.materials), texs))
    R.mood("studio")
    R.render(os.path.join(out, "raw_%s.png" % n), ms, res=(480, 480), az=65, el=18)
