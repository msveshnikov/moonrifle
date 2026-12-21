"""Preview renders for Blender scripts: studio/night lighting, auto-framed camera, contact sheets.

Used by every builder. Import after `import bpy`.
"""
import math
import os
import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PREVIEWS = os.path.join(ROOT, "renders", "previews")


def eevee(scene=None):
    scene = scene or bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "BLENDER_WORKBENCH"):
        try:
            scene.render.engine = eng
            return eng
        except TypeError:
            continue


def setup_world(color, strength):
    w = bpy.data.worlds.new("preview_world")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (*color, 1)
    bg.inputs[1].default_value = strength


def light(kind, energy, color, rot, size=2.0, loc=(0, 0, 0)):
    d = bpy.data.lights.new("PREVIEW_" + kind, kind)
    d.energy = energy
    d.color = color
    if kind == "SUN":
        d.angle = 0.05
    elif kind == "AREA":
        d.size = size
    o = bpy.data.objects.new(d.name, d)
    o.rotation_euler = rot
    o.location = loc
    bpy.context.scene.collection.objects.link(o)
    return o


def mood(name="studio"):
    """studio: neutral, to judge textures; night: moon key + warm fill, to judge the game look."""
    for o in [o for o in bpy.data.objects if o.name.startswith("PREVIEW_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    if name == "studio":
        setup_world((0.42, 0.44, 0.48), 0.9)
        light("SUN", 2.6, (1.0, 0.96, 0.9), (math.radians(50), 0, math.radians(-35)))
        light("SUN", 0.8, (0.75, 0.85, 1.0), (math.radians(60), 0, math.radians(140)))
    elif name == "night":
        setup_world((0.045, 0.065, 0.16), 1.0)
        light("SUN", 2.2, (0.55, 0.68, 1.0), (math.radians(48), 0, math.radians(150)))
        light("SUN", 0.5, (1.0, 0.72, 0.42), (math.radians(65), 0, math.radians(-30)))
    return name


def bounds(objs):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objs:
        if o.type not in ("MESH", "CURVE", "FONT"):
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    return lo, hi


def camera(objs, az=-30.0, el=15.0, lens=60.0, margin=1.12, target=None):
    """Camera looking at the bounds of objs; az 0 = straight from the front (-Y), positive = from the right."""
    bpy.context.view_layer.update()
    lo, hi = bounds(objs)
    c = target or (lo + hi) / 2
    a, e = math.radians(az), math.radians(el)
    d = Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
    cd = bpy.data.cameras.new("PREVIEW_cam")
    cd.lens = lens
    cd.clip_end = 2000
    co = bpy.data.objects.new("PREVIEW_cam", cd)
    bpy.context.scene.collection.objects.link(co)
    co.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene = bpy.context.scene
    scene.camera = co
    r = scene.render
    aspect = r.resolution_x / r.resolution_y
    right = co.rotation_euler.to_matrix() @ Vector((1, 0, 0))
    up = co.rotation_euler.to_matrix() @ Vector((0, 1, 0))
    fov_h = 2 * math.atan(18.0 / lens) if aspect >= 1 else 2 * math.atan(18.0 / lens * aspect)
    fov_v = 2 * math.atan(math.tan(fov_h / 2) / aspect)
    corners = [Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
    dist = 0.1
    for p in corners:
        q = p - c
        depth = q.dot(-d)
        dist = max(dist, abs(q.dot(right)) * margin / math.tan(fov_h / 2) - depth,
                   abs(q.dot(up)) * margin / math.tan(fov_v / 2) - depth)
    co.location = c + d * dist
    return co


def render(path, objs=None, res=(640, 640), az=-30.0, el=15.0, lens=60.0, samples=24, target=None, margin=1.12):
    s = bpy.context.scene
    eevee(s)
    s.render.resolution_x, s.render.resolution_y = res
    s.render.resolution_percentage = 100
    s.render.film_transparent = False
    try:
        s.eevee.taa_render_samples = samples
    except Exception:
        pass
    try:
        s.view_settings.view_transform = "AgX"
        s.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        s.view_settings.view_transform = "Standard"
    if objs is not None:
        camera(objs, az, el, lens, margin, target)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    s.render.image_settings.file_format = "PNG"
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def sheet(paths, out, cols=4, cell=None, labels=None, bg=(0.06, 0.06, 0.08)):
    """Contact sheet with numpy (no PIL inside Blender). Labels are drawn by sheet.py outside Blender."""
    import numpy as np
    ims = []
    for p in paths:
        if not os.path.exists(p):
            continue
        im = bpy.data.images.load(p)
        w, h = im.size
        a = np.empty(w * h * 4, dtype=np.float32)
        im.pixels.foreach_get(a)
        ims.append(a.reshape(h, w, 4)[::-1])
        bpy.data.images.remove(im)
    if not ims:
        return None
    ch, cw = ims[0].shape[:2]
    rows = (len(ims) + cols - 1) // cols
    S = np.zeros((rows * ch, cols * cw, 4), np.float32)
    S[..., :3] = bg
    S[..., 3] = 1
    for i, a in enumerate(ims):
        r, c = divmod(i, cols)
        a = a[:ch, :cw]
        S[r * ch:r * ch + a.shape[0], c * cw:c * cw + a.shape[1]] = a
    img = bpy.data.images.new("sheet", cols * cw, rows * ch)
    img.pixels.foreach_set(S[::-1].ravel())
    img.filepath_raw = out
    img.file_format = "PNG" if out.lower().endswith("png") else "JPEG"
    img.save()
    return out
