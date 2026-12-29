# Copyright (c) 2026 Bida Sim fork authors.
#
# theatre_art.py — the printed things in the red theatre: walnut panels with brass inlay
# and gilt letters, and the screen. python tools/blender/theatre_art.py → assets/theatre/art.webp
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

from studio_art import S, lozenge, round_ball, save, sheet, slanted

GILT, CREAM = (214, 164, 84), (236, 226, 206)
rng = np.random.default_rng(6)


def walnut(w, h):
    """Dark walnut, the grain along the panel."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    warp = gaussian_filter(rng.standard_normal((h, w)), (26, 150), mode="wrap")
    warp /= warp.std()
    ring = 0.5 + 0.5 * np.sin(y / 13.0 + warp * 3.0)
    fine = gaussian_filter(rng.standard_normal((h, w)), (0.8, 22), mode="wrap")
    fine /= fine.std()
    k = np.clip(0.42 + 0.34 * ring + 0.13 * fine, 0, 1)[..., None]
    return np.array([58, 30, 17]) * (1 - k) + np.array([128, 74, 42]) * k


def panel(kind):
    w, h = 1024, 560
    px = walnut(w, h)
    y, x = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y)).astype(np.float32)
    # a raised field in a moulded frame, lit from the lamp under the cap
    down = np.where(np.minimum(y, h - 1 - y) < np.minimum(x, w - 1 - x), np.where(y < h / 2, 1.0, -1.0), 0.0)
    for at, wide, deep in ((58, 14, 0.55), (84, 8, -0.4)):
        slope = np.exp(-((edge - at) / wide) ** 4)
        px = px * (1 - slope[..., None] * deep * down[..., None] * 0.8) * (1 - 0.18 * slope[..., None])
    px *= (1 - 0.65 * np.exp(-(edge / 6.0) ** 2))[..., None]              # the joint to the next one
    im = Image.fromarray(np.uint8(np.clip(px, 0, 255))).resize((w * S, h * S), Image.BICUBIC)
    d = ImageDraw.Draw(im)
    d.rectangle([108 * S, 108 * S, (w - 108) * S, (h - 108) * S], outline=GILT, width=3 * S)
    if kind == 0:
        slanted(im, "POOL CHAMPIONSHIP", w / 2, h / 2, 176, GILT, 0.0, width=690)
    elif kind == 1:
        for i in range(5):
            k = abs(i - 2)
            lozenge(d, w / 2 + (i - 2) * 128, h / 2, 21 - k * 3, 62 - k * 10, GILT)
    else:
        round_ball(im, w / 2, h / 2, 112, 9)
        for e in (-1, 1):
            lozenge(d, w / 2 + e * 230, h / 2, 17, 48, GILT)
            d.line([((w / 2 + e * 150) * S, h / 2 * S), ((w / 2 + e * 195) * S, h / 2 * S)], fill=GILT, width=3 * S)
    return im.resize((w, h), Image.LANCZOS)


def screen():
    w, h = 1280, 720
    im, _ = sheet(w, h, (74, 10, 14), (16, 3, 5))
    glow = Image.new("L", im.size)
    ImageDraw.Draw(glow).ellipse([60 * S, 80 * S, 680 * S, 700 * S], fill=170)
    im = ImageChops.add(im, Image.composite(Image.new("RGB", im.size, (170, 60, 26)), Image.new("RGB", im.size), glow.filter(ImageFilter.GaussianBlur(110 * S))))
    round_ball(im, 360, 368, 220, 9)
    slanted(im, "POOL", 900, 246, 224, CREAM, 0.0)
    slanted(im, "CHAMPIONSHIP", 900, 444, 150, GILT, 0.0, width=520)
    d = ImageDraw.Draw(im)
    d.rectangle([720 * S, 554 * S, 1080 * S, 557 * S], fill=GILT)
    slanted(im, "VELVET THEATRE", 900, 604, 54, CREAM, 0.0)
    d.rectangle([22 * S, 22 * S, (w - 22) * S, (h - 22) * S], outline=GILT, width=3 * S)
    return im.resize((w, h), Image.LANCZOS)


if __name__ == "__main__":
    atlas = Image.new("RGB", (2048, 2048), (12, 8, 7))
    for k in range(3):
        atlas.paste(panel(k), ((k % 2) * 1024, (k // 2) * 560))
    atlas.paste(screen(), (0, 1120))
    atlas.paste((255, 255, 255), (0, 1845, 160, 2048))        # hall_kit.py WHITE_UV
    save(atlas, "theatre")
