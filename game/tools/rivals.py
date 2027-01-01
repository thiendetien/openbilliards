# Copyright (c) 2026 Bida Sim fork authors.
#
# rivals.py — the people of the cups (scripts/rivals.gd): cream strokes on black become the same strokes on
# nothing, cut to the figure, and the head once more alone. python tools/rivals.py <folder with <name>/p.png>
# The drawings were made by an image model (Codex, 2027-01-02) from descriptions of invented people.
import os, sys
import numpy as np
from PIL import Image

INK = (232, 214, 178)
W, H = 800, 1200
# where the head is: middle and half its size, for a picture 360 x 540
HEADS = {
    "binh_gio": (205, 165, 78), "dung_cham": (168, 165, 84), "hai_dem": (165, 172, 78), "khoa_lang": (150, 165, 84), "long_xoay": (205, 195, 92),
    "minh_kinh": (185, 185, 84), "nam_day": (190, 155, 84), "phuc_bang": (210, 185, 76), "quan_cat": (172, 178, 80), "sau_phan": (180, 180, 78),
    "tam_tho": (160, 175, 90), "tri_tinh": (160, 180, 86), "tu_rau": (160, 168, 80), "ut_li": (198, 175, 80), "vinh_keo": (205, 172, 90),
}


def save(a, name):
    rgb = np.ones((*a.shape, 3)) * INK
    Image.fromarray(np.dstack([rgb, a * 255]).astype("uint8"), "RGBA").save(os.path.join(out, name + ".webp"), quality=86, method=6)


out = os.path.join(os.path.dirname(__file__), "..", "assets", "rivals")
os.makedirs(out, exist_ok=True)
for name, (x, y, r) in HEADS.items():
    im = Image.open(os.path.join(sys.argv[1], name, "p.png")).convert("L").resize((W, H), Image.LANCZOS)
    a = np.asarray(im).astype(float)
    dark = np.median(a[:40])
    a = np.clip((a - dark - 9) / (200 - dark), 0, 1)
    k = W / 360
    r *= 1.42          # with the hair, and some air
    head = Image.fromarray((a * 255).astype("uint8")).crop([round(v * k) for v in (x - r, y - r, x + r, y + r)]).resize((128, 128), Image.LANCZOS)
    u = np.linspace(-1, 1, 128)
    round_ = np.clip((1.0 - np.hypot(u[None], u[:, None])) * 20, 0, 1)
    save(np.asarray(head) / 255.0 * round_, name + "_head")
    on = a > 0.25
    rows, cols = np.flatnonzero(on.sum(1) > 3), np.flatnonzero(on.sum(0) > 3)
    a = a[max(rows[0] - 12, 0):rows[-1] + 12, max(cols[0] - 12, 0):cols[-1] + 12]
    save(a, name)
    print(name, a.shape[::-1])
