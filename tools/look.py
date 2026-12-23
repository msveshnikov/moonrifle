"""python tools/look.py out.jpg columns width picture…      a quick sheet to look at"""
import sys
from PIL import Image
o, c, w, f = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4:]
h = w * 9 // 16
im = Image.new("RGB", (w * c, h * ((len(f) + c - 1) // c)))
for i, p in enumerate(f):
    im.paste(Image.open(p).convert("RGB").resize((w, h)), (i % c * w, i // c * h))
im.save(o, quality=88)
