"""Contact sheets of task 8 from Godot screenshots -> renders/previews/stage2/
python blender/scripts/stage2_sheets.py CHARS KIT     CHARS = output of tools/char_check/run.sh, KIT = output of tools/kit_check/run.sh"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
P = os.path.join(ROOT, "renders", "previews")
OUT = os.path.join(P, "stage2")
ART = os.path.join(ROOT, "concept", "locations")
CHARS, KIT = sys.argv[1:3]
W = 1920
os.makedirs(OUT, exist_ok=True)
try:
    FONT = ImageFont.truetype("arial.ttf", 20)
except OSError:
    FONT = ImageFont.load_default()


def row(items, h=None, crop=None):
    """[(path, label)] side by side over the whole width."""
    ims = [(Image.open(p).convert("RGB"), t) for p, t in items if os.path.exists(p)]
    if crop:
        ims = [(i.crop((int(.04 * i.width), int(crop[0] * i.height), int(.96 * i.width), int(crop[1] * i.height))), t) for i, t in ims]
    h = min(h or 9999, int(W / sum(i.width / i.height for i, _ in ims)))
    out = Image.new("RGB", (W, h), (14, 16, 26))
    x = (W - sum(int(i.width * h / i.height) for i, _ in ims)) // 2
    for i, t in ims:
        w = int(i.width * h / i.height)
        out.paste(i.resize((w, h), Image.LANCZOS), (x, 0))
        ImageDraw.Draw(out).text((x + 10, 7), t, fill=(255, 235, 130), font=FONT, stroke_width=2, stroke_fill=(0, 0, 0))
        x += w
    return out


def sheet(name, rows):
    S = Image.new("RGB", (W, sum(r.height + 6 for r in rows)), (14, 16, 26))
    y = 0
    for r in rows:
        S.paste(r, (0, y))
        y += r.height + 6
    S.save(os.path.join(OUT, name + ".jpg"), quality=88)
    print(name, S.size)


def c(n, t="mobile"):
    return os.path.join(CHARS, "%s_s2_%s.png" % (t, n))


def k(n, t="mobile"):
    return os.path.join(KIT, "%s_p2_%s.png" % (t, n))


def props(*names):
    return [(os.path.join(P, "props", n + ".png"), n) for n in names]


sheet("beasts", [row([(c(a), a), (c(b), b)], crop=(.10, .87)) for a, b in (("stag", "lynx"), ("owl", "drowned"), ("toad", "crawler"), ("knight", "shade"))] + [row([(c("dawn"), "at dawn"), (c("crust"), "with crust")])])
sheet("bosses", [row([(c("leshy"), "Leshy, phases 1-3"), (c("mire"), "Mother Mire, phases 1-3")], crop=(.14, .74)), row([(c("shooter"), "The First Shooter, phases 1-3"), (c("darkness"), "The Darkness, phases 1-3")], crop=(.07, .82)),
                 row([(c("leshy_crust"), "crust whole and broken"), (c("swamp_fx"), "tongue of the toad, wisps")])])
sheet("mother", [row([(c("family"), "mother and children"), (c("mother_bed"), "asleep")]), row([(c("mother_face"), "asleep"), (k("mother"), "her room")]), row([(os.path.join(ART, "secret_room.png"), "concept art")], 700)])
sheet("thicket", [row([(k("thicket"), "Godot, Mobile"), (k("thicket", "compat"), "Godot, Compatibility")]), row(props("giant_tree", "root_bridge", "forester_hut", "root_barrier")), row(props("mushroom_giant", "mushroom_small", "hollow_log", "skull_lantern"))])
sheet("swamp", [row([(k("swamp"), "Godot, Mobile"), (k("swamp", "compat"), "Godot, Compatibility")]), row(props("sunken_house", "sunken_belfry", "willow_dead", "boat_wreck", "reeds"))])
sheet("heart", [row([(k("heart"), "Godot, Mobile"), (k("heart", "compat"), "Godot, Compatibility")]), row(props("standing_stone", "stone_gate", "ruin_wall", "ruin_arch")), row(props("gravestone", "grave_angel", "tomb", "moon_shard"))])
sheet("observatory", [row([(k("observatory"), "Godot, Mobile"), (k("observatory", "compat"), "Godot, Compatibility")]), row(props("telescope", "crystal_orb", "armillary", "desk"))])
sheet("rooms", [row([(k("armoury"), "armoury"), (k("alchemy"), "alchemy")]), row([(k("gallery"), "gallery: four alive, two asleep"), (c("portraits"), "portraits: asleep above, alive below")]), row(props("weapon_rack", "jacket_stand", "sword_bench", "training_dummy", "potion_table"))])
