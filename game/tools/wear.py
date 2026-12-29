# Copyright (c) 2026 Bida Sim fork authors.
#
# wear.py — draws what play has left on the cloth and hands on the table:
#   python tools/wear.py [wear|touch]  -> assets/table/wear.png, assets/table/touch.png
#
# wear.png, the whole bed, head rail at the top: 0.5 is clean cloth, lighter is cloth
# rubbed pale (the break, balls landing, where the rack stands), darker is chalk dust.
# touch.png, a square that repeats: light is skin grease wiped about, and hairline
# scratches in the green channel.
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = Path(__file__).resolve().parent.parent / "assets/table"
HALF = np.array([0.635, 1.27])          # half the playing area [m]
PX = 1024 / 1.27                        # pixels to the metre
rng = np.random.default_rng(9)


def at(x, y):
    return (np.asarray(x) + HALF[0]) * PX, (np.asarray(y) + HALF[1]) * PX


def strokes(lines, blur):
    """Lines of (x0, y0, x1, y1, strength), each about as wide as `blur` [m]."""
    out = np.zeros((2048, 1024), np.float32)
    for x0, y0, x1, y1, s in lines:
        im = Image.new("L", (1024, 2048))
        ImageDraw.Draw(im).line([*map(float, at(x0, y0)), *map(float, at(x1, y1))], fill=255, width=2)
        out += np.asarray(im, np.float32) / 255 * s
    return gaussian_filter(out, blur * PX)


def dots(spots, grow=1.0):
    """Round marks of (x, y, radius, strength), soft at the edge."""
    out = np.zeros((2048, 1024), np.float32)
    for x, y, r, s in spots:
        cx, cy = at(x, y)
        r = r * PX * grow
        k = int(r * 3 + 3)
        ix, iy = int(cx), int(cy)
        xs = np.arange(max(ix - k, 0), min(ix + k + 1, 1024))
        ys = np.arange(max(iy - k, 0), min(iy + k + 1, 2048))
        if len(xs) and len(ys):
            d2 = (xs[None] - cx) ** 2 + (ys[:, None] - cy) ** 2
            out[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1] += s * np.exp(-d2 / (2 * (r * 0.6) ** 2))
    return out


def cloud(size, shape=(2048, 1024), wrap=False):
    n = gaussian_filter(rng.standard_normal(shape), size, mode="wrap" if wrap else "nearest")
    return (n / n.std()).astype(np.float32)


def wear():
    foot, head = HALF[1] / 2, -HALF[1] / 2
    pale = np.zeros((2048, 1024), np.float32)
    # the break: from the middle and from both sides of the box into the front ball
    way = []
    for _ in range(70):
        x = rng.choice([-0.19, 0.0, 0.19], p=[0.35, 0.2, 0.45]) + rng.normal(0, 0.035)
        way.append((x, head - abs(rng.normal(0, 0.035)), rng.normal(0, 0.006), foot - 0.05, rng.uniform(0.3, 1.0)))
    pale += 0.16 * strokes(way, 0.0014) + 0.17 * strokes(way, 0.012)
    # single balls rolling about, most of them towards a pocket
    way = []
    ends = [(sx * 0.62, sy * 1.25) for sx in (-1, 1) for sy in (-1, 1)] + [(-0.63, 0), (0.63, 0)]
    for _ in range(90):
        e = ends[rng.integers(6)]
        way.append((rng.uniform(-0.55, 0.55), rng.uniform(-1.15, 1.15), e[0], e[1], rng.uniform(0.2, 1.0)))
    pale += 0.16 * strokes(way, 0.0016)
    # where the cue ball is struck down on the cloth and lands again after a break
    marks = []
    for _ in range(80):
        x = rng.choice([-0.19, 0.0, 0.19], p=[0.35, 0.2, 0.45]) + rng.normal(0, 0.03)
        marks.append((x, head + rng.normal(-0.01, 0.045), rng.uniform(0.0011, 0.0020), rng.uniform(0.35, 1.0)))
    for _ in range(60):
        marks.append((rng.normal(0, 0.035), foot + rng.normal(-0.10, 0.05), rng.uniform(0.0011, 0.0020), rng.uniform(0.3, 0.9)))
    for _ in range(70):
        marks.append((rng.uniform(-0.6, 0.6), rng.uniform(-1.2, 1.2), rng.uniform(0.0012, 0.0022), rng.uniform(0.2, 0.7)))
    pale += dots(marks)
    # the rack: every ball has pressed its place, a pale patch round them
    places = []
    for front in (foot, foot - 0.099):
        for row, n in enumerate((1, 2, 3, 2, 1)):
            for k in range(n):
                places.append(((k - (n - 1) / 2) * 0.0572, front + row * 0.0495, 0.0042, 0.22))
    pale += dots(places) + dots([(0, foot + 0.05, 0.13, 0.30)])

    # chalk: under the bridge hand behind the string and along the rails, below the noses
    dust = np.zeros_like(pale)
    hand = [(rng.normal(0, 0.24), rng.uniform(-1.12, -0.72), rng.uniform(0.022, 0.05), rng.uniform(0.15, 0.6)) for _ in range(36)]
    for _ in range(46):
        side = rng.choice([-1, 1])
        hand.append((side * rng.uniform(0.40, 0.56), rng.uniform(-1.1, 1.1), rng.uniform(0.02, 0.045), rng.uniform(0.1, 0.45)))
    dust += 0.75 * dots(hand)
    yy, xx = np.mgrid[0:2048, 0:1024]
    x, y = (xx + 0.5) / PX - HALF[0], (yy + 0.5) / PX - HALF[1]
    edge = np.minimum(HALF[0] - np.abs(x), HALF[1] - np.abs(y))
    dust += 0.20 * np.exp(-((edge - 0.014) / 0.012) ** 2) + 0.14 * np.exp(-np.maximum(edge, 0) / 0.05)
    for ex, ey in ends:                                  # and where they all roll in
        dust += 0.30 * np.exp(-((x - ex) ** 2 + (y - ey) ** 2) / (2 * 0.055 ** 2))
    dust *= np.clip(0.85 + 0.25 * cloud(30) + 0.14 * cloud(5), 0, 1.6)
    dust += dots([(rng.uniform(-0.62, 0.62), rng.uniform(-1.25, 1.25), rng.uniform(0.0010, 0.0018), rng.uniform(0.25, 0.7)) for _ in range(160)])

    pale *= np.clip(0.9 + 0.22 * cloud(9), 0.3, 1.5)
    worn = pale - dust + 0.10 * cloud(70) + 0.05 * cloud(14)
    g = 0.5 + 0.5 * np.tanh(worn * 0.9)
    g += rng.uniform(-0.5, 0.5, g.shape) / 255          # no steps in the soft parts
    Image.fromarray(np.uint8(np.clip(g * 255 + 0.5, 0, 255)), "L").save(OUT / "wear.png")


def touch():
    n = 1024                                             # 0.6 m of rail
    grease = np.zeros((n, n), np.float32)
    smear = gaussian_filter(rng.standard_normal((n, n)), (1.6, 55), mode="wrap")   # threads of a cloth, drawn out
    smear = np.float32(smear / smear.std())
    fold = cloud(60, (n, n), True) * 9
    for _ in range(26):                                  # wiped with a cloth or a palm
        a, w = rng.uniform(0, np.pi), rng.uniform(18, 60)
        cx, cy, long = *rng.uniform(0, n, 2), rng.uniform(80, 240)
        yy, xx = np.mgrid[0:n, 0:n]
        dx, dy = (xx - cx + n / 2) % n - n / 2, (yy - cy + n / 2) % n - n / 2
        u, v = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
        streak = np.clip(0.6 + 0.4 * map_coordinates(smear, [v + fold + cx, u + cy], order=1, mode="wrap"), 0, 2)
        grease += rng.uniform(0.2, 0.6) * streak * np.exp(-(u / long) ** 4 - (v / w) ** 4)
    for _ in range(60):                                  # finger tips, ridges and all
        cx, cy, a = *rng.uniform(0, n, 2), rng.uniform(0, np.pi)
        yy, xx = np.mgrid[0:n, 0:n]
        dx, dy = (xx - cx + n / 2) % n - n / 2, (yy - cy + n / 2) % n - n / 2
        u, v = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
        d = np.hypot(u / 15, v / 11)
        ridge = 0.6 + 0.4 * np.sin(np.hypot(u - 3, v * 1.25) * 2.0)
        grease += rng.uniform(0.35, 0.9) * ridge * (1 - np.clip((d - 0.75) / 0.35, 0, 1))
    grease = np.clip(grease * (0.8 + 0.2 * cloud(6, (n, n), True)), 0, 1)
    big = Image.new("L", (n * 2, n * 2))
    d = ImageDraw.Draw(big)
    for _ in range(260):
        a = rng.normal(np.pi / 2, 0.5) if rng.random() < 0.6 else rng.uniform(0, np.pi)
        cx, cy, r = *rng.uniform(0, n * 2, 2), rng.exponential(60) + 12
        s = int(rng.uniform(40, 255))
        for ox in (-2 * n, 0, 2 * n):
            for oy in (-2 * n, 0, 2 * n):
                d.line([cx + ox - r * np.cos(a), cy + oy - r * np.sin(a), cx + ox + r * np.cos(a), cy + oy + r * np.sin(a)], fill=s, width=1)
    fine = np.asarray(big.resize((n, n), Image.BOX), np.float32) / 255
    rgb = np.stack([grease, np.clip(fine * 1.6, 0, 1), np.zeros_like(fine)], -1)
    Image.fromarray(np.uint8(rgb * 255 + 0.5)).save(OUT / "touch.png")


if __name__ == "__main__":
    for name in sys.argv[1:] or ["wear", "touch"]:
        {"wear": wear, "touch": touch}[name]()
