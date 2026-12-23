"""Contact sheet of a place next to its art: python tools/stage2_sheet.py <out.jpg> <columns> <width> <picture[=caption]> ...
Pictures of the game: godot --path . --resolution 1280x720 --rendering-method mobile -- --tour="<level>:x,y,z,yaw;..." (see scripts/tour.gd)."""
import sys
from PIL import Image, ImageDraw, ImageFont
out, cols, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
h = w * 9 // 16
items = [a.split("=", 1) if "=" in a else [a, ""] for a in sys.argv[4:]]
sheet = Image.new("RGB", (cols * w, -(-len(items) // cols) * h), (8, 8, 14))
f = ImageFont.truetype("arial.ttf" if sys.platform == "win32" else "DejaVuSans.ttf", w // 32)
for i, (p, cap) in enumerate(items):
    im = Image.open(p).convert("RGB")
    k = max(w / im.width, h / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = (im.width - w) // 2, (im.height - h) // 2
    im = im.crop((x, y, x + w, y + h))
    d = ImageDraw.Draw(im)
    d.text((10, 8), cap, font=f, fill=(255, 226, 150), stroke_width=2, stroke_fill=(0, 0, 0))
    sheet.paste(im, (i % cols * w, i // cols * h))
sheet.save(out, quality=88)
