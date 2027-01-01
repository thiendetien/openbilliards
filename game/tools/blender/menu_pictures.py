# Copyright (c) 2026 Bida Sim fork authors.
#
# menu_pictures.py — the grounds of the menu: photographs of our own tables and halls, out of focus
# the way a lens does it (every light becomes a disc), in two colours that meet, and neither dark
# nor bright: the tiles have to stand out from them, and white words have to be read on them.
# The sharp ones for the tiles are written as well.
#   python tools/blender/menu_pictures.py <folder of photographs (menu_photos.py)> assets/menu
import sys

import numpy as np
from PIL import Image

FROM, TO = sys.argv[1:3]
W, H = 800, 600
TEAL, BLUE, GREEN, PLUM = (0.16, 1.00, 1.02), (0.20, 0.66, 1.70), (0.16, 1.15, 0.66), (0.95, 0.36, 1.10)
AMBER, RED, GOLD = (2.00, 0.84, 0.26), (2.00, 0.36, 0.24), (1.75, 1.00, 0.26)
# name: (photograph, radius of the blur, how bright on average, the light from above on the left, and from below)
PICTURES = {
    "play": ("practice", 34, 0.165, TEAL, AMBER), "versus": ("versus", 32, 0.160, BLUE, AMBER), "online": ("online", 32, 0.155, GREEN, GOLD),
    "cups": ("cup", 32, 0.135, RED, GOLD), "shop": ("shop", 30, 0.160, TEAL, GOLD), "stats": ("two", 34, 0.155, PLUM, AMBER),
    "settings": ("hall_club", 30, 0.150, BLUE, TEAL),
}


def rich(im, mean):
    """A tile's photograph, as bright as the others, with more colour and depth."""
    a = (np.asarray(im.convert("RGB")) / 255.0) ** 2.2
    a = a * np.clip(mean / a.mean(), 1.0, 2.6)
    a = a * (1 + a / 1.6) / (1 + a)                      # (lamps and white balls keep their shape)
    grey = a.mean(-1, keepdims=True)
    a = np.clip(grey + (a - grey) * 1.28, 0, 1) ** (1 / 2.2)
    a = a + 0.10 * (a - 0.42) * (1 - a) * a * 4
    return Image.fromarray(np.uint8(np.clip(a, 0, 1) * 255))


for name, (photo, radius, mean, above, below) in PICTURES.items():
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
    yy, xx = np.mgrid[:H, :W] / np.array([H, W]).reshape(2, 1, 1)
    t = 1 / (1 + np.exp(-6.0 * (yy * 0.85 - xx * 0.45 - 0.20)))[..., None]
    a = (a + a.mean() * 0.45) * (np.array(above) * (1 - t) + np.array(below) * t)
    a *= 1 - 0.45 * (xx * (1 - yy))[..., None]           # away from the light
    a *= mean / a.mean()
    a = a / (1 + a * 1.0)                                # nothing behind the words gets bright
    out = np.clip(a, 0, 1) ** (1 / 2.2) * 255
    Image.fromarray(np.uint8(out + np.random.default_rng(1).random(out.shape))).save(f"{TO}/back_{name}.webp", quality=88, method=6)

for name, photo in {"versus": "versus", "online": "online", "cup": "cup", "hotseat": "two", "free": "practice", "shop": "shop"}.items():
    rich(Image.open(f"{FROM}/{photo}.png"), 0.20).save(f"{TO}/{name}.webp", quality=88, method=6)
