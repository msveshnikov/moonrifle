"""The crust of an armoured beast as its own mesh: assets/characters/crust_shell.gltf, used on every SHELL_n socket.

blender -b --factory-startup -P blender/scripts/build_crust.py
Radius 1, front = -Y (Godot +Z), it covers a bit more than the front half of a ball. PLATE_1..n are flat slabs of dark moon stone with a pale
chamfer, separate meshes with their pivots in their own middle, so that each can fly away; GLOW is the ember that shows through the gaps. scripts/crust.gd puts it on.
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
for n, polar, jit in ((5, 47, 7), (8, 86, 6)):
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


def slab(k, s):
    """A flat sharp slab: the cell of seed k on a plane across s, cut by its neighbours, with a chamfered edge and a thick side."""
    lean = V((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * (.20 if k else .06)
    n = (s + lean - s * lean.dot(s)).normalized()              # every slab is tipped a little, so that neighbours catch the light differently
    u = n.orthogonal().normalized()
    w = n.cross(u)
    out = 1.0 + (rng.uniform(.0, .13) if k else .10)
    turn = rng.uniform(0, math.tau)
    poly = []
    for i in range(6):                                         # an uneven hexagon, so that nothing is round
        a, r = turn + (i + rng.uniform(-.28, .28)) * math.tau / 6, rng.uniform(.50, .68)
        poly.append(u * (math.cos(a) * r) + w * (math.sin(a) * r))
    poly = [s * out + p for p in poly]
    for j, t in enumerate(seeds):
        if j == k or s.dot(t) < -.2:
            continue
        m = (t - s).normalized()
        keep, cut = [], -.042                                  # the crack between two slabs is about 8 % of the radius
        for i, p in enumerate(poly):
            q = poly[(i + 1) % len(poly)]
            a, c = p.dot(m) - cut, q.dot(m) - cut
            if a <= 0:
                keep.append(p)
            if (a < 0 < c) or (c < 0 < a):
                keep.append(p.lerp(q, a / (a - c)))
        poly = keep
    # corners that lie closer than 9 % of the radius become one: few long straight edges look like broken stone
    i = 0
    while len(poly) > 4 and i < len(poly):
        if (poly[i] - poly[(i + 1) % len(poly)]).length < .13:
            poly[i] = (poly[i] + poly[(i + 1) % len(poly)]) / 2
            poly.pop((i + 1) % len(poly))
        else:
            i += 1
    mid = sum(poly, V()) / len(poly)
    top = [mid + (p - mid) * .90 + n * .04 for p in poly]
    low = [p * .70 for p in poly]
    return n, mid, poly, top, low


def shade(c, d):
    q = .82 + .30 * noise.noise(d * 3.1)
    return (c[0] * q, c[1] * q, c[2] * q, 1)


FACE, EDGE, SIDE, DEEP = (.020, .024, .046), (.20, .26, .44), (.030, .018, .030), (.34, .018, .012)
total = 0
for k, s in enumerate(seeds):
    n, mid, poly, top, low = slab(k, s)
    bm = bmesh.new()
    lay = bm.loops.layers.float_color.new("Col")
    P, T, L = ([bm.verts.new(p) for p in ring] for ring in (poly, top, low))
    N = len(poly)

    def face(vs, cols):
        f = bm.faces.new(vs)
        for l, c in zip(f.loops, cols):
            l[lay] = shade(c, l.vert.co)
    a = int(rng.integers(N))                                   # the ridge runs from corner a to the one across
    c = (a + N // 2) % N
    lift = n * float(rng.uniform(.05, .12))
    T[a].co += lift
    T[c].co += lift * .4
    ring = [(a + i) % N for i in range(N)]
    cut = ring.index(c)
    for part, tone in ((ring[:cut + 1], 1.0), (ring[cut:] + [a], 1.55)):
        if len(part) > 2:
            face([T[i] for i in part], [tuple(x * tone for x in FACE)] * len(part))
    for i in range(N):
        j = (i + 1) % N
        face([P[i], P[j], T[j], T[i]], [EDGE, EDGE, EDGE, EDGE])
        face([L[i], L[j], P[j], P[i]], [DEEP, DEEP, SIDE, SIDE])
    face(list(reversed(L)), [DEEP] * N)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    middle = sum((v.co for v in bm.verts), V()) / len(bm.verts)
    for v in bm.verts:
        v.co -= middle
    o = link("PLATE_%d" % (k + 1), bm, rock)
    o.location = middle
    total += len(o.data.polygons)
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=2, radius=.84)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > .35], context="VERTS")
o = link("GLOW", bm, ember)
total += len(o.data.polygons)
print("CRUST plates", len(seeds), "tris", total)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets", "characters", "crust_shell.gltf"), export_format="GLTF_SEPARATE", use_selection=True, export_yup=True,
                          export_animations=False, export_vertex_color="MATERIAL")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", "crust_shell.blend"), compress=True)
sc = bpy.context.scene
import lib_render as R
R.mood("studio")
R.render(os.path.join(R.PREVIEWS, "char_crust_shell.png"), [x for x in bpy.data.objects if x.type == "MESH"], res=(640, 640), az=20, el=15)
