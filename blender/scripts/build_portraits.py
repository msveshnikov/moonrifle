"""Portraits of the gallery of the family: our own characters, rendered and turned into oil paintings.

blender -b --factory-startup -P blender/scripts/build_portraits.py -- [names]
Writes assets/textures/portraits/<name>.png (the figure with alpha) and <name>_bg.jpg (the scene behind it), 512 x 768.
Two layers: a sleeping portrait is a dull picture, a living one moves (assets/materials/portrait.gdshader, scripts/portrait.gd).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
C = os.path.join(ROOT, "assets", "characters")
OUT = os.path.join(ROOT, "assets", "textures", "portraits")
W, H = 512, 768
V = Vector
# figures [(gltf, clip, 0..1, x, y, yaw)], camera height and height of the picture in metres, light colours, sky, hills
P = {
    "mother": dict(who=[("mother", "idle", .1, 0, 0, 14)], z=1.38, size=1.02, key=(1, .80, .55), rim=(.45, .6, 1), sky=((.05, .07, .17), (.38, .26, .30)), moon=(.76, .80, .085)),
    "heirs": dict(who=[("selena", "idle_rifle", .1, -.30, 0, 24), ("leo", "idle_sword", .1, .32, .22, -20)], z=1.44, size=1.36, key=(1, .82, .60), rim=(.4, .6, 1), sky=((.04, .07, .18), (.20, .24, .40)), moon=(.5, .85, .08)),
    "shooter": dict(who=[("shooter", "idle", .1, 0, 0, 20)], z=1.62, size=1.20, key=(1, .72, .45), rim=(.9, .25, .2), sky=((.05, .035, .06), (.34, .13, .09)), moon=(.24, .82, .09)),
    "leshy": dict(who=[("leshy", "idle", .2, 0, 0, 12)], z=2.70, size=3.1, key=(.80, 1, .62), rim=(.4, .9, .6), sky=((.03, .07, .06), (.16, .26, .14)), moon=(.80, .84, .07)),
    "mire": dict(who=[("mire", "idle", .2, 0, 0, 10)], z=2.45, size=3.2, key=(.65, .95, .85), rim=(.35, .75, .8), sky=((.02, .06, .08), (.12, .24, .22)), moon=(.22, .84, .07)),
    "darkness": dict(who=[("darkness", "idle", .1, 0, 0, 0)], z=3.15, size=3.9, key=(.75, .60, .85), rim=(1, .12, .10), fill=50, sky=((.03, .01, .04), (.22, .04, .07)), moon=None),
}
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def lamp(pos, at, power, col, size):
    d = bpy.data.lights.new("l", "AREA")
    d.energy, d.color, d.size = power, col, size
    o = bpy.data.objects.new("l", d)
    bpy.context.scene.collection.objects.link(o)
    o.location = pos
    o.rotation_euler = (V(at) - V(pos)).to_track_quat("-Z", "Y").to_euler()


def figure(name, clip, t, x, y, yaw):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(C, name + ".gltf"))
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    for o in new:
        if o.type == "MESH" and o.name.startswith(("Icosphere",)):
            o.hide_render = True
        if o.type == "MESH":                               # the marks of the weak spots are no paint
            for ca in list(o.data.color_attributes):
                o.data.color_attributes.remove(ca)
            for m in o.data.materials:
                for nd in [n for n in m.node_tree.nodes if n.type in ("VERTEX_COLOR", "ATTRIBUTE")]:
                    for ln in [l for out in nd.outputs for l in out.links]:
                        mix, sock = ln.to_node, ln.to_socket
                        m.node_tree.links.remove(ln)
                        sock.default_value = (1, 1, 1, 1)
    act = next(a for a in bpy.data.actions if a.name.split(".")[0] in (clip, clip + "_" + arm.name) or a.name.startswith(clip + "_" + arm.name))
    arm.animation_data.action = act
    if hasattr(arm.animation_data, "action_slot") and act.slots:
        arm.animation_data.action_slot = act.slots[0]
    f = act.frame_range[0] + t * (act.frame_range[1] - act.frame_range[0])
    bpy.context.scene.frame_set(int(f))
    top = [o for o in new if o.parent is None]
    M = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
    for o in top:
        o.matrix_world = M @ o.matrix_world


def blur(a, r):
    """Box blur through running sums, edges repeated."""
    for ax in (0, 1):
        p = [(0, 0)] * a.ndim
        p[ax] = (r + 1, r)
        c = np.cumsum(np.pad(a, p, mode="edge"), axis=ax, dtype=np.float64)
        n = a.shape[ax]
        a = ((np.take(c, range(2 * r + 1, 2 * r + 1 + n), ax) - np.take(c, range(0, n), ax)) / (2 * r + 1)).astype(np.float32)
    return a


def oil(a, r):
    """Kuwahara filter: every pixel takes the calmest of the four squares around it = strokes with hard edges."""
    m = blur(a, r)
    s = (blur(a * a, r) - m * m)[..., :3].sum(-1)
    best, out = None, None
    for dy in (-r, r):
        for dx in (-r, r):
            sv, mv = np.roll(s, (dy, dx), (0, 1)), np.roll(m, (dy, dx), (0, 1))
            if best is None:
                best, out = sv, mv
            else:
                k = sv < best
                best = np.where(k, sv, best)
                out = np.where(k[..., None], mv, out)
    return out


def fbm(h, w, cells, seed, octaves=4):
    rng = np.random.default_rng(seed)
    out, amp = np.zeros((h, w), np.float32), 1.0
    for o in range(octaves):
        n = cells * 2 ** o
        g = rng.random((n * h // w + 2, n + 2)).astype(np.float32)
        y, x = np.linspace(0, g.shape[0] - 1.001, h), np.linspace(0, n, w)
        yi, xi = y.astype(int), x.astype(int)
        fy, fx = (y - yi)[:, None], (x - xi)[None]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        out += amp * ((g[yi][:, xi] * (1 - fx) + g[yi][:, xi + 1] * fx) * (1 - fy) + (g[yi + 1][:, xi] * (1 - fx) + g[yi + 1][:, xi + 1] * fx) * fy)
        amp *= .5
    return out / (2 - 2 * .5 ** octaves)


def scene(c, seed):
    """Night sky, moon, hills with a castle or trees, painted wet in wet. Row 0 = bottom."""
    y = np.linspace(0, 1, H)[:, None]
    x = np.linspace(0, 1, W)[None]
    top, low = (np.array(k, np.float32) for k in c["sky"])
    n = fbm(H, W, 3, seed)
    a = low[None, None] * (1 - y[..., None]) + top[None, None] * y[..., None] + 0
    a = np.repeat(a, W, 1) if a.shape[1] == 1 else a
    a = a * (.55 + .95 * n[..., None])
    if c["moon"]:
        mx, my, mr = c["moon"]
        d = np.hypot((x - mx), (y - my) * H / W)
        a += (np.array([.45, .5, .62]) * np.exp(-(d / .20) ** 2)[..., None] * .55)
        a = np.where((d < mr)[..., None], np.array([.80, .80, .72]) * (.72 + .3 * fbm(H, W, 9, seed + 5))[..., None], a)
    for k in range(3):                                     # hills, the nearest is the darkest
        ridge = .40 - .10 * k + .10 * (fbm(1 * H, W, 4 + 2 * k, seed + 20 + k)[H // 2] - .5) * 2
        for i in range(26 if k else 0):                    # firs
            q = np.random.default_rng(seed * 7 + i + 100 * k)
            cx, hh = q.random(), q.uniform(.03, .10) * (1 + k * .6)
            ridge = np.maximum(ridge, ridge[int(cx * (W - 1))] + hh - np.abs(x[0] - cx) * 6.0)
        m = np.clip((ridge[None] - y) * 60, 0, 1)[..., None]
        a = a * (1 - m) + (low * (.34 - .10 * k) * (.6 + .8 * n[..., None])) * m
    vig = 1 - .55 * np.clip(np.hypot(x - .5, (y - .5) * 1.1) * 1.5 - .25, 0, 1)
    return np.clip(a * vig[..., None], 0, 1).astype(np.float32)


def save(a, path, fmt):
    im = bpy.data.images.new("t", W, H, alpha=fmt == "PNG")
    if a.shape[2] == 3:
        a = np.concatenate([a, np.ones((H, W, 1), np.float32)], 2)
    im.alpha_mode = "STRAIGHT"
    im.pixels.foreach_set(np.clip(a, 0, 1).astype(np.float32).ravel())
    im.filepath_raw = path
    im.file_format = fmt
    im.save(quality=90)
    bpy.data.images.remove(im)


os.makedirs(OUT, exist_ok=True)
for i, n in enumerate(P):
    if ARGS and n not in ARGS:
        continue
    c = P[n]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    for w in c["who"]:
        figure(*w)
    z, s = c["z"], c["size"]
    cd = bpy.data.cameras.new("c")
    cd.lens, cd.sensor_fit, cd.sensor_height = 70, "VERTICAL", 24
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    dist = s * 70 / 24
    cam.location = (0, -dist, z + .02 * s)
    cam.rotation_euler = (V((0, 0, z)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    lamp((-1.1 * s, -1.5 * s, z + 1.0 * s), (0, 0, z), 95 * s * s, c["key"], .7 * s)
    lamp((1.3 * s, 1.2 * s, z + .8 * s), (0, 0, z), 120 * s * s, c["rim"], .5 * s)
    lamp((1.5 * s, -1.6 * s, z - .2 * s), (0, 0, z), 14 * s * s, c["rim"], 1.4 * s)
    lamp((-.2 * s, -1.8 * s, z - .5 * s), (0, 0, z + .2 * s), c.get("fill", 16) * s * s, c["key"], .9 * s)
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (.012, .013, .02)
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.view_settings.view_transform = "Standard"
    tmp = os.path.join(bpy.app.tempdir, n + ".png")
    sc.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(tmp)
    a = np.empty(W * H * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(H, W, 4)
    bg = scene(c, 11 + i)
    al = a[..., 3:]
    full = a[..., :3] * al + bg * (1 - al)
    lum = full @ np.array([.3, .6, .1], np.float32)
    full = np.clip((full - .02) * 1.12, 0, 1) ** .92
    fine = oil(full, 2)
    rough = oil(full, 5)
    detail = np.clip(np.abs(lum - blur(lum[..., None], 6)[..., 0]) * 9, 0, 1)[..., None]
    img = rough * (1 - detail) + fine * detail
    canvas = fbm(H, W, 120, 3, 1)[..., None] - .5            # threads of the canvas and warm varnish
    stroke = fbm(H, W, 40, 9 + i, 2)[..., None] - .5
    fin = lambda q: np.clip(q * (1 + .16 * canvas + .20 * stroke) * np.array([1.04, .98, .88]) + np.array([.012, .008, .0]), 0, 1)
    base = oil(bg, 6)
    save(fin(base), os.path.join(OUT, n + "_bg.jpg"), "JPEG")
    fade = np.clip(np.linspace(0, 1, H) / .12, 0, 1)[:, None, None]     # the figure sinks into the dark at the lower edge
    save(np.concatenate([fin(img * (.35 + .65 * fade)), oil(al, 2)], 2), os.path.join(OUT, n + ".png"), "PNG")
    prev = fin(img * (.35 + .65 * fade)) * al + fin(base) * (1 - al)
    save(prev.astype(np.float32), os.path.join(ROOT, "renders", "previews", "portrait_%s.jpg" % n), "JPEG")
    print("PORTRAIT", n)
