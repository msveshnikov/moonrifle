"""Forest ring 1: painted terrain, moat water, invisible border, and a scatter layout.

blender -b --factory-startup -P blender/scripts/terrain.py -- [--no-render]
Writes assets/architecture/outside_terrain.gltf, moat.gltf and assets/levels/outside_kit.json (Godot coordinates).

Vertex colour of the terrain = splat weights for assets/materials/terrain.gdshader:
  R dirt path, G needles and leaves, B cobble/rock; the rest is moss.
Vertex colour R of the water = depth (0 at the banks, 1 in the middle).
"""
import json
import math
import os
import random
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
import lib_geo as G
import lib_render as R
import outside_shape as S

OUT = os.path.join(G.ROOT, "assets", "architecture")
CELL = 1.25
NX, NY = 104, 128            # cells
CX, CY = 26, 32              # cells per chunk


def splat(x, y, z, nz):
    n = S.fbm(x, y, 5, 61, 3)
    pd = S.path_dist(x, y)
    path = 1 - S.smooth(.9, 2.6, pd + (n - .5) * 2.2)
    path = np.maximum(path, S.clear_mask(x, y, -2) * S.smooth(.45, .62, S.fbm(x, y, 6, 71, 2)) * .8)
    litter = S.smooth(.44, .66, S.fbm(x, y, 11, 81, 3)) * (.6 + .5 * S.smooth(25, 55, np.abs(x)))
    rock = S.smooth(.80, .62, nz) if False else 1 - S.smooth(.66, .84, nz)
    shore = 1 - S.smooth(-4.8, -2.6, z)
    rock = np.maximum(rock, shore * .8)
    head = (1 - S.smooth(2.6, 4.6, np.abs(x) + (n - .5) * 2)) * (1 - S.smooth(3, 9, np.abs(y + 26) + (n - .5) * 4))     # cobbles run off the bridge
    rock = np.maximum(rock, head)
    path = path * (1 - rock)
    litter = np.clip(litter, 0, 1) * (1 - rock) * (1 - path)
    return np.stack([path, litter, rock], -1)


def terrain_material():
    """Blender twin of terrain.gdshader for the previews; the glTF fallback is the plain moss texture."""
    return G.tex_material("M_terrain", *(os.path.join(G.TEX, "ground_moss" + s + ".jpg") for s in ("", "_n", "_orm")))


def preview_material(m):
    nt, b = m.node_tree, G.principled(m)
    v = nt.nodes.new("ShaderNodeVertexColor")
    v.layer_name = "Col"
    sp = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(v.outputs[0], sp.inputs[0])
    cur = b.inputs["Base Color"].links[0].from_socket
    for i, t in enumerate(("ground_dirt", "ground_litter", "cobble")):
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = G._img(os.path.join(G.TEX, t + ".jpg"))
        x = nt.nodes.new("ShaderNodeMix")
        x.data_type = "RGBA"
        nt.links.new(sp.outputs[i], x.inputs[0])
        nt.links.new(cur, x.inputs[6])
        nt.links.new(tx.outputs[0], x.inputs[7])
        cur = x.outputs[2]
    nt.links.new(cur, b.inputs["Base Color"])


def grid_mesh(name, xs, ys, Z, C, mask, mat, uv_tile, NRM=None):
    nx, ny = len(xs) - 1, len(ys) - 1
    idx = -np.ones((ny + 1, nx + 1), int)
    faces = []
    for j in range(ny):
        for i in range(nx):
            if mask[j, i]:
                faces.append((j, i))
    if not faces:
        return None
    V, col, nor = [], [], []
    F = []
    for j, i in faces:
        q = []
        for a, b in ((j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)):
            if idx[a, b] < 0:
                idx[a, b] = len(V)
                V.append((xs[b], ys[a], Z[a, b]))
                col.append(C[a, b])
                if NRM is not None:
                    nor.append(NRM[a, b])
            q.append(idx[a, b])
        # split along the shorter diagonal
        if abs(Z[j, i] - Z[j + 1, i + 1]) <= abs(Z[j, i + 1] - Z[j + 1, i]):
            F += [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
        else:
            F += [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
    me = bpy.data.meshes.new(name)
    me.from_pydata(V, [], F)
    me.polygons.foreach_set("use_smooth", [True] * len(F))
    uv = me.uv_layers.new(name="UVMap")
    li = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", li)
    VV = np.array(V)
    uv.data.foreach_set("uv", (VV[li][:, :2] / uv_tile).ravel())
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.concatenate([np.array(col), np.ones((len(V), 1))], 1).astype(np.float32).ravel())
    me.color_attributes.active_color = a
    if nor:
        me.normals_split_custom_set_from_vertices(nor)      # seamless shading across chunks
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def build_terrain():
    xs = np.linspace(S.X0, S.X1, NX + 1)
    ys = np.linspace(S.Y0, S.Y1, NY + 1)
    X, Y = np.meshgrid(xs, ys)
    Z = S.ground(X, Y)
    e = .4
    N = np.stack([S.ground(X - e, Y) - S.ground(X + e, Y), S.ground(X, Y - e) - S.ground(X, Y + e), np.full_like(X, 2 * e)], -1)
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    C = splat(X, Y, Z, N[..., 2])
    vis = np.maximum.reduce([Z[:-1, :-1], Z[1:, :-1], Z[:-1, 1:], Z[1:, 1:]]) > S.BED_Z + .25
    root = G.empty("outside_terrain")
    m = terrain_material()
    objs = []
    for cy in range(NY // CY):
        for cx in range(NX // CX):
            sy, sx = slice(cy * CY, (cy + 1) * CY + 1), slice(cx * CX, (cx + 1) * CX + 1)
            o = grid_mesh("terrain_%d_%d-col" % (cx, cy), xs[sx], ys[sy], Z[sy, sx], C[sy, sx],
                          vis[cy * CY:(cy + 1) * CY, cx * CX:(cx + 1) * CX], m, 2.0, N[sy, sx])
            if o:
                o.parent = root
                objs.append(o)
    # ---- invisible border: rectangle, the shore of the moat, the gap at the end of the path (ring 2) stays closed too
    walls = []

    def fence(pts):
        for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
            q = [(ax, ay, -10), (bx, by, -10), (bx, by, 16), (ax, ay, 16)]
            walls.extend([q, q[::-1]])
    bx, by = 52.0, -97.0
    shore = []
    for x in np.arange(-bx, bx + .1, 2.0):
        yy = np.arange(-60, 40, .25)
        z = S.ground(np.full_like(yy, x), yy)
        k = np.where(z < -1.6)[0]
        shore.append((float(x), float(yy[k[0]]) - .3 if len(k) else 40.0))
    left = [p for p in shore if p[0] < -3.2] + [(-2.55, -25.0)]
    right = [(2.55, -25.0)] + [p for p in shore if p[0] > 3.2]
    fence(left)
    fence(right)
    fence([left[0], (-bx, by), (-2.0, by), ])
    fence([(7.0, by), (bx, by), right[-1]])
    G.col_faces("border", walls, parent=root)
    gate = [(-2.0, by, -4), (7.0, by, -4), (7.0, by, 14), (-2.0, by, 14)]
    G.col_faces("ring2_barrier", [gate, gate[::-1]], parent=root)        # separate node: removed when ring 2 opens
    G.empty("AREA_ring2_blocked", (2.5, by, float(S.ground(2.5, by))), 0, root)
    print("TERRAIN tris", G.tris(objs), "chunks", len(objs), "z %.1f..%.1f" % (Z.min(), Z.max()))
    return root, objs, left, right


def build_moat():
    xs, ys = np.arange(-72, 72.1, 3.0), np.arange(-30, 75.1, 3.0)
    X, Y = np.meshgrid(xs, ys)
    hd = S.hill_dist(X, Y)
    bank = S.moat_edge(X, Y) - hd
    depth = np.minimum(S.smooth(-1, 7, bank), S.smooth(1.5, 7, hd))
    keep = (hd > -2.5) & (bank > -4.5)
    mask = keep[:-1, :-1] | keep[1:, :-1] | keep[:-1, 1:] | keep[1:, 1:]
    C = np.stack([depth, depth, depth], -1)
    m = G.tex_material("M_moat", color=(.012, .022, .045), rough=.08)
    o = grid_mesh("moat_water", xs, ys, np.full_like(X, S.WATER_Z), C, mask, m, 4.0)
    print("MOAT tris", G.tris([o]))
    return o


# ---------------------------------------------------------------- scatter
def scatter():
    rng = random.Random(11)
    inst = []
    taken = []

    def gz(x, y):
        return float(S.ground(x, y))

    def put(asset, x, y, z=None, yaw=None, s=1.0, group="forest", pitch=0.0):
        z = gz(x, y) if z is None else z
        yaw = rng.uniform(0, 360) if yaw is None else yaw
        inst.append(dict(asset=asset, group=group, pos=[round(x, 2), round(z, 2), round(-y, 2)], yaw=round(yaw % 360, 1), scale=round(s, 2)))

    def free(x, y, r):
        return all((x - a) ** 2 + (y - b) ** 2 > (r + c) ** 2 for a, b, c in taken)

    def dry(x, y):
        return gz(x, y) > -2.2

    # ---- hero pieces from the concept art
    put("tree_oak_red", -8.5, -31.5, yaw=20, s=1.35, group="hero")
    taken.append((-8.5, -31.5, 4))
    put("rock_moss", -6.0, -27.6, yaw=40, s=.75, group="hero")
    rock_top = gz(-6.0, -27.6) + 2.09 * .75
    put("candles_melted", -6.0, -27.6, z=rock_top - .12, yaw=10, s=1.3, group="hero")
    taken.append((-6.0, -27.6, 1.5))
    put("tree_oak_red", 13, -32, yaw=200, s=1.05, group="hero")
    taken.append((13, -32, 3))
    for x, y, s in ((5.4, -27.8, .6), (7.0, -29.6, .85), (4.9, -30.8, .45)):
        put("rock_moss", x, y, s=s, group="hero")
        taken.append((x, y, 1.4))
    for i in range(16):
        a = rng.uniform(0, 6.28)
        r = rng.uniform(1.8, 5)
        x, y = -7.2 + r * math.cos(a), -29.8 + r * math.sin(a)
        if S.path_dist(x, y) > 2.2 and dry(x, y):
            put(rng.choice(["fern_red", "fern_red", "fern"]), x, y, s=rng.uniform(.8, 1.35), group="undergrowth")

    # ---- trees
    def tree(x, y, border):
        k = rng.random()
        if border:
            a = "tree_fir_low" if k < .55 else "tree_pine_low" if k < .92 else "tree_dead"
        else:
            a = "tree_fir" if k < .34 else "tree_pine" if k < .56 else "tree_dead" if k < .70 else "tree_oak_mossy" if k < .82 else \
                "tree_oak_red" if k < .94 else "tree_oak"
        s = rng.uniform(.8, 1.2) * (1.0 if not border else 1.1)
        put(a, x, y, z=gz(x, y) - .15, s=s, group="border" if border else "trees")
    n = 0
    for _ in range(9000):
        x, y = rng.uniform(S.X0 + 2, S.X1 - 2), rng.uniform(S.Y0 + 2, S.Y1 - 2)
        rim = abs(x) > 51 or y < -96
        if not dry(x, y) or (-3 < x < 8 and y < -92):
            continue
        if rim:
            r = 1.5
            if S.path_dist(x, y) < 4 or not free(x, y, r):
                continue
            tree(x, y, True)
        else:
            r = 2.7
            if S.path_dist(x, y) < 4.2 or S.clear_mask(x, y, 0) > .25 or not free(x, y, r):
                continue
            if n >= 95 or rng.random() > .35 + .65 * float(S.fbm(x, y, 20, 91, 2)) or float(S.moat_edge(x, y) - S.hill_dist(x, y)) > -2:
                continue
            n += 1
            tree(x, y, False)
        taken.append((x, y, r))
    # ---- undergrowth, rocks, logs
    trunks = [t for t in taken]
    for asset, cnt, r, lo, hi, dmin in (("log", 9, 2.4, .7, 1.05, 3.6), ("rock_moss", 34, 1.0, .35, 1.1, 2.6), ("bush", 70, .7, .7, 1.4, 2.6),
                                        ("fern", 150, .25, .7, 1.5, 1.9), ("fern_red", 120, .25, .7, 1.4, 1.9)):
        c = 0
        for _ in range(cnt * 40):
            if c >= cnt:
                break
            if asset.startswith("fern") and rng.random() < .75:      # ferns gather around trunks and rocks
                t = rng.choice(trunks)
                a, q = rng.uniform(0, 6.28), rng.uniform(1.2, 3.4)
                x, y = t[0] + q * math.cos(a), t[1] + q * math.sin(a)
            else:
                x, y = rng.uniform(-54, 54), rng.uniform(-99, 20)
            if not dry(x, y) or S.path_dist(x, y) < dmin or abs(x) > 57 or (asset == "log" and S.clear_mask(x, y) > .4):
                continue
            if not asset.startswith("fern") and not free(x, y, r):
                continue
            put(asset, x, y, z=gz(x, y) - (.12 if asset in ("rock_moss", "log") else .03), s=rng.uniform(lo, hi), group="undergrowth" if r < 1 else "rocks")
            if not asset.startswith("fern"):
                taken.append((x, y, r))
            c += 1
    # ---- rocks at the foot of the castle hill, ivy, bridge lanterns, gate dressing
    for x, y, z, s, yaw in ((-13, -2.2, -8.6, 1.0, 10), (-21, -.2, -9.0, .95, 200), (-33, 5.0, -9.0, 1.2, 60), (-43, 11, -8.8, 1.1, 130), (13.5, -2.0, -8.8, 1.0, 100),
                            (24, 1.2, -9.0, 1.2, 330), (35, 6.6, -9.0, 1.1, 190), (45, 13.5, -8.8, 1.2, 60), (-8.6, -2.4, -8.8, .8, 320), (9.0, -2.3, -8.9, .75, 240),
                            (29, 3.0, -9.0, 1.0, 20), (-27, 2.2, -9.0, 1.0, 290), (18.5, -.8, -9.2, .9, 60), (-17, -1.2, -9.3, .9, 150)):
        put("cliff_rock", x, y, z=z, yaw=yaw, s=s, group="castle")
    W = S.WALL
    for i, t, z, s in ((3, .3, 7.2, 1.7), (3, .72, 5.4, 1.4), (2, .5, 7.8, 1.8), (5, .28, 6.6, 1.6), (5, .75, 8.2, 1.9), (6, .4, 7.4, 1.8), (6, .8, 5.2, 1.5), (1, .5, 7.0, 1.8)):
        (ax, ay), (bx, by) = W[i], W[i + 1]
        L = math.hypot(bx - ax, by - ay)
        nx, ny = (by - ay) / L, -(bx - ax) / L
        x, y = ax + (bx - ax) * t + nx * .12, ay + (by - ay) * t + ny * .12
        put("ivy_hanging", x, y, z=z, yaw=math.degrees(math.atan2(by - ay, bx - ax)), s=s, group="castle")
    from outside_shape import deck_z, BRIDGE_LEN, BRIDGE_W
    for k, d in enumerate((.9, 12.2, BRIDGE_LEN - .4)):
        for sd in (-1, 1):
            put("lantern_pillar", sd * (BRIDGE_W / 2 - .1), -d, z=float(deck_z(d)) + 1.55, yaw=0, s=1.0, group="bridge")
    for sd in (-1, 1):
        put("banner", sd * 5.0, -.62, z=9.0, yaw=0, s=1.2, group="castle")
        put("wall_torch", sd * 4.25, -.30, z=2.9, yaw=0, s=1.5, group="castle")
        put("gargoyle", sd * 7.6, -.4, z=16.5, yaw=0, s=1.0, group="castle")
    return inst


def main():
    only, rend = G.args()
    G.reset()
    root, objs, left, right = build_terrain()
    G.export(os.path.join(OUT, "outside_terrain.gltf"), [root])
    w = build_moat()
    G.export(os.path.join(OUT, "moat.gltf"), [w])
    inst = scatter()
    cnt = {}
    for i in inst:
        cnt[i["asset"]] = cnt.get(i["asset"], 0) + 1
    g = lambda P: [[round(float(x), 2), round(float(S.ground(x, y)), 2), round(-float(y), 2)] for x, y in P]
    data = dict(
        note="Godot coordinates (x, y up, z = -blender y). Origin = threshold of the castle gate. yaw in degrees around +Y, scale uniform.",
        kit=["castle_hill", "castle_facade", "castle_gate", "bridge", "outside_terrain", "moat"],
        water_y=S.WATER_Z, bed_y=S.BED_Z, bank_y=S.BANK_Z, bridge=dict(length=S.BRIDGE_LEN, width=S.BRIDGE_W, clear=S.BRIDGE_W - .8),
        rect=dict(x=[S.X0, S.X1], z=[-S.Y1, -S.Y0]), play=dict(x=[-52, 52], z=[25, 97]),
        path=g(S.PATH), branches=[g(b) for b in S.BRANCHES],
        clearings=[dict(name=n, pos=g([(x, y)])[0], radius=r) for x, y, r, n in S.CLEAR],
        ring2_exit=g([(2.5, -97)])[0], instances=inst)
    p = os.path.join(G.ROOT, "assets", "levels", "outside_kit.json")
    with open(p, "w") as f:
        s = json.dumps({k: v for k, v in data.items() if k != "instances"}, indent=1)
        f.write(s[:-2] + ',\n "instances": [\n  ' + ",\n  ".join(json.dumps(i) for i in inst) + "\n ]\n}\n")
    print("SCATTER", len(inst), cnt)
    if rend:
        preview_material(bpy.data.materials["M_terrain"])
        R.mood("studio")
        for o in root.children:
            if o.name.endswith("-colonly"):
                o.hide_render = True
        R.render(os.path.join(R.PREVIEWS, "exterior", "outside_terrain.png"), objs + [w], res=(960, 800), az=0, el=50, samples=16)
    print("DONE terrain")


if __name__ == "__main__":
    main()
