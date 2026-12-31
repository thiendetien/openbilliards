# Copyright (c) 2026 Bida Sim fork authors.
#
# studio_pack.py — turns the raw bakes of studio.py, theatre.py, hanoi.py, emerald.py or street.py into the pictures the game
# loads:  python tools/blender/studio_pack.py <folder of the .npy files> [studio|theatre|hanoi|emerald|street]
import os
import sys

import numpy as np
from PIL import Image

HALL = sys.argv[2] if len(sys.argv) > 2 else "studio"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", HALL)
# dark pictures are stored brighter, for the sake of their detail; studio.gd and the others take it back
LIFTS = {"street": (("floor", 3.4), ("room", 7.0), ("road", 9.0), ("fronts", 1.6))}
for name, lift in LIFTS.get(HALL, (("floor", {"hanoi": 1.7, "emerald": 3.0}.get(HALL, 6.0)), ("stands", 3.5), ("curtains", 1.6))):
    if not os.path.exists(os.path.join(sys.argv[1], name + ".npy")):
        continue
    c = np.clip(np.load(os.path.join(sys.argv[1], name + ".npy")).astype(np.float32) * lift, 0, 1)
    c = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)
    c = c * 255 + np.random.default_rng(1).uniform(0, 1, c.shape[:2])[..., None]      # hides the steps in the dark
    path = os.path.join(OUT, name + ".webp")
    Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).save(path, quality=95, method=6)
    print(name, os.path.getsize(path))
