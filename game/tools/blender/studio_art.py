# Copyright (c) 2026 Bida Sim fork authors.
#
# studio_art.py — the printed things in the studio hall (banners, screens, flags),
# all drawn here: python tools/blender/studio_art.py  →  assets/studio/art.webp
import os
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "%s", "art.webp")
FONT = os.path.join(HERE, "..", "..", "assets", "fonts", "BarlowCondensed-Bold.ttf")
S = 2                                                   # drawn this much larger, then shrunk
BALLS = ["f2b90f", "1c4fa8", "c8202a", "5b2a86", "e8671b", "0d6b45", "7a1f1e", "17171a", "f2b90f"]
WHITE, GOLD = (238, 240, 244), (226, 176, 74)


def save(atlas, hall):
    """`ART_TO`: a folder to put it in instead, for a look at it first."""
    path = os.path.join(os.environ["ART_TO"], hall + ".webp") if "ART_TO" in os.environ else OUT % hall
    os.makedirs(os.path.dirname(path), exist_ok=True)
    atlas.save(path, quality=92, method=6)
    print(path, os.path.getsize(path))


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def font(px):
    return ImageFont.truetype(FONT, int(px * S))


def sheet(w, h, top, bottom):
    im = Image.new("RGB", (w * S, h * S))
    d = ImageDraw.Draw(im)
    for y in range(h * S):
        k = y / (h * S)
        d.line([(0, y), (w * S, y)], fill=tuple(int(a + (b - a) * k) for a, b in zip(top, bottom)))
    return im, d


def slanted(im, text, cx, cy, px, fill, slant=0.16, width=None):
    f = font(px)
    l, t, r, b = f.getbbox(text)
    pad = int((b - t) * 0.4)
    m = Image.new("L", (r - l + pad * 2, b - t + pad * 2))
    ImageDraw.Draw(m).text((pad - l, pad - t), text, font=f, fill=255)
    m = m.transform(m.size, Image.AFFINE, (1, slant, -slant * m.height / 2, 0, 1, 0), Image.BICUBIC)
    if width and m.width > width * S:
        m = m.resize((int(width * S), int(m.height * width * S / m.width)), Image.LANCZOS)
    im.paste(fill, (int(cx * S - m.width / 2), int(cy * S - m.height / 2)), m)


def ball(im, cx, cy, r, n):
    d = ImageDraw.Draw(im)
    box = lambda q, dy=0: [(cx - q) * S, (cy - q + dy) * S, (cx + q) * S, (cy + q + dy) * S]
    if n == 9:
        d.ellipse(box(r), fill=WHITE)
        m = Image.new("L", im.size)
        ImageDraw.Draw(m).ellipse(box(r), fill=255)
        band = Image.new("L", im.size)
        ImageDraw.Draw(band).rectangle([(cx - r) * S, (cy - r * 0.6) * S, (cx + r) * S, (cy + r * 0.6) * S], fill=255)
        im.paste(rgb(BALLS[8]), (0, 0), Image.composite(band, Image.new("L", im.size), m))
    else:
        d.ellipse(box(r), fill=rgb(BALLS[n - 1]))
    d.ellipse(box(r * 0.50), fill=WHITE)
    d.text((cx * S, cy * S), str(n), font=font(r * 0.86), fill=(20, 20, 24), anchor="mm")


def round_ball(im, cx, cy, r, n):
    """The same ball, but round: shaded, with the light of two lamps on it."""
    q = int(r * S * 1.02)
    x, y = int(cx * S), int(cy * S)
    tile = Image.new("RGB", (2 * q, 2 * q))
    ball(tile, q / S, q / S, r, n)
    v, u = np.mgrid[-q:q, -q:q] / (r * S)
    d = np.sqrt(u * u + v * v)
    z = np.sqrt(np.clip(1 - d * d, 0, 1))
    light = 0.16 + 0.95 * np.clip(-0.42 * u - 0.55 * v + 0.72 * z, 0, 1)
    px = np.asarray(tile).astype(np.float32) * light[..., None]
    shine = np.exp(-(((u + 0.34) / 0.13) ** 2 + ((v + 0.48) / 0.07) ** 2) ** 2) + 0.55 * np.exp(-(((u - 0.02) / 0.12) ** 2 + ((v + 0.58) / 0.05) ** 2) ** 2)
    rim = 0.20 * np.clip((d - 0.80) / 0.2, 0, 1) * np.clip(u + 0.3 * v, 0, 1)
    k = np.clip(shine, 0, 1)[..., None] * 0.9
    px = px * (1 - k) + 250 * k + rim[..., None] * np.array([90, 140, 255])
    mask = Image.fromarray((np.clip((1 - d) * r * S + 0.5, 0, 1) * 255).astype(np.uint8))
    im.paste(Image.fromarray(np.clip(px, 0, 255).astype(np.uint8)), (x - q, y - q), mask)


def night(w, h, seed):
    """The ground of all the prints: deep blue going dark, a few shafts of light, dots that thin out."""
    im, _ = sheet(w, h, (15, 33, 84), (4, 9, 28))
    shafts = Image.new("L", im.size)
    d = ImageDraw.Draw(shafts)
    rnd = np.random.default_rng(seed)
    for _ in range(5):
        x, wide = rnd.uniform(-0.1, 1.0) * w, rnd.uniform(0.02, 0.11) * w
        d.polygon([(x * S, h * S), ((x + wide) * S, h * S), ((x + wide + h * 0.62) * S, 0), ((x + h * 0.62) * S, 0)], fill=int(rnd.uniform(26, 70)))
    im = ImageChops.add(im, Image.composite(Image.new("RGB", im.size, (34, 78, 190)), Image.new("RGB", im.size), shafts.filter(ImageFilter.GaussianBlur(3 * S))))
    d = ImageDraw.Draw(im)
    for i in range(0, w, 16):
        for j in range(0, h, 16):
            q = 3.4 * max(0.0, 1.0 - (i / w * 0.9 + (1 - j / h) * 0.9))
            if q > 0.5:
                d.ellipse([(i - q) * S, (j - q) * S, (i + q) * S, (j + q) * S], fill=(30, 64, 150))
    return im


def lozenge(d, x, y, a, b, fill):
    d.polygon([((x - a) * S, y * S), (x * S, (y - b) * S), ((x + a) * S, y * S), (x * S, (y + b) * S)], fill=fill)


def banner(kind):
    w, h = 1024, 480
    im = night(w, h, 3 + kind)
    if kind == 0:
        slanted(im, "POOL CHAMPIONSHIP", w / 2, 210, 190, WHITE, width=900)
        d = ImageDraw.Draw(im)
        for e in (-1, 1):
            d.rectangle([(w / 2 + e * 250 - 100) * S, 366 * S, (w / 2 + e * 250 + 100) * S, 369 * S], fill=GOLD)
        slanted(im, "THE STUDIO", w / 2, 368, 46, GOLD, 0.0)
    elif kind == 1:
        for i in range(9):
            round_ball(im, 104 + i * 102, 240, 41, i + 1)
    elif kind == 2:
        round_ball(im, 250, 240, 158, 9)
        slanted(im, "POOL", 690, 166, 150, WHITE)
        slanted(im, "CHAMPIONSHIP", 690, 312, 118, GOLD, width=520)
    else:
        d = ImageDraw.Draw(im)
        for i in range(9):
            k = abs(i - 4)
            lozenge(d, w / 2 + (i - 4) * 104, 240, 17 - k * 2.2, 40 - k * 5, tuple(int(c * (1 - 0.13 * k)) for c in GOLD))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w * S, 9 * S], fill=GOLD)
    d.rectangle([0, (h - 7) * S, w * S, h * S], fill=(112, 88, 40))
    return im.resize((w, h), Image.LANCZOS)


def screen():
    w, h = 1280, 720
    im = night(w, h, 21)
    glow = Image.new("L", im.size)
    ImageDraw.Draw(glow).ellipse([40 * S, 60 * S, 700 * S, 700 * S], fill=150)
    im = ImageChops.add(im, Image.composite(Image.new("RGB", im.size, (40, 104, 232)), Image.new("RGB", im.size), glow.filter(ImageFilter.GaussianBlur(110 * S))))
    round_ball(im, 360, 372, 228, 9)
    slanted(im, "POOL", 900, 246, 230, WHITE)
    slanted(im, "CHAMPIONSHIP", 900, 446, 150, GOLD, width=540)
    d = ImageDraw.Draw(im)
    d.rectangle([720 * S, 556 * S, 1080 * S, 560 * S], fill=GOLD)
    slanted(im, "THE STUDIO", 900, 606, 58, WHITE, 0.0)
    return im.resize((w, h), Image.LANCZOS)


def flag(blue):
    w, h = 380, 1080
    im, d = sheet(w, h, (18, 40, 104) if blue else (122, 14, 20), (5, 12, 36) if blue else (44, 4, 8))
    d.rectangle([18 * S, 18 * S, (w - 18) * S, (h - 18) * S], outline=GOLD, width=4 * S)
    round_ball(im, w / 2, 200, 118, 9)
    side = Image.new("L", (640 * S, w * S))
    ImageDraw.Draw(side).text((320 * S, w * S // 2), "POOL CHAMPIONSHIP", font=font(88), fill=255, anchor="mm")
    side = side.rotate(90, expand=True)
    im.paste(WHITE, (0, 372 * S), side)
    return im.resize((w, h), Image.LANCZOS)


if __name__ == "__main__":
    atlas = Image.new("RGB", (2048, 2048), (12, 14, 20))
    for k in range(4):
        atlas.paste(banner(k), ((k % 2) * 1024, (k // 2) * 480))
    atlas.paste(screen(), (0, 964))
    atlas.paste(flag(False), (1284, 964))
    atlas.paste(flag(True), (1668, 964))
    atlas.paste((255, 255, 255), (0, 1840, 160, 2048))        # studio.py WHITE_UV
    save(atlas, "studio")
