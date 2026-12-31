# Copyright (c) 2026 Bida Sim fork authors.
#
# street_shops.py — the houses across the rainy street, from two pictures (assets/street/PICTURES.md).
#   python tools/blender/street_shops.py
#   -> assets/street/shops.webp, side by side: sqrt(light / BRIGHT), as film_hall.gdshader reads it
import os

import cv2
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "street")
BRIGHT = 1.5                       # as PHOTO in street.py and BRIGHT["shops"] in street.gd

s = np.concatenate([np.asarray(Image.open(os.path.join(HERE, "pictures", p + ".webp")).convert("RGB").resize((1536, 1024), Image.LANCZOS), np.float32) for p in ("street_restaurant", "street_houses")], 1) / 255
light = np.where(s <= 0.04045, s / 12.92, ((s + 0.055) / 1.055) ** 2.4)
# the restaurant's pavement is long: the rows from CUT on are left out, the ones on either side run into each other
CUT, GONE, MIX = 862, 92, 14
a = light[:, :1536]
t = np.linspace(0, 1, MIX, dtype=np.float32)[:, None, None]
short = np.concatenate([a[:CUT - MIX], a[CUT - MIX:CUT] * (1 - t) + a[CUT + GONE - MIX:CUT + GONE] * t, a[CUT + GONE:]])
light[:GONE, :1536] = 0            # (above it: nothing)
light[GONE:, :1536] = short
grey = light @ np.array([0.2126, 0.7152, 0.0722], np.float32)
light = np.maximum(grey[..., None] + (light - grey[..., None]) * 1.18, 0)       # the film takes colour away again
light *= (0.62 / (1.12 - np.minimum(grey, 1.0)))[..., None]             # lamps are brighter than paper can show
light[:, 1536:] *= 0.55              # the neighbours stay behind the restaurant
# one plays in front of it: out of focus, as behind a table that is in focus, and dim
BLUR, DIM = 23, 0.11
r = BLUR + 1
y, x = np.mgrid[-r:r + 1, -r:r + 1]
disc = np.clip(BLUR + 0.5 - np.hypot(x, y), 0, 1).astype(np.float32)
for half in (light[:, :1536], light[:, 1536:]):
    half[:] = cv2.filter2D(half.copy(), -1, disc / disc.sum(), borderType=cv2.BORDER_REPLICATE)
light = cv2.resize(light, (1536, 512), interpolation=cv2.INTER_AREA) * DIM
Image.fromarray(np.uint8(np.sqrt(np.clip(light / BRIGHT, 0, 1)) * 255 + 0.5)).save(os.path.join(OUT, "shops.webp"), quality=95, method=6)
