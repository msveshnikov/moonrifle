"""Labelled contact sheet (system Python + Pillow, not Blender).

python blender/scripts/sheet.py out.jpg COLS CELL img1.png img2.png ...   (label = file name without prefix)
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

out, cols, cell = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
files = [f for f in sys.argv[4:] if os.path.exists(f)]
font = None
for name in ("segoeui.ttf", "arial.ttf"):
    try:
        font = ImageFont.truetype(name, max(12, cell // 22))
        break
    except OSError:
        pass
im0 = Image.open(files[0])
ch = int(cell * im0.height / im0.width)
lab = max(18, cell // 14)
rows = (len(files) + cols - 1) // cols
S = Image.new("RGB", (cols * cell, rows * (ch + lab)), (14, 14, 20))
d = ImageDraw.Draw(S)
for i, f in enumerate(files):
    r, c = divmod(i, cols)
    im = Image.open(f).convert("RGB")
    im.thumbnail((cell, ch), Image.LANCZOS)
    S.paste(im, (c * cell + (cell - im.width) // 2, r * (ch + lab) + (ch - im.height) // 2))
    t = os.path.splitext(os.path.basename(f))[0]
    d.text((c * cell + 6, r * (ch + lab) + ch + 1), t, fill=(230, 215, 180), font=font)
S.save(out, quality=88)
print("sheet", out, S.size)
