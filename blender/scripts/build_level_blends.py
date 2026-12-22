"""Level .blend files from assets/levels/<id>_layout.json (Blender 5.x).

    blender -b --factory-startup -P blender/scripts/build_level_blends.py -- [ids...] [--assets] [--render]

Writes blender/levels/<id>.blend. The JSON stays the source of truth (blender/scripts/build_levels.py makes it);
the .blend is a view of the same level for looking around, measuring and rendering, nothing reads it back.
blender/levels/_assets.blend holds every asset once, a collection each; the levels link them and place collection instances.
Pass --assets to rebuild that file (after a change in assets/, or when a level uses a new asset).
Godot (x, y, z) -> Blender (x, -z, y); yaw is the rotation around Blender's Z; a marker faces local -Y.
Textures stay external (../../assets/textures).  --render: a check picture per level in build/level_blends (git-ignored).
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "blender", "levels")
ASSETS = os.path.join(OUT, "_assets.blend")
IDS = ["hall", "bedroom", "forge", "greenhouse", "library", "outside"]


def v(p):
    return Vector((p[0], -p[2], p[1]))


def collection(name, parent):
    c = bpy.data.collections.new(name)
    parent.children.link(c)
    return c


def lit_state(i, preset):
    if i.get("light", "always") == "always":
        return True
    lit = preset["lit"]
    return i["light"] in lit if isinstance(lit, list) else lit in ("all", i["light"])


def load(id):
    return json.load(open(os.path.join(ROOT, "assets", "levels", id + "_layout.json")))


def variant(i, preset):
    """(collection name, lamps, flames)"""
    lit = lit_state(i, preset)
    lamps = lit and not i.get("no_light", False)
    has = i["asset"] in LAMPS
    return i["asset"] + ("" if lamps or not has else "__nolight" if lit else "__unlit"), lamps, lit


def with_lamps():
    out = set()
    for lib in ("props", "architecture"):
        d = os.path.join(ROOT, "assets", lib)
        for f in os.listdir(d):
            if f.endswith(".gltf") and '"LIGHT_' in open(os.path.join(d, f)).read():
                out.add(f[:-5])
    return out


LAMPS = with_lamps()


def asset_collection(lib, cache, i, preset):
    key, lamps, lit = variant(i, preset)
    if key in cache:
        return
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", i["lib"], i["asset"] + ".gltf"),
                              export_import_convert_lighting_mode="RAW")
    c = collection(key, lib)
    for o in set(bpy.data.objects) - before:
        name = o.name.split(".")[0]
        # colliders are for the engine; the leftovers of a switched-off lamp go too
        drop = name.endswith(("-colonly", "-convcolonly")) or name.startswith("Icosphere") \
            or (o.type == "LIGHT" and not lamps) or (name.startswith("FLAME_") and not lit)
        if drop:
            bpy.data.objects.remove(o)
            continue
        if o.type == "LIGHT":
            o.data.energy *= 45          # engine units -> watts, by eye
        for u in list(o.users_collection):
            u.objects.unlink(o)
        c.objects.link(o)
    c.use_fake_user = True
    cache[key] = c


def merge_duplicates():
    """The importer makes a new image and material for every file: keep one of each."""
    first = {}
    for img in list(bpy.data.images):
        p = bpy.path.abspath(img.filepath)
        if p and img.source == "FILE":
            k = (os.path.normpath(p), img.colorspace_settings.name)
            if k in first:
                img.user_remap(first[k])
                bpy.data.images.remove(img)
            else:
                first[k] = img
    first = {}
    for m in sorted(bpy.data.materials, key=lambda m: m.name):
        k = m.name.rsplit(".", 1)[0] if m.name[-3:].isdigit() else m.name
        if k in first:
            m.user_remap(first[k])
            bpy.data.materials.remove(m)
        else:
            first[k] = m


def sun(name, q, coll):
    l = bpy.data.lights.new(name, "SUN")
    l.color, l.energy, l.use_shadow = q["color"][:3], q["energy"] * 2, q["shadow"]
    o = bpy.data.objects.new(name, l)
    o.rotation_euler = v(q["dir"]).to_track_quat("Z", "Y").to_euler()
    o.location = v(q["dir"]).normalized() * 60
    coll.objects.link(o)


def save(path):
    os.makedirs(OUT, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    bpy.ops.file.make_paths_relative()
    bpy.ops.wm.save_mainfile(compress=True)


def build_assets():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lib, cache = collection("LIB", bpy.context.scene.collection), {}
    for id in IDS:
        d = load(id)
        preset = d["lighting"]["presets"][d["lighting"]["default"]]
        for i in d["instances"]:
            asset_collection(lib, cache, i, preset)
    merge_duplicates()
    bpy.context.view_layer.layer_collection.children["LIB"].exclude = True
    bpy.data.orphans_purge(do_recursive=True)
    save(ASSETS)
    missing = [i.filepath for i in bpy.data.images if i.source == "FILE" and not os.path.exists(bpy.path.abspath(i.filepath))]
    print("BLEND _assets: %d collections, %d images, %d missing, %.1f MB" % (len(cache), len(bpy.data.images), len(missing), os.path.getsize(ASSETS) / 1e6))


def build(id, render):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    d = load(id)
    preset = d["lighting"]["presets"][d["lighting"]["default"]]
    sc = bpy.context.scene
    sc.name = id
    sc.unit_settings.system = "METRIC"
    groups = {n: collection(n, sc.collection) for n in ["Structure", "Props", "Markers", "Areas", "Colliders", "Light", "Cameras"]}
    keys = sorted({variant(i, preset)[0] for i in d["instances"]})
    with bpy.data.libraries.load(ASSETS, link=True, relative=False) as (src, dst):
        lost = set(keys) - set(src.collections)
        if lost:
            raise SystemExit("not in _assets.blend, run with --assets: %s" % sorted(lost))
        dst.collections = list(keys)
    cache = dict(zip(keys, dst.collections))
    for i in d["instances"]:
        c = cache[variant(i, preset)[0]]
        o = bpy.data.objects.new(i.get("id", i["asset"]), None)
        o.instance_type, o.instance_collection = "COLLECTION", c
        o.empty_display_size = .2
        o.location = v(i["pos"])
        o.rotation_euler.z = math.radians(i["yaw"])
        o.scale = [i.get("scale", 1)] * 3
        for k in ("light", "gain", "range"):
            if k in i:
                o[k] = i[k]
        groups["Structure" if i["group"] == "structure" else "Props"].objects.link(o)
    for m in d["markers"] + d["stations"] + d["lights"]:
        o = bpy.data.objects.new("MK_" + m["name"] if m["name"] in bpy.data.objects else m["name"], None)
        o.empty_display_type, o.empty_display_size = "SINGLE_ARROW" if "light" not in m["name"] else "SPHERE", .5
        o.location = v(m["pos"])
        o.rotation_euler.z = math.radians(m["yaw"])
        o.show_name = True
        o["data"] = json.dumps(m)
        # the arrow of the empty points along Z: show the facing (-Y) with axes instead
        if o.empty_display_type == "SINGLE_ARROW":
            o.empty_display_type = "ARROWS"
        groups["Markers"].objects.link(o)
    for coll, items in (("Areas", d["areas"]), ("Colliders", d["colliders"])):
        for a in items:
            o = bpy.data.objects.new(a["name"], None)
            o.empty_display_type, o.empty_display_size = "CUBE", 1
            p, q = v(a["min"]), v(a["max"])
            o.location, o.scale = (p + q) / 2, [abs(x) / 2 for x in (q - p)]
            groups[coll].objects.link(o)
    for n in ("sun", "fill"):
        if n in preset:
            sun(n.capitalize(), preset[n], groups["Light"])
    w = bpy.data.worlds.new(id)
    sc.world = w
    w.use_nodes = True
    bg = next((n for n in w.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg is None:
        bg = w.node_tree.nodes.new("ShaderNodeBackground")
        w.node_tree.links.new(bg.outputs[0], w.node_tree.nodes.new("ShaderNodeOutputWorld").inputs[0])
    bg.inputs[0].default_value = (*preset["ambient"][:3], 1)
    bg.inputs[1].default_value = preset["ambient_energy"] * .35
    for c in d["cameras"]:
        cam = bpy.data.cameras.new("CAM_" + c["name"])
        cam.sensor_fit, cam.lens_unit, cam.angle = "HORIZONTAL", "FOV", math.radians(c["fov"])
        cam.clip_start, cam.clip_end = .05, 400
        o = bpy.data.objects.new(cam.name, cam)
        o.location = v(c["pos"])
        o.rotation_euler = (v(c["target"]) - v(c["pos"])).to_track_quat("-Z", "Y").to_euler()
        groups["Cameras"].objects.link(o)
        sc.camera = sc.camera or o
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    path = os.path.join(OUT, id + ".blend")
    save(path)
    print("BLEND %s: %d instances of %d assets, library %s, %.2f MB" % (
        id, len(d["instances"]), len(keys), bpy.data.libraries[0].filepath, os.path.getsize(path) / 1e6))
    if render:
        sc.render.filepath = os.path.join(ROOT, "build", "level_blends", id + ".png")
        sc.render.resolution_percentage = 50
        sc.eevee.taa_render_samples = 8
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--assets" in args or not os.path.exists(ASSETS):
        build_assets()
    for id in [a for a in args if a in IDS] or IDS:
        build(id, "--render" in args)
