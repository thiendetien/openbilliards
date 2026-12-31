# Copyright (c) 2026 Bida Sim fork authors.
#
# film.py — lut.png and seen.npy of `street.py -- film <dir>` (or hanoi.py) as half floats for film.gd:
#   python tools/blender/film.py <dir>
import os
import sys

import cv2
import numpy as np

D, N, EXPOSURE = sys.argv[1], 48, 1.1            # exposure: main.gd
t = cv2.imread(os.path.join(D, "lut.png"), cv2.IMREAD_UNCHANGED)[::-1, :, 2::-1].astype(np.float64) / 65535
t = np.where(t <= 0.04045, t / 12.92, ((t + 0.055) / 1.055) ** 2.4)
# tonemap.gdshaderinc, inverse_aces
fit = lambda v: (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.432951) + 0.238081)
to_rrt = np.array([[0.59719, 0.35458, 0.04823], [0.07600, 0.90834, 0.01566], [0.02840, 0.13383, 0.83777]]) * 1.8
to_rgb = np.array([[1.60475, -0.53108, -0.07367], [-0.10208, 1.10813, -0.00605], [-0.00327, -0.07276, 1.07602]])
y = np.clip(t * fit(1.8 * 1.0) @ np.linalg.inv(to_rgb).T, 0, 0.97)
a, b, c = 1 - 0.983729 * y, 0.0245786 - 0.432951 * y, -0.000090537 - 0.238081 * y
x = (-b + np.sqrt(np.maximum(b * b - 4 * a * c, 0))) / (2 * a)
x = np.maximum(x @ np.linalg.inv(to_rrt).T, 0) / EXPOSURE
rgba = lambda p: np.concatenate([p, np.ones((*p.shape[:-1], 1))], -1).astype(np.float16)
print("grey 0.18 comes out as", x.reshape(N, N, N, 3)[int(round((np.log2(0.18) + 12) / 17 * 47))][int(round((np.log2(0.18) + 12) / 17 * 47)), int(round((np.log2(0.18) + 12) / 17 * 47))])
rgba(x).tofile(os.path.join(D, "lut.bin"))
s = np.load(os.path.join(D, "seen.npy"))
print("seen p50 p99 max", np.percentile(s, (50, 99, 100)))
rgba(np.minimum(s, 24.0)).tofile(os.path.join(D, "seen.bin"))
