"""Mesh builders with world-scale UVs, materials, lights, flame cards, colliders and glTF export.

Conventions (decisions.md): 1 unit = 1 m, Blender Z up, front = -Y (Godot +Z), pivot = centre of the base.
"""
import math
import os
import re
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "assets", "textures")

# material -> size of one texture tile in metres
MATS = {
    "stone_wall": 2.0, "stone_ext": 2.0, "stone_cellar": 2.0, "stone_trim": 2.0, "floor_flag": 2.0,
    "floor_checker": 4.0, "cobble": 2.0, "roof_slate": 2.0, "wood_plank": 2.0, "wood_dark": 2.0,
    "iron": 2.0, "brass": 2.0, "rock_hill": 4.0, "ground_moss": 2.0, "ground_dirt": 2.0, "ground_litter": 2.0,
}
LIGHT_SCALE = 1.0 / 30.0      # Blender watts -> Godot energy (export RAW)
WARM = (1.0, 0.62, 0.28)
MOON = (0.55, 0.70, 1.0)


# ---------------------------------------------------------------- materials
def _img(path, data=False):
    im = bpy.data.images.load(path, check_existing=True)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def principled(m):
    return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def tex_material(name, base=None, normal=None, orm=None, emis=None, strength=1.0, alpha=False, color=None,
                 rough=0.85, metal=0.0, double=False, vcol=False):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = principled(m)

    def tex(path, data):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = _img(path, data)
        return n
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if color:
        b.inputs["Base Color"].default_value = (*color, 1)
    if base:
        t = tex(base, False)
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        if alpha:
            nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
    if normal:
        t = tex(normal, True)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(t.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    if orm:
        t = tex(orm, True)
        s = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(t.outputs["Color"], s.inputs[0])
        nt.links.new(s.outputs[1], b.inputs["Roughness"])
        nt.links.new(s.outputs[2], b.inputs["Metallic"])
    if emis:
        t = tex(emis, False)
        nt.links.new(t.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = strength
        if alpha and not base:
            nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
    if alpha:
        m.surface_render_method = "BLENDED"
    m.use_backface_culling = not double
    return m


def mat(name):
    """Kit material by texture name."""
    m = bpy.data.materials.get("M_" + name)
    if m:
        return m
    p = os.path.join(TEX, name)
    if name in MATS:
        return tex_material("M_" + name, p + ".jpg", p + "_n.jpg", p + "_orm.jpg")
    if name in ("glass_lit", "glass_moon", "glass_violet"):
        return tex_material("M_" + name, p + ".jpg", None, None, p + "_e.jpg",
                            {"glass_lit": 1.5, "glass_moon": 1.2, "glass_violet": 1.6}[name], rough=0.25)
    if name == "glass_dark":
        return tex_material("M_glass_dark", p + ".jpg", rough=0.2)
    if name == "flame":
        return tex_material("M_flame", os.path.join(TEX, "flame_card.png"), None, None,
                            os.path.join(TEX, "flame_card.png"), 3.0, alpha=True, double=True)
    if name == "moonbeam":
        return tex_material("M_moonbeam", os.path.join(TEX, "moonbeam.png"), None, None,
                            os.path.join(TEX, "moonbeam.png"), 0.6, alpha=True, double=True)
    if name == "rug_runner":
        return tex_material("M_rug_runner", p + ".jpg", rough=0.95)
    if name in ("rug_round", "floor_medallion", "map_parchment"):
        return tex_material("M_" + name, p + ".png", alpha=True, rough=0.9 if name != "floor_medallion" else 0.45)
    if name == "black":
        return tex_material("M_black", color=(0.006, 0.006, 0.01), rough=1.0)
    if name == "glass_pane":
        m = tex_material("M_glass_pane", color=(0.35, 0.5, 0.75), rough=0.12, double=True)
        principled(m).inputs["Alpha"].default_value = 0.16
        m.surface_render_method = "BLENDED"
        return m
    raise KeyError(name)


# ---------------------------------------------------------------- mesh builder
class GB:
    """Collects faces; UVs are planar in metres / tile size unless given explicitly (0..1)."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.mats = []
        self.M = Matrix.Identity(4)
        self.stack = []

    # transform stack
    def push(self, loc=(0, 0, 0), rz=0.0, rx=0.0, ry=0.0, scale=None):
        self.stack.append(self.M.copy())
        T = Matrix.Translation(Vector(loc)) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") \
            @ Matrix.Rotation(rx, 4, "X")
        if scale:
            T = T @ Matrix.Diagonal((*scale, 1))
        self.M = self.M @ T
        return self

    def pop(self):
        self.M = self.stack.pop()

    def mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def face(self, pts, m, uvs=None, smooth=False, rot=False, off=(0.0, 0.0)):
        """Polygon (CCW seen from outside). UV: planar in local space so texel density is constant."""
        P = [Vector(p) for p in pts]
        W = [self.M @ p for p in P]
        vs = [self.bm.verts.new(w) for w in W]
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return None
        f.material_index = self.mi(m)
        f.smooth = smooth
        if uvs is None:
            t = MATS.get(m, 1.0)
            n = Vector((0, 0, 0))
            for i in range(len(P)):
                a, b = P[i], P[(i + 1) % len(P)]
                n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
            n = n.normalized() if n.length > 1e-9 else Vector((0, 0, 1))
            if abs(n.z) > 0.8:
                ax = lambda p: (p.x, p.y)
            else:
                h = Vector((-n.y, n.x, 0)).normalized()
                v = n.cross(h)
                ax = lambda p: (p.dot(h), p.dot(v))
            uvs = []
            for p in P:
                u, v_ = ax(p)
                if rot:
                    u, v_ = v_, -u
                uvs.append(((u + off[0]) / t, (v_ + off[1]) / t))
        for l, u in zip(f.loops, uvs):
            l[self.uv].uv = u
        return f

    def box(self, lo, hi, m, skip="", top=None, rot=False, bevel=0.0):
        """Axis-aligned box; skip = letters of faces to leave out: x X y Y z Z (lower = min side)."""
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        F = {
            "y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
            "Y": [(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)],
            "x": [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
            "X": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
            "z": [(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)],
            "Z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
        }
        for k, p in F.items():
            if k not in skip:
                self.face(p, top if (k == "Z" and top) else m, rot=rot)

    def prism(self, poly, axis, a, b, m, caps=(True, True), side=None, smooth=False, rot=False):
        """Extrude a 2D polygon. axis 'y': poly is (x, z) CCW seen from -Y, a<b in y. 'z': poly (x, y) CCW from +Z."""
        n = len(poly)
        if axis == "y":
            A = [(x, a, z) for x, z in poly]
            B = [(x, b, z) for x, z in poly]
        elif axis == "x":   # poly (y, z) CCW seen from +X, a > b in x
            A = [(a, y, z) for y, z in poly]
            B = [(b, y, z) for y, z in poly]
        else:
            A = [(x, y, b) for x, y in poly]
            B = [(x, y, a) for x, y in poly]
        if caps[0]:
            self.face(A, m)
        if caps[1]:
            self.face(B[::-1], m)
        s = side or m
        run = 0.0
        t = MATS.get(s, 1.0)
        for i in range(n):
            j = (i + 1) % n
            d = (Vector(poly[j]) - Vector(poly[i])).length
            w = abs(b - a)
            uv = [(run / t, 0), (run / t, w / t), ((run + d) / t, w / t), ((run + d) / t, 0)]
            if axis != "z":
                uv = [(0, run / t), (w / t, run / t), (w / t, (run + d) / t), (0, (run + d) / t)]
            q = [A[i], B[i], B[j], A[j]]
            if rot:
                uv = [(v, u) for u, v in uv]
            self.face(q, s, uvs=uv, smooth=smooth)
            run += d

    def lathe(self, prof, m, seg=12, a0=0.0, a1=2 * math.pi, smooth=True, cap_top=False, cap_bot=False, phase=0.0,
              tile=None, vrun=None):
        """Revolve profile [(r, z), ...] (bottom to top) around Z. UV = arc length at the widest radius."""
        t = tile or MATS.get(m, 1.0)
        rmax = max(r for r, z in prof)
        closed = abs(a1 - a0 - 2 * math.pi) < 1e-6
        ang = [a0 + phase + (a1 - a0) * i / seg for i in range(seg + 1)]
        reps = (a1 - a0) * rmax / t
        if closed:
            reps = max(1, round(reps))
        v = [0.0]
        for i in range(1, len(prof)):
            v.append(v[-1] + math.dist(prof[i], prof[i - 1]))
        for k in range(len(prof) - 1):
            (r0, z0), (r1, z1) = prof[k], prof[k + 1]
            for i in range(seg):
                c0, s0, c1, s1 = math.cos(ang[i]), math.sin(ang[i]), math.cos(ang[i + 1]), math.sin(ang[i + 1])
                u0, u1 = reps * i / seg, reps * (i + 1) / seg
                p = [(r0 * c0, r0 * s0, z0), (r0 * c1, r0 * s1, z0), (r1 * c1, r1 * s1, z1), (r1 * c0, r1 * s0, z1)]
                u = [(u0, v[k] / t), (u1, v[k] / t), (u1, v[k + 1] / t), (u0, v[k + 1] / t)]
                if r1 < 1e-5:
                    p, u = p[:3], [u[0], u[1], ((u0 + u1) / 2, u[2][1])]
                elif r0 < 1e-5:
                    p, u = [p[0], p[2], p[3]], [u[0], u[2], u[3]]
                self.face(p, m, uvs=u, smooth=smooth)
        if cap_top:
            r, z = prof[-1]
            self.face([(r * math.cos(a), r * math.sin(a), z) for a in ang[:-1 if closed else None]], m)
        if cap_bot:
            r, z = prof[0]
            self.face([(r * math.cos(a), r * math.sin(a), z) for a in ang[:-1 if closed else None]][::-1], m)

    def tube(self, pts, r, m, seg=6, smooth=True, caps=True):
        """Round bar along a polyline; r = radius or a list per point."""
        P = [Vector(p) for p in pts]
        R = r if isinstance(r, (list, tuple)) else [r] * len(P)
        rings = []
        up = Vector((0, 0, 1))
        for i, p in enumerate(P):
            d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
            a = d.cross(up if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
            b = d.cross(a)
            rings.append([p + (a * math.cos(2 * math.pi * k / seg) + b * math.sin(2 * math.pi * k / seg)) * R[i]
                          for k in range(seg)])
        t = MATS.get(m, 1.0)
        run = 0.0
        for i in range(len(P) - 1):
            L = (P[i + 1] - P[i]).length
            for k in range(seg):
                j = (k + 1) % seg
                per = 2 * math.pi * max(R[i], 0.02) / seg
                u = [(k * per / t, run / t), ((k + 1) * per / t, run / t), ((k + 1) * per / t, (run + L) / t),
                     (k * per / t, (run + L) / t)]
                self.face([rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]], m, uvs=u, smooth=smooth)
            run += L
        if caps:
            self.face(rings[0][::-1], m)
            self.face(rings[-1], m)

    def obj(self, name=None, loc=(0, 0, 0), parent=None, weld=True, auto_smooth=None):
        if weld:
            bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0004)
        me = bpy.data.meshes.new(name or self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(mat(m) if isinstance(m, str) else m)
        o = bpy.data.objects.new(name or self.name, me)
        o.location = loc
        bpy.context.scene.collection.objects.link(o)
        if parent:
            o.parent = parent
        return o


def arch_pts(w, spring, rise, n=6, x=0.0):
    """Pointed (lancet) arch outline from the right spring point over the apex to the left one: [(x, z)]."""
    hw = w / 2
    # circle through (hw, 0) and (0, rise), centre on the spring line
    c = (rise * rise - hw * hw) / (2 * hw)
    R = hw + c
    a1 = math.atan2(rise, c)
    right = [(x - c + R * math.cos(a1 * i / n), spring + R * math.sin(a1 * i / n)) for i in range(n + 1)]
    left = [(2 * x - px, pz) for px, pz in right[:-1]][::-1]
    return right + left


def round_pts(w, spring, n=10, x=0.0, rise=None):
    hw = w / 2
    rise = rise or hw
    return [(x + hw * math.cos(math.pi * i / n), spring + rise * math.sin(math.pi * i / n)) for i in range(n + 1)]


# ---------------------------------------------------------------- nodes
def empty(name, loc=(0, 0, 0), yaw=0.0, parent=None, size=0.3):
    o = bpy.data.objects.new(name, None)
    o.empty_display_type = "SINGLE_ARROW"
    o.empty_display_size = size
    o.location = loc
    o.rotation_euler = (0, 0, yaw)
    bpy.context.scene.collection.objects.link(o)
    if parent:
        o.parent = parent
    return o


def lamp(kind, loc, watts, color=WARM, radius=6.0, bake=True, n=0, parent=None, spot=None, rot=None):
    """LIGHT_S_* = static, may be baked; LIGHT_D_* = dynamic (flickers / near the hero)."""
    d = bpy.data.lights.new("LIGHT_%s_%s_%d" % ("S" if bake else "D", kind, n), "SPOT" if spot else "POINT")
    d.energy = watts
    d.color = color
    d.shadow_soft_size = 0.08
    d.use_custom_distance = True
    d.cutoff_distance = radius
    o = bpy.data.objects.new(d.name, d)
    o.location = loc
    if spot:
        d.spot_size = math.radians(spot)
        o.rotation_euler = rot or (0, 0, 0)
    bpy.context.scene.collection.objects.link(o)
    if parent:
        o.parent = parent
    return o


def flames(name, pts, parent=None):
    """Crossed cards per flame [(x, y, z, height)]; UV = first frame of the 4-frame flipbook."""
    g = GB(name)
    for i, (x, y, z, h) in enumerate(pts):
        w = h * 0.5
        for a in (0.4 + i, 0.4 + i + math.pi / 2):
            c, s = math.cos(a) * w, math.sin(a) * w
            g.face([(x - c, y - s, z), (x + c, y + s, z), (x + c, y + s, z + 2 * w), (x - c, y - s, z + 2 * w)],
                   "flame", uvs=[(0, 0), (0.25, 0), (0.25, 1), (0, 1)])
    return g.obj(name, parent=parent, weld=False)


def col_box(name, lo, hi, parent=None, rz=0.0):
    g = GB(name)
    g.box(lo, hi, "black")
    return _col(g, name, parent)


def _col(g, name, parent=None, weld=True):
    g.mats = []
    for f in g.bm.faces:
        f.material_index = 0
    o = g.obj(name + "-colonly", parent=parent, weld=weld)
    o.display_type = "WIRE"
    o.hide_render = True
    return o


def col_faces(name, polys, parent=None):
    g = GB(name)
    for p in polys:
        g.face(p, "black")
    return _col(g, name, parent, weld=False)      # welding would delete the back side of double-sided walls


def col_cyl(name, x, y, r, z0, z1, seg=8, parent=None):
    g = GB(name)
    g.push((x, y, 0))
    g.lathe([(r, z0), (r, z1)], "black", seg=seg, cap_top=True, cap_bot=True)
    return _col(g, name, parent)


def vcol(o, fn, name="Col"):
    """Per-vertex colour (linear, <= 1) multiplied over the texture: fn(xyz array, normal array) -> rgb array.
    Godot switches vertex_color_use_as_albedo on by itself when glTF has COLOR_0."""
    import numpy as np
    me = o.data
    n = len(me.vertices)
    co, no = np.empty(n * 3), np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    me.vertices.foreach_get("normal", no)
    c = np.clip(fn(co.reshape(-1, 3), no.reshape(-1, 3)), 0, 1)
    a = me.color_attributes.new(name, "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.concatenate([c, np.ones((n, 1))], 1).astype(np.float32).ravel())
    me.color_attributes.active_color = a


def show_vcol(objs, name="Col"):
    """After the export: multiply the vertex colour in the Blender materials so that previews match the game."""
    for m in {s.material for o in objs if o.type == "MESH" and name in o.data.color_attributes for s in o.material_slots}:
        nt, b = m.node_tree, principled(m)
        i = b.inputs["Base Color"]
        if not i.links or m.get("vc"):
            continue
        src = i.links[0].from_socket
        v = nt.nodes.new("ShaderNodeVertexColor")
        v.layer_name = name
        x = nt.nodes.new("ShaderNodeMix")
        x.data_type, x.blend_type = "RGBA", "MULTIPLY"
        x.inputs[0].default_value = 1
        nt.links.new(src, x.inputs[6])
        nt.links.new(v.outputs[0], x.inputs[7])
        nt.links.new(x.outputs[2], i)
        m["vc"] = 1


def tris(objs):
    return sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" and not o.name.split(".")[0].endswith("-colonly")
               for p in o.data.polygons)


# ---------------------------------------------------------------- export
def export(path, objs):
    """glTF Separate; textures stay in place (relative URIs). Suffixes .001 are removed for the export."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sel = []
    for o in objs:
        sel += [o] + list(o.children_recursive)
    sel = list(dict.fromkeys(sel))
    clean = {}
    taken = set()
    for o in sel:
        base = re.sub(r"\.\d{3}$", "", o.name)
        n, k = base, 2
        while n in taken:
            n = base + "_%d" % k if not base.endswith("-colonly") else base[:-8] + "_%d-colonly" % k
            k += 1
        taken.add(n)
        clean[o] = n
    old = {o: o.name for o in sel}
    others = [o for o in bpy.data.objects if o not in clean and o.name in taken]
    oth = {o: o.name for o in others}
    for i, o in enumerate(others):
        o.name = "__other%d" % i
    for i, o in enumerate(sel):
        o.name = "__tmp%d" % i
    for o in sel:
        o.name = clean[o]
        if o.data:
            o.data.name = clean[o]
    en = {}
    for o in sel:
        if o.type == "LIGHT":
            en[o] = o.data.energy
            o.data.energy *= LIGHT_SCALE
    bpy.ops.object.select_all(action="DESELECT")
    hid = {o: o.hide_get() for o in sel}
    for o in sel:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = sel[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", use_selection=True, export_yup=True,
                              export_apply=True, export_animations=False, export_lights=True,
                              export_import_convert_lighting_mode="RAW", export_keep_originals=True,
                              export_vertex_color="ACTIVE", export_extras=False, export_cameras=False)
    for o, e in en.items():
        o.data.energy = e
    for o in sel:
        o.hide_set(hid[o])
        o.name = "__tmp_%s" % old[o]
    for o, n in oth.items():
        o.name = n
    for o in sel:
        o.name = old[o]
    stamp(path)
    return path


def stamp(path):
    """Writes the hash of the .bin into the .gltf: Godot compares only the .gltf and kept the old import when nothing but the .bin had changed."""
    import hashlib
    import json
    b = os.path.splitext(path)[0] + ".bin"
    if not os.path.exists(b):
        return
    d = json.load(open(path, encoding="utf8"))
    d["asset"]["extras"] = dict(bin=hashlib.md5(open(b, "rb").read()).hexdigest())
    json.dump(d, open(path, "w", encoding="utf8"), indent=1)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def args():
    import sys
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = None
    if "--only" in a:
        only = a[a.index("--only") + 1].split(",")
    return only, "--no-render" not in a
