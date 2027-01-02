# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_pictures.py — the tiles of the first page: photographs of our own tables and halls
# (menu_photos.py), all as bright as each other. What is behind the page: menu_grounds.py.
#   python tools/blender/menu_pictures.py <folder of photographs> assets/menu
import sys

import numpy as np
from PIL import Image

FROM, TO = sys.argv[1:3]


def rich(im, mean):
    """A tile's photograph, as bright as the others, with more colour and depth."""
    a = (np.asarray(im.convert("RGB")) / 255.0) ** 2.2
    a = a * np.clip(mean / a.mean(), 1.0, 2.6)
    a = a * (1 + a / 1.6) / (1 + a)                      # (lamps and white balls keep their shape)
    grey = a.mean(-1, keepdims=True)
    a = np.clip(grey + (a - grey) * 1.28, 0, 1) ** (1 / 2.2)
    a = a + 0.10 * (a - 0.42) * (1 - a) * a * 4
    return Image.fromarray(np.uint8(np.clip(a, 0, 1) * 255))


# the arena is nearly black round its table: as bright as the others on the whole, its cloth would be white
MEAN = {"online": 0.085}

for name, photo in {"versus": "versus", "online": "online", "rank": "rank", "cup": "cup", "hotseat": "two", "free": "practice", "shop": "shop"}.items():
    rich(Image.open(f"{FROM}/{photo}.png"), MEAN.get(name, 0.20)).save(f"{TO}/{name}.webp", quality=88, method=6)
