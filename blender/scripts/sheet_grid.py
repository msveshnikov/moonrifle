"""Puts the frames of char_strip.py into one picture.   python sheet_grid.py DIR out.jpg COLUMNS"""
import glob
import os
import sys

from PIL import Image, ImageDraw

d, out, cols = sys.argv[1], sys.argv[2], int(sys.argv[3])
files = sorted(glob.glob(d + "/*.png"))
im = [Image.open(f).convert("RGB") for f in files]
w, h = im[0].size
S = Image.new("RGB", (w * cols, h * ((len(im) + cols - 1) // cols)))
for i, (f, m) in enumerate(zip(files, im)):
    ImageDraw.Draw(m).text((4, 4), os.path.basename(f)[4:-4], fill=(255, 255, 0))
    S.paste(m, (i % cols * w, i // cols * h))
S.save(out, quality=88)
