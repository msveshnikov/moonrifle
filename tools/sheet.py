"""Contact sheet of numbered pictures.  python tools/sheet.py folder out.jpg columns [first last]"""
import glob, os, sys
from PIL import Image, ImageDraw
d, out, cols = sys.argv[1], sys.argv[2], int(sys.argv[3])
a, b = (int(x) for x in sys.argv[4:6]) if len(sys.argv) > 5 else (0, 10 ** 6)
fs = [f for f in sorted(glob.glob(os.path.join(d, "*.jpg"))) if a <= int(os.path.basename(f)[:-4]) <= b]
ims = [Image.open(f) for f in fs]
k = float(os.environ.get("CROP", 1))              # keep the middle, a little below the centre
if k < 1:
    W, H = ims[0].size
    x, y = int(W * (1 - k) / 2), int(H * (1 - k) * .62)
    ims = [i.crop((x, y, x + int(W * k), y + int(H * k))) for i in ims]
w, h = ims[0].size
sheet = Image.new("RGB", (w * cols, h * -(-len(ims) // cols)))
for i, im in enumerate(ims):
    ImageDraw.Draw(im).text((6, 4), os.path.basename(fs[i])[:-4], fill=(255, 255, 0))
    sheet.paste(im, (i % cols * w, i // cols * h))
sheet.save(out, quality=88)
print(out, len(ims), sheet.size)
