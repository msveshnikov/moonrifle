"""Import settings of the textures (written into the .import files), one profile per target.
python tools/textures.py desktop|android|web [project folder]      then: godot --headless --import

Everything that lies on a 3D surface gets mipmaps and GPU compression; interface pictures and data maps stay lossless.
desktop  as authored, orm maps up to 512            (the state that is committed)
android  colour 1024, normal and orm 512
web      512 for everything except Selena, 256 for the normal maps of props and walls, large pictures lossy, Basis Universal: one file for desktop (S3TC) and phone (ETC2) browsers"""
import os, re, sys
from glob import glob
P = sys.argv[1]
ROOT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(__file__), "..")
LIMIT = {"desktop": (0, 0, 512), "android": (1024, 512, 512), "web": (512, 512, 256)}[P]      # colour, normal, orm
RAW = ("/ui/", "/levels/", "map_parchment")


def setting(s, key, v):
    s, n = re.subn(r"(?m)^%s=.*$" % re.escape(key), "%s=%s" % (key, v), s)
    assert n == 1, key
    return s


n = 0
for f in sorted(glob(os.path.join(ROOT, "assets/**/*.import"), recursive=True)):
    s = open(f).read()
    if P == "web" and 'importer="texture"' in s and os.path.basename(f) in ("title.jpg.import", "splash.png.import", "outside_map.png.import"):      # big flat pictures
        s = setting(setting(s, "compress/mode", 1), "compress/lossy_quality", 0.85)
        s = re.sub(r'(?m)^path(\.\w+)?=.*\n', "", s)
        open(f, "w").write(s); n += 1
        continue
    if 'importer="texture"' not in s or any(r in f.replace("\\", "/") for r in RAW):
        continue
    name = os.path.basename(f)[:-7].rsplit(".", 1)[0]
    kind = 1 if re.search(r"(_n|_normal)$", name) else 2 if re.search(r"(_orm|_rm|_fx|_e|_emissive)$", name) else 0
    lim = LIMIT[kind]
    if P == "web" and kind == 1 and ("/props/" in f.replace("\\", "/") or "/architecture/" in f.replace("\\", "/")):
        lim = 256
    if "selena" in name and P != "desktop":
        lim = 1024 if kind != 2 else 512
    if name.startswith(("fx_", "flame", "moonbeam")):
        lim = 256 if P == "web" else 0
    for k, v in {"compress/mode": 4 if P == "web" else 2, "compress/normal_map": 1 if kind == 1 else 2, "compress/rdo_quality_loss": 1.5 if P == "web" else 0.0,
                 "mipmaps/generate": "true", "process/size_limit": lim, "detect_3d/compress_to": 0}.items():
        s = setting(s, k, v)
    s = re.sub(r'(?m)^path(\.\w+)?=.*\n', "", s)      # the importer writes the new file names
    open(f, "w").write(s); n += 1
print(P, n, "textures")
