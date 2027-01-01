# Copyright (c) 2026 Bida Sim fork authors.
#
# fibres.py — assets/table/fibres.webp: the short wool hairs lying on worsted cloth, seen
# from close by. 8 cm of cloth, repeats in both directions. For the Ultra level (cloth_ultra.gdshader).
#   python tools/fibres.py
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N, BIG = 1024, 2048
rng = np.random.default_rng(7)
img = Image.new("L", (BIG, BIG), 118)
d = ImageDraw.Draw(img)
for i in range(26000):
    x, y = rng.uniform(0, BIG, 2)
    a = rng.normal(0.35, 0.55) + (np.pi / 2 if rng.random() < 0.35 else 0)
    bend, long = rng.normal(0, 0.9), rng.uniform(25, 95)
    t = np.linspace(0, 1, 7)
    px = np.cumsum(np.cos(a + bend * t)) * long / 7
    py = np.cumsum(np.sin(a + bend * t)) * long / 7
    grey = int(np.clip(rng.normal(128, 38), 30, 245))
    for ox in (-BIG, 0, BIG):
        for oy in (-BIG, 0, BIG):
            qx, qy = px + x + ox, py + y + oy
            if qx.max() > 0 and qx.min() < BIG and qy.max() > 0 and qy.min() < BIG:
                d.line(list(zip(qx.tolist(), qy.tolist())), fill=grey, width=2)
img = img.resize((N, N), Image.LANCZOS)
a = np.asarray(img).astype(float)
a = np.clip((a - a.mean()) * 1.15 + 127.5, 0, 255).astype(np.uint8)
Image.fromarray(a).save("assets/table/fibres.webp", quality=88)
