"""The crust of an armoured beast as its own mesh: assets/characters/crust_shell.gltf, used on every SHELL_n socket.

blender -b --factory-startup -P blender/scripts/build_crust.py
Radius 1, front = -Y (Godot +Z), it covers a bit more than the front half of a ball. PLATE_1..n are separate meshes with their
pivots in their own middle, so that each can fly away; GLOW is the ember that shows through the gaps. scripts/crust.gd puts it on.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
import numpy as np
from mathutils import Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
V = Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = np.random.default_rng(5)
rock = bpy.data.materials.new("M_crust")
rock.use_nodes = True
b = next(n for n in rock.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
b.inputs["Base Color"].default_value = (.02, .015, .02, 1)
b.inputs["Roughness"].default_value = .5
col = rock.node_tree.nodes.new("ShaderNodeVertexColor")
col.layer_name = "Col"
rock.node_tree.links.new(col.outputs["Color"], b.inputs["Base Color"])
ember = bpy.data.materials.new("M_ember")
ember.use_nodes = True
e = next(n for n in ember.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
e.inputs["Base Color"].default_value = (.02, 0, 0, 1)
e.inputs["Emission Color"].default_value = (1, .09, .03, 1)
e.inputs["Emission Strength"].default_value = 2.0

# seeds of the plates: one in the middle, a ring of 5, a ring of 8 near the edge
seeds = [V((0, -1, .12))]
for n, polar, jit in ((5, 48, 8), (8, 88, 7)):
    for i in range(n):
        a = math.radians(360 / n * i + rng.uniform(-12, 12))
        p = math.radians(polar + rng.uniform(-jit, jit))
        seeds.append(V((math.sin(p) * math.cos(a), -math.cos(p), math.sin(p) * math.sin(a))))
seeds = [s.normalized() for s in seeds]


def link(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(mat)
    if me.color_attributes:
        me.color_attributes.active_color = me.color_attributes[0]
    return o


total = 0
for k, s in enumerate(seeds):
    bm = bmesh.new()                                       # a cone of rock cut by the planes half way to its neighbours
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    for j, t in enumerate(seeds):
        if j != k and s.dot(t) > .1:
            n = (t - s).normalized()
            gap = .035
            r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=n * -gap, plane_no=n, clear_outer=True)
            edges = [x for x in r["geom_cut"] if isinstance(x, bmesh.types.BMEdge)]
            bmesh.ops.contextual_create(bm, geom=edges)
    r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=s * .62, plane_no=-s, clear_outer=True)
    bmesh.ops.contextual_create(bm, geom=[x for x in r["geom_cut"] if isinstance(x, bmesh.types.BMEdge)])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    spike = rng.uniform(.16, .34) if k else .42
    lean = V((rng.uniform(-.3, .3), rng.uniform(-.2, .1), rng.uniform(.0, .4)))
    for v in bm.verts:
        r = v.co.length
        if r > .8:
            d = v.co.normalized()
            c = max(0.0, d.dot(s))
            up = spike * max(0.0, (c - .86) / .14) ** 1.3
            ridge = .10 * abs(noise.noise(d * 4.2 + V((k, 0, 0)))) + .05 * noise.noise(d * 9 + V((0, k, 0)))
            v.co = d * (.92 + .10 * rng.uniform(.6, 1) + ridge) + (s + lean).normalized() * up
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(7), verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mid = sum((v.co for v in bm.verts), V()) / len(bm.verts)
    lay = bm.loops.layers.float_color.new("Col")
    for f in bm.faces:
        for l in f.loops:
            h = l.vert.co.length
            t = min(1, max(0, (h - .72) / .5))
            q = .55 + .45 * noise.noise(l.vert.co * 5)
            low = V((.10, .008, .004)) * (1 - t) ** 2          # the light of the ember on the sides
            c = V((.030, .024, .032)) * (.35 + 1.5 * t * t + .5 * q) + low
            l[lay] = (*c, 1)
    for v in bm.verts:
        v.co -= mid
    o = link("PLATE_%d" % (k + 1), bm, rock)
    o.location = mid
    total += len(o.data.polygons)
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=2, radius=.80)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > .35], context="VERTS")
o = link("GLOW", bm, ember)
total += len(o.data.polygons)
print("CRUST plates", len(seeds), "tris", total)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets", "characters", "crust_shell.gltf"), export_format="GLTF_SEPARATE", use_selection=True, export_yup=True,
                          export_animations=False, export_vertex_color="ACTIVE")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", "crust_shell.blend"), compress=True)
sc = bpy.context.scene
import lib_render as R
R.mood("studio")
R.render(os.path.join(R.PREVIEWS, "char_crust_shell.png"), [x for x in bpy.data.objects if x.type == "MESH"], res=(640, 640), az=20, el=15)
