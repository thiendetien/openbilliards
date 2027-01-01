# Copyright (c) 2027 Bida Sim fork authors.
#
# street_bar.py — the bar and the fridge at the back of the pool hall on the rainy street, from one
# picture (assets/street/PICTURES.md): made as dim as what stands behind a table should be.
#   python tools/blender/street_bar.py  ->  assets/street/bar.webp: sqrt(light / BRIGHT), as film_hall.gdshader reads it
import os

import cv2
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "street")
BRIGHT = 0.5                       # as BAR in street.py and BRIGHT["bar"] in street.gd
DIM, FRIDGE, COLOR, SOFT = 0.25, 0.60, 0.92, 1.8
DOOR = 1212                        # from here on it is the fridge [px]

s = np.asarray(Image.open(os.path.join(HERE, "pictures", "street_bar.webp")).convert("RGB"), np.float32) / 255
light = np.where(s <= 0.04045, s / 12.92, ((s + 0.055) / 1.055) ** 2.4)
grey = light @ np.array([0.2126, 0.7152, 0.0722], np.float32)
light = np.maximum(grey[..., None] + (light - grey[..., None]) * COLOR, 0)
light[:, DOOR:] *= FRIDGE
light = cv2.GaussianBlur(light, (0, 0), SOFT) * DIM
Image.fromarray(np.uint8(np.sqrt(np.clip(light / BRIGHT, 0, 1)) * 255 + 0.5)).save(os.path.join(OUT, "bar.webp"), quality=94, method=6)
