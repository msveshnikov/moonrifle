"""python blender/scripts/grid_sheet.py OUT.jpg COLUMNS WIDTH file[=label] ...     pictures side by side with labels (task 9)"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

out, cols, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
items = [(a.split("=", 1) + [os.path.splitext(os.path.basename(a))[0]])[:2] for a in sys.argv[4:]]
ims = []
for p, t in items:
    i = Image.open(p).convert("RGB")
    ims.append((i.resize((w, int(i.height * w / i.width)), Image.LANCZOS), t))
rows = [ims[k:k + cols] for k in range(0, len(ims), cols)]
S = Image.new("RGB", (w * cols, sum(max(i.height for i, _ in r) for r in rows)), (14, 16, 26))
try:
    F = ImageFont.truetype("arial.ttf", 20)
except OSError:
    F = ImageFont.load_default()
y = 0
for r in rows:
    for k, (i, t) in enumerate(r):
        S.paste(i, (k * w, y))
        ImageDraw.Draw(S).text((k * w + 10, y + 7), t, fill=(255, 235, 130), font=F, stroke_width=2, stroke_fill=(0, 0, 0))
    y += max(i.height for i, _ in r)
os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
S.save(out, quality=88)
print(out, S.size)
