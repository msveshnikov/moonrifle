"""Low undergrowth of the rings: patches of leaves about 2 m wide, 150 to 260 triangles each, thousands of them through MultiMesh.

blender -b --factory-startup -P blender/scripts/build_cover.py   -> assets/props/cover_{green,red,sedge}.gltf
"""
import math
import os
import random
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import lib_geo as G

OUT = os.path.join(G.ROOT, "assets", "props")


def patch(name, seed, rosettes, leaves, length, width, lift, cols, spread=.95):
    rng = random.Random(seed)
    V, F, C = [], [], []
    for _ in range(rosettes):
        a, q = rng.uniform(0, 6.28), spread * math.sqrt(rng.random())
        cx, cy = q * math.cos(a), q * math.sin(a)
        base = rng.choice(cols)
        for i in range(leaves):
            b = 6.283 * i / leaves + rng.uniform(-.4, .4)
            L, W = length * rng.uniform(.7, 1.25), width * rng.uniform(.8, 1.2)
            up = lift * rng.uniform(.6, 1.3)
            dx, dy = math.cos(b), math.sin(b)
            sx, sy = -dy, dx
            n = len(V)
            mid, end = .5, 1.0
            zm, ze = L * up, L * up * (.75 if width > .05 else 1.45)
            V += [(cx, cy, 0), (cx + dx * L * mid + sx * W, cy + dy * L * mid + sy * W, zm), (cx + dx * L * mid - sx * W, cy + dy * L * mid - sy * W, zm), (cx + dx * L * end, cy + dy * L * end, ze)]
            F += [(n, n + 1, n + 2), (n + 2, n + 1, n + 3)]
            k = rng.uniform(.75, 1.25)
            C += [[c * .45 * k for c in base]] + [[c * k for c in base]] * 2 + [[c * 1.35 * k for c in base]]
    me = bpy.data.meshes.new(name)
    me.from_pydata(V, [], F)
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", [x for c in C for x in (*c, 1.0)])
    me.color_attributes.active_color = a
    me.normals_split_custom_set_from_vertices([(0.25 * x / max(.1, spread), 0.25 * y / max(.1, spread), .95) for x, y, z in V])      # lit like the ground: no flicker
    m = bpy.data.materials.new("P_" + name)
    m.use_nodes = True
    m.use_backface_culling = False
    b = G.principled(m)
    b.inputs["Base Color"].default_value = (1, 1, 1, 1)
    b.inputs["Roughness"].default_value = .8
    v = m.node_tree.nodes.new("ShaderNodeVertexColor")
    v.layer_name = "Col"
    m.node_tree.links.new(v.outputs[0], b.inputs["Base Color"])
    me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    G.export(os.path.join(OUT, name + ".gltf"), [o])
    print("COVER", name, len(F), "tris")


for args in (("cover_green", 3, 14, 9, .40, .050, .50, [(.030, .085, .040), (.045, .105, .035), (.022, .070, .055)]),
             ("cover_red", 5, 13, 8, .36, .052, .62, [(.30, .025, .022), (.22, .018, .022), (.36, .050, .020), (.05, .08, .035)]),
             ("cover_sedge", 7, 12, 9, .55, .022, 1.35, [(.070, .105, .045), (.050, .090, .055), (.100, .105, .040)])):
    G.reset()
    patch(*args)
