# Copyright (c) 2026 Bida Sim fork authors.
#
# studio_pack.py — turns the raw bakes of studio.py into the pictures the game loads:
#   python tools/blender/studio_pack.py <folder of the .npy files>
import os
import sys

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "studio")
# dark pictures are stored brighter, for the sake of their detail; studio.gd takes it back
for name, lift in (("floor", 6.0), ("stands", 3.5), ("curtains", 1.6)):
    c = np.clip(np.load(os.path.join(sys.argv[1], name + ".npy")).astype(np.float32) * lift, 0, 1)
    c = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)
    c = c * 255 + np.random.default_rng(1).uniform(0, 1, c.shape[:2])[..., None]      # hides the steps in the dark
    path = os.path.join(OUT, name + ".webp")
    Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).save(path, quality=95, method=6)
    print(name, os.path.getsize(path))
