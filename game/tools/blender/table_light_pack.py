# Copyright (c) 2026 Bida Sim fork authors.
#
# table_light_pack.py — the raw bakes of table_light.py as pictures for the game:
#   python tools/blender/table_light_pack.py <dir> arch       -> assets/table/light_arch_*.webp
import os
import sys

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "table")
FINE = len(sys.argv) > 3            # a third argument: for the Ultra level, assets/ultra/table_*.webp
RANGE = 1.6                        # lit.gdshaderinc: what 1 stands for
for group in ("cloth", "shell"):
    if not os.path.exists(os.path.join(sys.argv[1], "light_%s_%s.npy" % (sys.argv[2], group))):
        continue                   # the cloth of "arch" serves all tables
    c = np.load(os.path.join(sys.argv[1], "light_%s_%s.npy" % (sys.argv[2], group)))
    if group == "shell":           # small and dark: half the size will do, and takes the grain off
        n = c.shape[0] // 2
        c = c.reshape(n, 2, n, 2, 3).mean((1, 3))
    c = np.dstack([np.sqrt(np.clip(c[..., :2] / RANGE, 0, 1)), np.clip(c[..., 2], 0, 1)])
    c = c * 255 + np.random.default_rng(1).uniform(0, 1, c.shape[:2])[..., None]      # hides the steps
    path = os.path.join(OUT, "..", "ultra", "table_%s_%s.webp" % (sys.argv[2], group)) if FINE else os.path.join(OUT, "light_%s_%s.webp" % (sys.argv[2], group))
    Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).save(path, quality=96, method=6)
    print(group, os.path.getsize(path))
