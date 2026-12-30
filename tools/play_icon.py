"""Layers of the Google Play icon, rendered from the game's own rifle and a procedural moon:
blender -b --python tools/play_icon.py -- <out dir>        then: python tools/play_art.py"""
import bpy, math, os, sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]
ONLY = sys.argv[sys.argv.index("--") + 2:]      # "moon" or "rifle": that one only
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 32
sc.cycles.use_denoising = True
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = 1100
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")


def light(kind, at, to, energy, color, size=1.0):
    d = bpy.data.lights.new("l", kind); d.energy = energy; d.color = color
    if kind == "AREA": d.size = size
    o = bpy.data.objects.new("l", d); sc.collection.objects.link(o)
    o.location = at; o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    return o


cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"


def shoot(name, at, to, scale):
    if ONLY and name[:-4] not in ONLY: return
    cam.location = at; cam.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = scale
    sc.render.filepath = os.path.join(OUT, name); bpy.ops.render.render(write_still=True)


# the rifle, seen from its side
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "characters", "rifle.gltf"))
rifle = [o for o in bpy.data.objects if o.type == "MESH"]
mid = (0, -0.507, 0.04)
bg.inputs[0].default_value = (0.55, 0.62, 1.0, 1); bg.inputs[1].default_value = 0.9
ls = [light("AREA", (1.6, -0.3, 1.5), mid, 75, (1.0, 0.80, 0.50), 0.8), light("AREA", (1.4, -1.6, -0.6), mid, 28, (0.45, 0.60, 1.0), 0.8),
      light("AREA", (-0.8, -0.5, 1.4), mid, 60, (0.7, 0.82, 1.0), 0.6)]
shoot("rifle.png", (3, mid[1], mid[2]), mid, 1.45)
for o in rifle + ls: bpy.data.objects.remove(o)

# the moon
bpy.ops.mesh.primitive_uv_sphere_add(segments=128, ring_count=64, radius=1)
moon = bpy.context.object; bpy.ops.object.shade_smooth()
m = bpy.data.materials.new("moon"); m.use_nodes = True; moon.data.materials.append(m)
nt = m.node_tree; N = nt.nodes; L = nt.links
p = next(n for n in N if n.type == "BSDF_PRINCIPLED"); p.inputs["Roughness"].default_value = 1.0
co = N.new("ShaderNodeTexCoord")
seas = N.new("ShaderNodeTexNoise"); seas.inputs["Scale"].default_value = 1.7; seas.inputs["Detail"].default_value = 6
ramp = N.new("ShaderNodeValToRGB"); e = ramp.color_ramp.elements
e[0].position = 0.42; e[0].color = (0.40, 0.44, 0.58, 1); e[1].position = 0.60; e[1].color = (0.95, 0.93, 0.86, 1)
L.new(co.outputs["Object"], seas.inputs["Vector"]); L.new(seas.outputs[0], ramp.inputs[0]); L.new(ramp.outputs[0], p.inputs["Base Color"])
warp = N.new("ShaderNodeTexNoise"); warp.inputs["Scale"].default_value = 5.0; warp.inputs["Detail"].default_value = 5
mix = N.new("ShaderNodeVectorMath"); mix.operation = "MULTIPLY_ADD"; mix.inputs[1].default_value = (0.16, 0.16, 0.16)
L.new(co.outputs["Object"], warp.inputs["Vector"]); L.new(warp.outputs["Color"], mix.inputs[0]); L.new(co.outputs["Object"], mix.inputs[2])
last = None
for scale, strength in ((2.3, 0.30), (6.0, 0.16), (15.0, 0.10)):
    v = N.new("ShaderNodeTexVoronoi"); v.inputs["Scale"].default_value = scale
    r = N.new("ShaderNodeValToRGB"); q = r.color_ramp.elements
    q[0].position = 0.0; q[0].color = (0.25, 0.25, 0.25, 1); q[1].position = 0.55; q[1].color = (0.6, 0.6, 0.6, 1)
    k = q.new(0.30); k.color = (0.3, 0.3, 0.3, 1); k = q.new(0.36); k.color = (1, 1, 1, 1)
    b = N.new("ShaderNodeBump"); b.inputs["Strength"].default_value = strength; b.inputs["Distance"].default_value = 0.06
    L.new(mix.outputs[0], v.inputs["Vector"]); L.new(v.outputs["Distance"], r.inputs[0]); L.new(r.outputs[0], b.inputs["Height"])
    if last: L.new(last.outputs[0], b.inputs["Normal"])
    last = b
L.new(last.outputs[0], p.inputs["Normal"])
bg.inputs[0].default_value = (0.5, 0.6, 1.0, 1); bg.inputs[1].default_value = 0.25
s = light("SUN", (4, -3, 3), (0, 0, 0), 2.9, (1.0, 0.96, 0.88))
shoot("moon.png", (5, 0, 0), (0, 0, 0), 2.1)
