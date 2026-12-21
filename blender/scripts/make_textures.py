"""Paint every shared texture into assets/textures/ (system Python: numpy + opencv).

python blender/scripts/make_textures.py [name ...] [extras]
"""
import os
import sys
import time

import lib_tex as T

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures")
os.makedirs(OUT, exist_ok=True)
N = 1024

# name: painter. Tile sizes in metres live in lib_geo.MATS and must match.
SETS = {
    "stone_wall": lambda: T.stone(N, 2.0, 5, seed=1),
    "stone_ext": lambda: T.stone(N, 2.0, 5, seed=101, base="#75716c", warm="#7d6f5e", cool="#6a6d78", moss=0.10, crack=0.5, contrast=0.55),
    "stone_cellar": lambda: T.stone(N, 2.0, 6, 0.28, 0.55, base="#62594f", warm="#77624a", cool="#57575e", seed=131, crack=0.7),
    "stone_trim": lambda: T.plain_stone(N),
    "floor_checker": lambda: T.checker(2048),
    "floor_flag": lambda: T.stone(N, 2.0, 4, 0.40, 0.80, base="#565459", warm="#665646", cool="#454d5e", seed=151,
                                  bevel=0.022, contrast=0.6, crack=0.8),
    "cobble": lambda: T.cobble(N, 2.0, 6, moss=0.30, leaves=0.4),
    "roof_slate": lambda: T.slate(N),
    "wood_plank": lambda: T.wood(N),
    "wood_dark": lambda: T.wood(N, planks=6, seed=19, base="#3b2418", light="#5d3b25", dark="#170d08"),
    "iron": lambda: T.metal(512, rust=0.2, rustc="#4a2e20"),
    "brass": lambda: T.metal(512, seed=12, base="#64492a", hi="#c09a5a", rust=0.16, rustc="#3a3a2a", gold=True),
    "rock_hill": lambda: T.rock(N),
    "ground_moss": lambda: T.moss_ground(N),
    "ground_dirt": lambda: T.dirt(N),
    "ground_litter": lambda: T.litter(N),
}


def extras():
    for name, kw in {
        "glass_lit": dict(seed=51),
        "glass_moon": dict(tint="#8fb8ff", deep="#122a63", seed=52, pane=(4, 9), style="rect"),
        "glass_violet": dict(tint="#b06cff", deep="#2a1060", seed=53),
        "glass_dark": dict(tint="#2a3350", deep="#0a0d18", seed=54),
    }.items():
        c, e = T.glass(512, 1024, **kw)
        T.save_rgb(f"{OUT}/{name}.jpg", c)
        if name != "glass_dark":
            T.save_rgb(f"{OUT}/{name}_e.jpg", e)
    T.save_rgba(OUT + "/rug_round.png", *T.rug_round())
    T.save_rgb(OUT + "/rug_runner.jpg", T.rug_runner())
    T.save_rgba(OUT + "/floor_medallion.png", *T.medallion())
    T.save_rgba(OUT + "/map_parchment.png", *T.parchment_map())
    f = T.flame_card()
    T.save_rgba(OUT + "/flame_card.png", f[..., :3], f[..., 3])
    b = T.beam_card()
    T.save_rgba(OUT + "/moonbeam.png", b[..., :3], b[..., 3])


only = sys.argv[1:]
for name, fn in SETS.items():
    if only and name not in only:
        continue
    t = time.time()
    T.save_set(OUT, name, fn())
    print(f"{name}: {time.time() - t:.1f}s", flush=True)
if not only or "extras" in only:
    extras()
    print("extras done")
