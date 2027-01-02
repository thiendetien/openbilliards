# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_pictures.py — the tiles of the first page and of the practice page: photographs of our own tables and halls
# (menu_photos.py), each with a cloth of its own. What is behind the page: menu_grounds.py.
#   python tools/blender/menu_pictures.py <folder of photographs> assets
import sys

import numpy as np
from PIL import Image

FROM, TO = sys.argv[1:3]


def rich(im, mean):
    """A tile's photograph with more depth, darker towards its edges; `mean`: no darker than that on the whole."""
    a = (np.asarray(im.convert("RGB")) / 255.0) ** 2.2
    a = a * np.clip(mean / a.mean(), 1.0, 1.6)
    a = a * (1 + a / 1.6) / (1 + a)                      # (lamps and white balls keep their shape)
    grey = a.mean(-1, keepdims=True)
    a = np.clip(grey + (a - grey) * 1.12, 0, 1) ** (1 / 2.2)
    a = a + 0.10 * (a - 0.42) * (1 - a) * a * 4
    y, x = np.mgrid[-1:1:a.shape[0] * 1j, -1:1:a.shape[1] * 1j]
    a = a * (1 - 0.30 * np.clip(x * x * 0.7 + y * y * 0.7, 0, 1.3) ** 1.5)[..., None]
    return Image.fromarray(np.uint8(np.clip(a, 0, 1) * 255))


for name, photo in {"versus": "versus", "online": "online", "rank": "rank", "cup": "cup", "hotseat": "two", "free": "practice", "shop": "shop",
        "solo": "solo", "solo_ten": "solo_ten", "nine": "nine", "ten": "ten", "eight": "eight", "den": "den"}.items():
    rich(Image.open(f"{FROM}/{photo}.png"), 0.09).save(f"{TO}/menu/{name}.webp", quality=88, method=6)
for name in ("row", "ell", "zigzag", "ring"):
    rich(Image.open(f"{FROM}/{name}.png").resize((960, 675), Image.LANCZOS), 0.09).save(f"{TO}/drills/{name}.webp", quality=88, method=6)
