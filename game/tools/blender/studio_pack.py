# Copyright (c) 2026 Bida Sim fork authors.
#
# studio_pack.py — turns the raw bakes of studio.py, theatre.py, hanoi.py, emerald.py, club.py or street.py into the pictures the game
# loads:  python tools/blender/studio_pack.py <folder of the .npy files> [studio|theatre|hanoi|emerald|club|street] [fine: what BAKE_FINE made, for assets/ultra/]
import os
import sys

import numpy as np
from PIL import Image

HALL = sys.argv[2] if len(sys.argv) > 2 else "studio"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", HALL)
# dark pictures are stored brighter, for the sake of their detail; studio.gd and the others take it back
FILM = {"street": {"floor": 0.30, "room": 0.70, "road": 0.12}, "hanoi": {"floor": 0.13, "stands": 0.065}, "emerald": {"floor": 0.09, "stands": 0.020}, "studio": {"floor": 0.10, "stands": 0.10, "curtains": 0.30}, "club": {"floor": 0.05}, "theatre": {"floor": 0.10, "stands": 0.10, "curtains": 0.30}}
if HALL in FILM:            # all the light there is, for film_hall.gdshader to develop: sqrt(light / the brightest), as BRIGHT in street.gd and the others
    for name, bright in FILM[HALL].items():
        if os.path.exists(os.path.join(sys.argv[1], name + ".npy")):
            c = np.sqrt(np.clip(np.load(os.path.join(sys.argv[1], name + ".npy")).astype(np.float32) / bright, 0, 1)) * 255
            c += np.random.default_rng(1).uniform(0, 1, c.shape[:2])[..., None]
            Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).save(os.path.join(OUT, "..", "ultra", "%s_%s.webp" % (HALL, name)) if len(sys.argv) > 3 else os.path.join(OUT, name + ".webp"), quality=95, method=6)
    sys.exit()
for name, lift in (("floor", 6.0), ("stands", 3.5), ("curtains", 1.6)):
    if not os.path.exists(os.path.join(sys.argv[1], name + ".npy")):
        continue
    c = np.clip(np.load(os.path.join(sys.argv[1], name + ".npy")).astype(np.float32) * lift, 0, 1)
    c = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)
    c = c * 255 + np.random.default_rng(1).uniform(0, 1, c.shape[:2])[..., None]      # hides the steps in the dark
    path = os.path.join(OUT, name + ".webp")
    Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).save(path, quality=95, method=6)
    print(name, os.path.getsize(path))
