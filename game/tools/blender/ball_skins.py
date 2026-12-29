# Copyright (c) 2026 Bida Sim fork authors.
#
# ball_skins.py — the paint of the nine balls, unrolled, for hanoi_scenes.py (Blender has
# no PIL of its own): python tools/blender/ball_skins.py <folder>
import os
import sys

from PIL import Image, ImageDraw, ImageFont

from studio_art import FONT

HUES = {1: (246, 186, 20), 2: (24, 74, 172), 3: (206, 24, 30), 4: (88, 40, 134), 5: (240, 104, 28), 6: (12, 108, 64), 7: (124, 28, 28), 8: (20, 20, 23), 9: (246, 186, 20)}
IVORY = (232, 226, 210)

for n in HUES:
    w, h = 2048, 1024
    im = Image.new("RGB", (w, h), IVORY if n == 9 else HUES[n])
    d = ImageDraw.Draw(im)
    if n == 9:
        d.rectangle([0, h * 0.30, w, h * 0.70], fill=HUES[9])
    for u in (0.25, 0.75):
        x, y, r = u * w, h / 2, 150
        d.ellipse([x - r, y - r, x + r, y + r], fill=IVORY)
        d.text((x, y), str(n), font=ImageFont.truetype(FONT, 210), fill=(14, 13, 14), anchor="mm")
    os.makedirs(sys.argv[1], exist_ok=True)
    im.save(os.path.join(sys.argv[1], "ball_%d.png" % n))
