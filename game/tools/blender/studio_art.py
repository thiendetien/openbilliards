# Copyright (c) 2026 Bida Sim fork authors.
#
# studio_art.py — the printed things in the studio hall (banners, screens, flags),
# all drawn here: python tools/blender/studio_art.py  →  assets/studio/art.webp
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "studio", "art.webp")
FONT = os.path.join(HERE, "..", "..", "assets", "fonts", "BarlowCondensed-Bold.ttf")
S = 2                                                   # drawn this much larger, then shrunk
BALLS = ["f2b90f", "1c4fa8", "c8202a", "5b2a86", "e8671b", "0d6b45", "7a1f1e", "17171a", "f2b90f"]
WHITE, RED = (238, 240, 244), (196, 28, 36)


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


def striped(d, w, h):
    d.rectangle([0, 0, w * S, 26 * S], fill=RED)
    d.rectangle([0, 26 * S, w * S, 34 * S], fill=WHITE)
    d.rectangle([0, (h - 60) * S, w * S, h * S], fill=(214, 217, 222))
    d.rectangle([0, (h - 66) * S, w * S, (h - 60) * S], fill=RED)


def banner(kind):
    w, h = 1024, 480
    im, d = sheet(w, h, (24, 62, 158), (13, 38, 112))
    for i in range(-3, 9):                              # broad slanted bands
        x = i * 170
        d.polygon([(x * S, h * S), ((x + 60) * S, h * S), ((x + 250) * S, 0), ((x + 190) * S, 0)], fill=(27, 70, 174))
    striped(d, w, h)
    if kind == 0:
        slanted(im, "BIDA 9 BI", w / 2, 222, 270, WHITE)
        slanted(im, "TRỰC TIẾP TỪ TRƯỜNG QUAY", w / 2, 451, 44, (26, 40, 80), 0.0)
    elif kind == 1:
        for i in range(9):
            ball(im, 100 + i * 103, 226, 47, i + 1)
        slanted(im, "CHẠM BI NHỎ NHẤT TRƯỚC", w / 2, 451, 44, (26, 40, 80), 0.0)
    elif kind == 2:
        ball(im, 205, 224, 128, 9)
        slanted(im, "GIẢI ĐẤU", 640, 158, 150, WHITE)
        slanted(im, "CHÍN BI", 640, 300, 150, (247, 196, 40))
    else:
        slanted(im, "CÚ PHÁ", w / 2, 160, 160, WHITE)
        slanted(im, "QUYẾT ĐỊNH", w / 2, 302, 150, (247, 196, 40))
    return im.resize((w, h), Image.LANCZOS)


def screen():
    w, h = 1280, 720
    im, d = sheet(w, h, (38, 120, 214), (16, 62, 160))
    for i in range(16):
        for j in range(9):
            if (i * 7 + j * 5) % 11 < 3:
                c = 24 if (i + j) % 2 else 12
                d.rectangle([(i * 80 + 5) * S, (j * 80 + 5) * S, (i * 80 + 75) * S, (j * 80 + 75) * S], fill=(48 + c, 134 + c, 224))
    glow = Image.new("L", im.size)
    ImageDraw.Draw(glow).ellipse([250 * S, 100 * S, 1030 * S, 620 * S], fill=110)
    im.paste((120, 196, 255), (0, 0), glow.filter(ImageFilter.GaussianBlur(120 * S)))
    slanted(im, "BIDA", 640 + 8, 214 + 8, 250, (8, 24, 70))
    slanted(im, "BIDA", 640, 214, 250, WHITE)
    slanted(im, "9 BI", 640 + 9, 440 + 9, 330, (8, 24, 70))
    slanted(im, "9 BI", 640, 440, 330, (250, 200, 44))
    d = ImageDraw.Draw(im)
    d.rectangle([250 * S, 606 * S, 1030 * S, 612 * S], fill=WHITE)
    slanted(im, "TRƯỜNG QUAY", 640, 652, 62, WHITE, 0.0)
    return im.resize((w, h), Image.LANCZOS)


def flag(blue):
    w, h = 380, 1080
    im, d = sheet(w, h, (24, 60, 150) if blue else (170, 24, 30), (10, 28, 86) if blue else (92, 10, 16))
    ball(im, w / 2, 170, 120, 9)
    side = Image.new("L", (700 * S, w * S))
    ImageDraw.Draw(side).text((350 * S, w * S // 2), "BIDA" if blue else "CHÍN BI", font=font(250), fill=255, anchor="mm")
    side = side.rotate(90, expand=True)
    im.paste(WHITE, (0, 340 * S), side)
    return im.resize((w, h), Image.LANCZOS)


atlas = Image.new("RGB", (2048, 2048), (12, 14, 20))
for k in range(4):
    atlas.paste(banner(k), ((k % 2) * 1024, (k // 2) * 480))
atlas.paste(screen(), (0, 964))
atlas.paste(flag(False), (1284, 964))
atlas.paste(flag(True), (1668, 964))
atlas.paste((255, 255, 255), (0, 1840, 160, 2048))        # studio.py WHITE_UV
os.makedirs(os.path.dirname(OUT), exist_ok=True)
atlas.save(OUT, quality=92, method=6)
print(OUT, os.path.getsize(OUT))
