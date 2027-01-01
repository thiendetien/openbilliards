# Copyright (c) 2027 Bida Sim fork authors.
#
# menu_grounds.py — the grounds of the menu: what a lens makes of a pool hall when it looks at
# something much nearer. Painted, not photographed: light from the upper left in teal, slate on
# the right, warm wood below; large soft shapes of cues, rails and balls; discs of light, and a
# little of the rainbow that a lens throws into its corners. The same light on every page, other
# things in it.
#   python tools/blender/menu_grounds.py assets/menu
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter
from scipy.signal import fftconvolve

TO = sys.argv[1]
W, H = 1200, 900
yy, xx = np.mgrid[:H, :W]
u, v = xx / W, yy / H
lin = lambda c: (np.asarray(c, float) / 255.0) ** 2.2

# where, and what colour the light has there
FIELD = [
    (.04, .10, 100, 158, 156), (.20, .20, 88, 158, 140), (.33, .06, 50, 106, 108), (.40, .28, 74, 118, 112), (.56, .10, 42, 62, 74), (.78, .08, 52, 64, 76), (.96, .16, 52, 58, 74),
    (.02, .48, 160, 142, 110), (.20, .50, 128, 118, 100), (.50, .50, 104, 88, 86), (.76, .46, 66, 72, 78), (.97, .50, 46, 50, 64),
    (.03, .84, 152, 126, 90), (.20, .92, 152, 104, 62), (.38, .78, 76, 56, 54), (.52, .96, 108, 80, 62), (.66, .88, 84, 82, 76), (.82, .84, 40, 54, 64), (.97, .92, 82, 70, 74),
]


def disc(r, rim=0.0):
    d = np.hypot(*np.mgrid[-r:r + 1, -r:r + 1])
    k = np.clip(r + 0.5 - d, 0, 1) * (1 - rim + rim * (d / r) ** 5)
    return k / k.sum()


def blur(a, r):
    pad = r * 2
    b = np.pad(a, ((pad, pad), (pad, pad)) + ((0, 0),) * (a.ndim - 2), "edge")
    k = disc(r)
    b = fftconvolve(b, k[..., None] if a.ndim == 3 else k, "same", axes=(0, 1))
    return np.clip(b[pad:-pad, pad:-pad], 0, None)


def stroke(a, p, q, wide, color, how=0.8):
    """A cue or a rail: a broad line from p to q (shares of the picture), `wide` at both ends."""
    p, q = np.array(p) * (W, H), np.array(q) * (W, H)
    d = (q - p) / np.hypot(*(q - p))
    n = np.array([-d[1], d[0]])
    m = Image.new("L", (W, H))
    ImageDraw.Draw(m).polygon([tuple(x) for x in (p + n * wide[0], q + n * wide[1], q - n * wide[1], p - n * wide[0])], fill=255)
    m = np.asarray(m)[..., None] / 255.0 * how
    return a * (1 - m) + lin(color) * m


def ball(a, x, y, r, color, how=0.9):
    """Lit from the upper left, with its lamp in it."""
    dx, dy = (xx - x * W) / r, (yy - y * H) / r
    d = np.hypot(dx, dy)
    m = np.clip((1 - d) * r / 2, 0, 1)[..., None] * how
    shade = np.clip(0.95 - 0.55 * (dx * 0.5 + dy * 0.8), 0.25, 1.6)[..., None]
    lamp = np.exp(-((dx + 0.35) ** 2 + (dy + 0.45) ** 2) / 0.05)[..., None] * 0.5
    return a * (1 - m) + (lin(color) * shade + lamp) * m


CREAM, YELLOW, RED, BLUE, GREEN, WOOD, DARK, PALE, GOLD = (214, 208, 190), (232, 160, 50), (190, 54, 44), (48, 84, 170), (40, 130, 92), (150, 96, 56), (44, 36, 40), (168, 164, 164), (226, 176, 84)
# what stands in the light: cues and rails as (from, to, half width at both ends, colour, how much), balls as (x, y, radius, colour)
PAGES = {
    "play": ([((.10, .66), (.86, 1.10), (34, 54), DARK, .75), ((.16, .63), (.95, 1.06), (12, 26), PALE, .75)],
             [(.56, .78, 84, CREAM), (.06, .66, 60, YELLOW), (.90, .74, 54, RED)]),
    "versus": ([((-.05, .78), (.70, 1.06), (46, 70), DARK, .7), ((.98, .60), (.36, 1.04), (12, 24), (196, 176, 146), .8)], [(.30, .74, 78, CREAM), (.72, .30, 52, YELLOW), (.94, .84, 62, BLUE)]),
    "online": ([((.00, .70), (1.05, .88), (26, 54), DARK, .7), ((.00, .66), (1.05, .81), (12, 20), PALE, .7)], [(.12, .84, 72, RED), (.48, .72, 60, CREAM), (.84, .70, 50, YELLOW)]),
    "cups": ([((.60, 1.05), (.60, .58), (60, 24), GOLD, .75), ((-.05, .88), (1.05, .94), (30, 30), WOOD, .6)], [(.60, .54, 62, YELLOW), (.16, .78, 70, CREAM), (.90, .34, 40, GOLD)]),
    "shop": ([((-.02, .72), (.60, 1.08), (16, 30), WOOD, .8), ((.10, .62), (.76, 1.06), (16, 30), DARK, .8), ((.24, .56), (.92, 1.02), (16, 30), PALE, .6), ((.40, .50), (1.06, .96), (16, 30), (128, 54, 46), .75)], [(.90, .28, 46, CREAM)]),
    "stats": ([((-.05, .96), (.80, .66), (40, 24), DARK, .7), ((-.05, .90), (.80, .62), (14, 10), PALE, .7)], [(.34, .86, 76, YELLOW), (.52, .90, 76, RED), (.44, .72, 70, CREAM), (.93, .66, 50, GREEN)]),
    "settings": ([((.96, .52), (.20, 1.06), (20, 44), WOOD, .8), ((1.02, .58), (.28, 1.10), (14, 22), DARK, .8)], [(.14, .74, 64, BLUE), (.66, .88, 74, CREAM)]),
}


def rainbow(a, x, y, r, turn, wide, much):
    """A piece of a ring of colours, as from light that falls into the lens from the side."""
    dx, dy = xx - x * W, yy - y * H
    d = (np.hypot(dx, dy) - r) / wide
    way = np.cos(np.arctan2(dy, dx) - turn)
    part = np.clip((way - 0.55) / 0.45, 0, 1) ** 1.5
    for c, at in enumerate((0.8, 0.0, -0.8)):
        a[..., c] += much * part * np.exp(-(d - at) ** 2 / 0.5)


for number, (name, (lines, balls)) in enumerate(PAGES.items()):
    rng = np.random.default_rng(20 + number)
    a, whole = np.zeros((H, W, 3)), np.zeros((H, W, 1))
    sway = [gaussian_filter(rng.standard_normal((H // 8, W // 8)), 11) for _ in range(2)]     # no straight seams between the colours
    sway = [np.asarray(Image.fromarray(np.float32(s / s.std())).resize((W, H), Image.BICUBIC)) * 0.030 for s in sway]
    for x, y, *c in FIELD:
        w = np.exp(-(((u + sway[0] - x) * 1.15) ** 2 + (v + sway[1] - y) ** 2) / (2 * 0.085 ** 2))[..., None] + 1e-9
        a += lin(c) * w
        whole += w
    a /= whole
    leaves = gaussian_filter(rng.standard_normal((H // 4, W // 4)), 9)                         # light and shade
    a *= np.exp(0.17 * np.asarray(Image.fromarray(np.float32(leaves / leaves.std())).resize((W, H), Image.BICUBIC)))[..., None]
    for l in lines:
        a = stroke(a, *l)
    for b in balls:
        a = ball(a, *b, 0.62)
    a = blur(blur(a, 46), 16)                            # (only large soft shapes are left of it)
    # lamps far behind: discs, each as bright as what is there
    for _ in range(26):
        x, y = rng.uniform(0, 1), rng.uniform(0, 1)
        r = rng.uniform(26, 74)
        d = np.hypot(xx - x * W, yy - y * H) / r
        a *= 1 + (rng.uniform(0.05, 0.20) * np.clip((1 - d) * r / 7, 0, 1) * (0.7 + 0.3 * np.clip(d, 0, 1) ** 4))[..., None]
    rainbow(a, .20, .02, 150, 2.6, 15, .055)
    rainbow(a, .05, -.05, 260, 0.9, 20, .035)
    rainbow(a, .93, 1.02, 130, -1.9, 14, .050)
    rainbow(a, 1.02, .06, 170, 2.5, 18, .035)
    out = np.clip(a, 0, 1) ** (1 / 2.2) * 255
    Image.fromarray(np.uint8(np.clip(out + rng.random(out.shape), 0, 255))).save(f"{TO}/back_{name}.webp", quality=90, method=6)
