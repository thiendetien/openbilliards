# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_pictures.py — the grounds of the menu: photographs of our own tables and halls, out of focus
# the way a lens does it (every light becomes a disc), dark enough for white words.
# The sharp ones for the tiles are written as well.
#   python tools/blender/menu_pictures.py <folder of photographs (menu_photos.py)> assets/menu
import sys

import numpy as np
from PIL import Image

FROM, TO = sys.argv[1:3]
W, H = 800, 600
# name: (photograph, radius of the blur, how bright on average)
PICTURES = {
    "play": ("practice", 34, 0.053), "versus": ("versus", 32, 0.046), "online": ("online", 32, 0.046),
    "cups": ("cup", 32, 0.040), "shop": ("shop", 30, 0.040), "stats": ("two", 34, 0.046),
    "settings": ("hall_club", 30, 0.037),
}

for name, (photo, radius, mean) in PICTURES.items():
    im = Image.open(f"{FROM}/{photo}.png").convert("RGB")
    k = max(W / im.width, H / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = (im.width - W) // 2, (im.height - H) // 2
    a = (np.asarray(im.crop((x, y, x + W, y + H))) / 255.0) ** 2.2
    a = a * (1 + 9 * np.clip(a.max(-1, keepdims=True) - 0.55, 0, 1))      # lamps are far brighter than white
    pad = radius * 2
    a = np.pad(a, ((pad, pad), (pad, pad), (0, 0)), "edge")
    yy, xx = np.mgrid[:a.shape[0], :a.shape[1]]
    d = np.hypot(np.minimum(yy, a.shape[0] - yy), np.minimum(xx, a.shape[1] - xx))
    lens = np.clip(radius + 0.5 - d, 0, 1) * (0.8 + 0.2 * (d / radius) ** 4)
    f = np.fft.rfft2(lens / lens.sum())
    a = np.stack([np.fft.irfft2(np.fft.rfft2(a[..., c]) * f, a.shape[:2]) for c in range(3)], -1)[pad:-pad, pad:-pad]
    a = np.clip(a, 0, None)
    a *= mean / a.mean()
    a = a / (1 + a * 4.0)                                # nothing behind the words gets bright
    out = np.clip(a, 0, 1) ** (1 / 2.2) * 255
    Image.fromarray(np.uint8(out + np.random.default_rng(1).random(out.shape))).save(f"{TO}/back_{name}.webp", quality=88, method=6)

for name, photo in {"versus": "versus", "online": "online", "cup": "cup", "hotseat": "two", "free": "practice", "shop": "shop"}.items():
    Image.open(f"{FROM}/{photo}.png").convert("RGB").save(f"{TO}/{name}.webp", quality=88, method=6)
