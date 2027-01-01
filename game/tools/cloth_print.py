# Copyright (c) 2026 Bida Sim fork authors.
#
# cloth_print.py — assets/table/print.webp: our name as it is printed on the cushions
# (cloth.gdshaderinc). Never the name of a real cloth.   python tools/cloth_print.py
from PIL import Image, ImageDraw, ImageFont

WORDS, W, H, BIG = "BIDA SIM", 1024, 128, 4
font = ImageFont.truetype("assets/fonts/BarlowCondensed-SemiBold.ttf", 124 * BIG)
img = Image.new("L", (W * BIG, H * BIG), 0)
d = ImageDraw.Draw(img)
gap = 13 * BIG
wide = sum(d.textlength(c, font=font) + gap for c in WORDS) - gap
x = (W * BIG - wide) / 2
for c in WORDS:
    d.text((x, H * BIG / 2), c, font=font, fill=255, anchor="lm")
    x += d.textlength(c, font=font) + gap
img.resize((W, H), Image.LANCZOS).save("assets/table/print.webp", lossless=True)
