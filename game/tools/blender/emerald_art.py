# Copyright (c) 2026 Bida Sim fork authors.
#
# emerald_art.py — what the screens and panels of the Emerald Arena show, all drawn here:
# python tools/blender/emerald_art.py  ->  assets/emerald/art.webp
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from studio_art import S, font, round_ball, save, slanted

W = 2048
WHITE, MINT, GREEN = (240, 250, 246), (120, 240, 196), (16, 168, 116)
PANEL, FAINT = (78, 72, 63), (150, 142, 128)      # the ground of the lower panels, their letters


def ground(w, h, slants):
    """Near black going green at the ends, with leaning blades of light at `slants` (x, width, strength)."""
    u = np.abs(np.linspace(-1, 1, w * S))[None, :, None]
    v = np.linspace(0, 1, h * S)[:, None, None]
    px = np.array([7, 15, 15]) + np.array([6, 62, 46]) * u ** 3 * (1 - 0.5 * v)
    im = Image.fromarray(np.uint8(np.broadcast_to(px, (h * S, w * S, 3))))
    for x, wide, k in slants:
        m = Image.new("L", im.size)
        lean = h * 0.55
        ImageDraw.Draw(m).polygon([(q * S, y * S) for q, y in ((x, h), (x + wide, h), (x + wide + lean, 0), (x + lean, 0))], fill=255)
        fall = np.asarray(m).astype(np.float32) * np.linspace(1.0, 0.35, h * S)[:, None] * k
        im.paste(GREEN, (0, 0), Image.fromarray(np.uint8(fall)))
    return im


def glowing(im, draw, soft=9, k=0.75):
    """What `draw` paints, with its own light round it."""
    top = Image.new("RGB", im.size)
    draw(top)
    halo = ImageChops.multiply(top.filter(ImageFilter.GaussianBlur(soft * S)), Image.new("RGB", im.size, tuple(int(c * k) for c in (90, 255, 190))))
    im = ImageChops.add(im, halo)
    return ImageChops.lighter(im, top)


def name(im, cx, cy, k):
    """The sign of the hall: a cut stone, and its name."""
    def draw(t):
        d = ImageDraw.Draw(t)
        x, y, a = (cx - 232 * k) * S, cy * S, 62 * k * S
        out = [(x - a * 0.62, y - a), (x + a * 0.62, y - a), (x + a, y - a * 0.62), (x + a, y + a * 0.62), (x + a * 0.62, y + a), (x - a * 0.62, y + a), (x - a, y + a * 0.62), (x - a, y - a * 0.62)]
        inner = [(x + (p - x) * 0.55, y + (q - y) * 0.55) for p, q in out]
        w = max(2, int(6 * k * S))
        for ring in (out, inner):
            d.line(ring + ring[:2], fill=MINT, width=w, joint="curve")
        for p, q in zip(out, inner):
            d.line([p, q], fill=MINT, width=max(1, w // 2))
        slanted(t, "EMERALD", cx + 84 * k, cy - 22 * k, 112 * k, WHITE, 0.12)
        d.text(((cx + 84 * k) * S, (cy + 52 * k) * S), "A  R  E  N  A", font=font(38 * k), fill=MINT, anchor="mm")
    return glowing(im, draw)


def screen(kind):
    w, h = W, 300
    if kind == 0:                                 # behind the table
        im = ground(w, h, [(230, 150, 0.9), (410, 34, 0.7), (1440, 34, 0.7), (1505, 150, 0.9)])
        im = name(im, w / 2, h / 2, 1.42)
        for x in (110, w - 110):
            round_ball(im, x, h / 2, 62, 9 if x < 1000 else 8)
    elif kind == 1:
        im = ground(w, h, [(-60, 120, 0.8), (930, 170, 0.9), (1130, 30, 0.7), (1890, 150, 0.8)])
        im = name(im, 490, h / 2, 1.25)
        im = glowing(im, lambda t: slanted(t, "POOL CHAMPIONSHIP", 1560, h / 2, 96, WHITE, 0.12, width=600), 7, 0.6)
    else:
        im = ground(w, h, [(60, 130, 0.9), (220, 26, 0.7), (1740, 26, 0.7), (1800, 130, 0.9)])
        for i in range(9):
            round_ball(im, w / 2 + (i - 4) * 144, h / 2, 52, i + 1)
    return im.resize((w, h), Image.LANCZOS)


def ledge(im):
    """The satin shelf under a screen gives it back: blurred, upside down, gone towards its edge."""
    w, h = im.width, 100
    im = im.transpose(Image.FLIP_TOP_BOTTOM).resize((w, h)).filter(ImageFilter.GaussianBlur(16))
    k = np.linspace(1.0, 0.25, h)[:, None, None]
    return Image.fromarray(np.uint8(np.clip(np.asarray(im).astype(np.float32) * k * 0.8 + np.array([20, 21, 20]), 0, 255)))


def panel(kind):
    w, h = W, 200
    im = Image.new("RGB", (w * S, h * S), PANEL)
    d = ImageDraw.Draw(im)
    texts = (("NINE BALL", "TEN BALL", "EIGHT BALL"), ("EMERALD ARENA", "LIVE", "POOL CHAMPIONSHIP"))[kind]
    for i, t in enumerate(texts):
        x = w * (i + 0.5) / 3
        d.text((x * S, h / 2 * S), t, font=font(62), fill=FAINT, anchor="mm")
        if i:
            c = (w * i / 3 * S, h / 2 * S)
            d.regular_polygon((*c, 15 * S), 8, fill=(34, 150, 108))
    d.rectangle([0, 0, w * S, 4 * S], fill=(112, 104, 92))
    return im.resize((w, h), Image.LANCZOS)


def monitor():
    w, h = 640, 400
    im = Image.new("RGB", (w * S, h * S), (214, 224, 219))
    d = ImageDraw.Draw(im)
    for x, wide, c in ((-120, 170, GREEN), (90, 26, (150, 206, 184)), (520, 26, (150, 206, 184)), (590, 200, GREEN)):
        d.polygon([(q * S, y * S) for q, y in ((x - 90, h), (x + wide - 90, h), (x + wide + 90, 0), (x + 90, 0))], fill=c)
    slanted(im, "EMERALD", w / 2, 180, 96, (16, 40, 34), 0.12)
    d.text((w / 2 * S, 250 * S), "A  R  E  N  A", font=font(36), fill=(14, 120, 84), anchor="mm")
    return im.resize((w, h), Image.LANCZOS)


def counter():
    """The outside of the desks, by the way in."""
    w, h = 1100, 400
    im = name(Image.new("RGB", (w * S, h * S), (15, 16, 16)), w / 2, h / 2, 1.2)
    return Image.eval(im, lambda c: int(c * 0.55) + 6).resize((w, h), Image.LANCZOS)


if __name__ == "__main__":
    atlas = Image.new("RGB", (2048, 2048), (12, 14, 14))
    for k in range(3):
        s = screen(k)
        atlas.paste(s, (0, 300 * k))
        atlas.paste(ledge(s), (0, 900 + 100 * k))
    for k in range(2):
        atlas.paste(panel(k), (0, 1200 + 200 * k))
    atlas.paste(monitor(), (180, 1620))
    atlas.paste(counter(), (900, 1620))
    atlas.paste((255, 255, 255), (0, 1845, 160, 2048))        # hall_kit.py WHITE_UV
    save(atlas, "emerald")
