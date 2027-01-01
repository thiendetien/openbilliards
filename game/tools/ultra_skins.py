# Copyright (c) 2026 Bida Sim fork authors.
#
# ultra_skins.py — what the Ultra level shows from close by, assets/ultra/. All repeat both ways.
#   fibres.webp   the short wool hairs lying on worsted cloth, 8 cm of it
#   wood.webp     oiled wood, 0.30 m across (x) by 1.20 m along (y); red: figure, green: how
#                 deep the pores are, blue: fine streaks
#   leather.webp  the pebbles of leather, 5 cm
#   python tools/ultra_skins.py
import numpy as np
from PIL import Image, ImageDraw

OUT = "assets/ultra/"
rng = np.random.default_rng(7)


def noise(w, h, fx, fy, octaves=4):
    """Smooth noise that repeats: `fx`, `fy` waves across the picture."""
    k = np.fft.fftfreq(w) * w
    j = np.fft.fftfreq(h) * h
    r = np.sqrt((k[None, :] / fx) ** 2 + (j[:, None] / fy) ** 2)
    f = np.fft.fft2(rng.normal(size=(h, w))) / (1 + r ** 2.4) * (r < 2 ** octaves)
    a = np.real(np.fft.ifft2(f))
    return (a - a.mean()) / a.std()


def grey(a):
    return np.clip(a * 255, 0, 255).astype(np.uint8)


def fibres():
    big = 2048
    img = Image.new("L", (big, big), 118)
    d = ImageDraw.Draw(img)
    for i in range(26000):
        x, y = rng.uniform(0, big, 2)
        a = rng.normal(0.35, 0.55) + (np.pi / 2 if rng.random() < 0.35 else 0)
        bend, long = rng.normal(0, 0.9), rng.uniform(25, 95)
        t = np.linspace(0, 1, 7)
        px = np.cumsum(np.cos(a + bend * t)) * long / 7
        py = np.cumsum(np.sin(a + bend * t)) * long / 7
        shade = int(np.clip(rng.normal(128, 38), 30, 245))
        for ox in (-big, 0, big):
            for oy in (-big, 0, big):
                qx, qy = px + x + ox, py + y + oy
                if qx.max() > 0 and qx.min() < big and qy.max() > 0 and qy.min() < big:
                    d.line(list(zip(qx.tolist(), qy.tolist())), fill=shade, width=2)
    a = np.asarray(img.resize((1024, 1024), Image.LANCZOS)).astype(float)
    Image.fromarray(grey((a - a.mean()) * 1.15 / 255 + 0.5)).save(OUT + "fibres.webp", quality=88)


def wood():
    w, h = 1024, 2048
    x = np.arange(w)[None, :] / w
    bow = noise(w, h, 2, 1.2, 2) * 0.060 + noise(w, h, 5, 2, 3) * 0.010
    rings = 0
    for waves, much in ((9, 0.55), (23, 0.28), (41, 0.17)):        # whole numbers: it repeats
        s = 0.5 + 0.5 * np.sin(2 * np.pi * waves * (x + bow) + waves)
        rings = rings + much * s ** 1.6
    figure = np.clip(0.15 + 0.75 * rings + 0.07 * noise(w, h, 3, 2, 3), 0, 1)
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    for i in range(15000):
        px, py = rng.uniform(0, w), rng.uniform(0, h)
        if rng.random() > 0.25 + 0.75 * (1 - figure[int(py), int(px)]):
            continue
        long, lean = rng.uniform(8, 46), rng.normal(0, 1.2)
        for oy in (-h, 0, h):
            for ox in (-w, 0, w):
                d.line((px + ox, py + oy, px + lean + ox, py + long + oy), fill=int(rng.uniform(90, 255)), width=int(rng.integers(1, 3)))
    pores = np.asarray(img).astype(float) / 255
    streak = np.clip(0.5 + 0.20 * noise(w, h, 90, 2, 3), 0, 1)
    Image.fromarray(np.dstack([grey(figure), grey(pores), grey(streak)])).save(OUT + "wood.webp", quality=90)


def leather():
    n, cells = 1024, 46
    gy, gx = np.mgrid[0:cells, 0:cells]
    px = (gx + rng.uniform(0.05, 0.95, gx.shape)) / cells
    py = (gy + rng.uniform(0.05, 0.95, gy.shape)) / cells
    wob = noise(n, n, 20, 20, 3) * 0.0022
    yy, xx = np.mgrid[0:n, 0:n] / n
    xx, yy = xx + wob, yy + np.roll(wob, 300, 0)
    cx, cy = np.floor(xx * cells).astype(int), np.floor(yy * cells).astype(int)
    one = np.full((n, n), 9.0)
    two = np.full((n, n), 9.0)
    for a in range(-2, 3):
        for b in range(-2, 3):
            i, j = (cx + a) % cells, (cy + b) % cells
            dx, dy = xx - px[j, i], yy - py[j, i]
            dd = np.hypot(dx - np.round(dx), dy - np.round(dy)) * cells
            two = np.where(dd < one, one, np.minimum(two, dd))
            one = np.minimum(one, dd)
    high = np.clip((two - one) * 1.9, 0, 1) ** 0.5
    Image.fromarray(grey(high * (0.88 + 0.06 * noise(n, n, 60, 60, 3)))).save(OUT + "leather.webp", quality=90)


fibres()
wood()
leather()
