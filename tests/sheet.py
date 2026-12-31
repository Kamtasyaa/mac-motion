#!/usr/bin/env python3
"""contact sheet of filmed frames: tests/sheet.py NAME FIRST LAST X Y W H SCALE [cols] (region inside the film)"""
import sys, numpy as np
from PIL import Image, ImageDraw
n, a, b, x, y, w, h, s = sys.argv[1], *map(int, sys.argv[2:9]); cols = int(sys.argv[9]) if len(sys.argv) > 9 else 6
f = np.load(f"build/film/{n}.npy"); b = min(b, len(f) - 1)
rows = (b - a) // cols + 1
im = Image.new("RGB", (cols * (w * s + 4), rows * (h * s + 4)))
for k, i in enumerate(range(a, b + 1)):
    t = Image.fromarray(f[i][y:y+h, x:x+w]).resize((w * s, h * s), Image.NEAREST); ImageDraw.Draw(t).text((4, 2), str(i), fill=(255, 255, 0))
    im.paste(t, ((k % cols) * (w * s + 4), (k // cols) * (h * s + 4)))
im.save(f"build/film/{n}_sheet.png")
