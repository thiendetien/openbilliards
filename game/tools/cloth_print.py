# Copyright (c) 2026 Bida Sim fork authors.
#
# cloth_print.py — assets/table/print.webp: the name of each hall as it is printed on the cushions
# of its table (cloth.gdshaderinc). Never the name of a real cloth.   python tools/cloth_print.py
# One line each, in the order of ClothPicker.HALLS.
from PIL import Image, ImageDraw, ImageFont

LINES = ["THE STUDIO", "RAINY STREET", "HANOI", "EMERALD ARENA", "VELVET THEATRE", "NINE BALL CLUB"]
W, H, BIG = 1024, 128, 4
font = ImageFont.truetype("assets/fonts/BarlowCondensed-SemiBold.ttf", 124 * BIG)
img = Image.new("L", (W * BIG, H * BIG * len(LINES)), 0)
d = ImageDraw.Draw(img)
gap = 13 * BIG
for i, words in enumerate(LINES):
    wide = sum(d.textlength(c, font=font) + gap for c in words) - gap
    assert wide < W * BIG * 0.98, (words, wide / BIG)
    x = (W * BIG - wide) / 2
    for c in words:
        d.text((x, H * BIG * (i + 0.5)), c, font=font, fill=255, anchor="lm")
        x += d.textlength(c, font=font) + gap
img.resize((W, H * len(LINES)), Image.LANCZOS).save("assets/table/print.webp", lossless=True)
