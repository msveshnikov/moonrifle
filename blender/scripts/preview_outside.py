"""Night composition of the whole `outside` kit from the exported glTFs, with cameras like the concept art.

blender -b --factory-startup -P blender/scripts/preview_outside.py -- [camera ...]
"""
import json
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Matrix, Vector
import lib_geo as G
import lib_render as R
import outside_shape as S
import terrain as T

want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
G.reset()
data = json.load(open(os.path.join(G.ROOT, "assets", "levels", "outside_kit.json")))


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path, export_import_convert_lighting_mode="RAW")
    new = [o for o in bpy.data.objects if o not in before]
    for o in [o for o in new if "colonly" in o.name]:
        new.remove(o)
        bpy.data.objects.remove(o)
    for o in new:
        if o.type == "LIGHT":
            o.data.energy *= 30 * 5       # Eevee needs more than Godot at this exposure
    return new


for k in data["kit"]:
    new = load(os.path.join(G.ROOT, "assets", "architecture", k + ".gltf"))
    if k in ("castle_facade", "bridge", "castle_hill"):
        for o in new:
            if o.type == "MESH" and o.data.color_attributes:
                o.data.color_attributes[0].name = "Col"
        G.show_vcol(new)
    if k == "outside_terrain":
        for o in new:
            if o.type == "MESH":
                o.data.color_attributes[0].name = "Col"
                tm = o.data.materials[0]
        T.preview_material(tm)
    if k == "castle_gate":
        for o in new:
            if "gateleaf" in o.name:
                o.rotation_mode = "XYZ"
                o.rotation_euler.z += math.radians(32 if "_L" in o.name else -14)
    if k == "moat":
        m = new[0].data.materials[0]
        b = G.principled(m)
        n = m.node_tree.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = 1.4
        n.inputs["Detail"].default_value = 3
        bp = m.node_tree.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = .10
        tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
        m.node_tree.links.new(tc.outputs["Object"], n.inputs["Vector"])
        m.node_tree.links.new(n.outputs[0], bp.inputs["Height"])
        m.node_tree.links.new(bp.outputs[0], b.inputs["Normal"])

proto = {}
C = Matrix.Rotation(math.radians(90), 4, "X")
for i in data["instances"]:
    a = i["asset"]
    if a not in proto:
        proto[a] = [(o.data, o.matrix_world.copy(), o.type) for o in load(os.path.join(G.ROOT, "assets", "props", a + ".gltf")) if o.type in ("MESH", "LIGHT")]
        for o in [o for o in bpy.context.selected_objects]:
            bpy.data.objects.remove(o)
    x, y, z = i["pos"]
    M = Matrix.Translation((x, -z, y)) @ Matrix.Rotation(math.radians(i["yaw"]), 4, "Z") @ Matrix.Scale(i["scale"], 4)
    for d, mw, ty in proto[a]:
        o = bpy.data.objects.new(a, d)
        o.matrix_world = M @ mw
        bpy.context.scene.collection.objects.link(o)

# night sky, moon behind the castle, fog
R.setup_world((.035, .055, .15), 1.0)
w = bpy.context.scene.world
nt = w.node_tree
bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
tc, sp, rp = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ"), nt.nodes.new("ShaderNodeValToRGB")
nt.links.new(tc.outputs["Generated"], sp.inputs[0])
nt.links.new(sp.outputs[2], rp.inputs[0])
nt.links.new(rp.outputs[0], bg.inputs[0])
rp.color_ramp.elements[0].color = (.10, .05, .14, 1)
rp.color_ramp.elements[1].color = (.018, .035, .12, 1)
rp.color_ramp.elements[1].position = .45
bg.inputs[1].default_value = 1.0
moon_pos = Vector((-52, 230, 118))
bpy.ops.mesh.primitive_uv_sphere_add(radius=30, location=moon_pos, segments=48, ring_count=24)
mm = bpy.data.materials.new("moon")
mm.use_nodes = True
b = G.principled(mm)
b.inputs["Base Color"].default_value = (0, 0, 0, 1)
b.inputs["Emission Color"].default_value = (.62, .74, 1, 1)
b.inputs["Emission Strength"].default_value = 1.6
bpy.context.object.data.materials.append(mm)
bpy.context.object.visible_shadow = False
R.light("SUN", 1.1, (.55, .68, 1.0), (math.radians(52), 0, math.radians(200)))       # moon from behind-left
R.light("SUN", .9, (.50, .60, .95), (math.radians(55), 0, math.radians(-35)))         # sky fill on the visible side

cams = {
    "outside_exterior_night": ((-3.6, -42.5, 3.4), (3.5, 6, 11.5), 24),
    "outside_forest_edge": ((1.5, -51.5, 2.1), (3.5, 0, 12.5), 25),
    "outside_gate": ((0.4, -20, 1.9), (0, 4, 5.8), 24),
    "outside_moat_side": ((27, -25.5, 1.2), (0, -6, 2.0), 26),
    "outside_from_gate": ((0, -.6, 2.0), (-1, -30, 1.0), 22),
    "outside_plan": None,
}
s = bpy.context.scene
for n, c in cams.items():
    if want and n not in want:
        continue
    cd = bpy.data.cameras.new("cam")
    co = bpy.data.objects.new("cam", cd)
    s.collection.objects.link(co)
    cd.clip_end = 1500
    if c:
        cd.lens = c[2]
        co.location = c[0]
        co.rotation_euler = (Vector(c[1]) - Vector(c[0])).to_track_quat("-Z", "Y").to_euler()
    else:
        cd.type = "ORTHO"
        cd.ortho_scale = 165
        co.location = (0, -25, 200)
    s.camera = co
    s.view_settings.exposure = .9 if c else 2.2
    R.render(os.path.join(R.PREVIEWS, "exterior", n + ".png"), None, res=(1280, 720) if c else (1056, 1300), samples=32)
print("DONE preview")
