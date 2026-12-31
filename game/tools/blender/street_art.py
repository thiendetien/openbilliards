# Copyright (c) 2026 Bida Sim fork authors.
#
# street_art.py — the printed things of the pool hall on the rainy street, all drawn here:
# signs, blackboard, calendar, clock, posters, the shelves of the fridge and of the shop
# across, and the cement tiles of its floor.
#   python tools/blender/street_art.py  ->  assets/street/art.webp, tile.webp
import os
import random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

W = 2048
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "street")
rng = random.Random(5)
art = Image.new("RGB", (W, W), (255, 255, 255))      # (its lower left corner stays white: hall_kit.WHITE_UV)

font = lambda cut, px: ImageFont.truetype(os.path.join(OUT, "..", "fonts", "BarlowCondensed-%s.ttf" % cut), px)


def put(im, x, y):
    art.paste(im, (x, y))


def grime(im, k=0.25, seed=1):
    """Uneven, as anything that has hung there for years."""
    r = np.random.default_rng(seed)
    n = np.zeros((im.height, im.width), np.float32)
    for s, a in ((8, 0.5), (24, 0.3), (90, 0.2)):
        q = Image.fromarray(np.uint8(r.uniform(0, 255, (max(2, im.height * s // 1024 + 2), max(2, im.width * s // 1024 + 2)))))
        n += a * np.asarray(q.resize(im.size, Image.BICUBIC), np.float32) / 255
    return Image.fromarray(np.uint8(np.asarray(im, np.float32) * (1 - k * n[..., None])))


def neon(words, w, h, size, color, ground=(12, 11, 14)):
    im = Image.new("RGB", (w, h), ground)
    f = font("Bold", size)
    m = Image.new("L", (w, h))
    ImageDraw.Draw(m).text((w / 2, h / 2), words, 255, font=f, anchor="mm", stroke_width=2)
    inner = m.filter(ImageFilter.MinFilter(9)).filter(ImageFilter.GaussianBlur(1.5))
    for blur, k in ((38, 0.9), (12, 0.8)):
        halo = m.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(v * k))
        im = ImageChops.add(im, Image.composite(Image.new("RGB", im.size, color), Image.new("RGB", im.size), halo))
    im.paste(color, (0, 0), m)
    im.paste(tuple(min(255, int(c * 0.35 + 170)) for c in color), (0, 0), inner)
    ImageDraw.Draw(im).rectangle((3, 3, w - 4, h - 4), outline=(46, 44, 46), width=6)
    return im


def shelves(w, h, rows, ground, lit):
    """Bottles and tins on shelves, lit from above."""
    im = Image.new("RGB", (w, h), ground)
    d = ImageDraw.Draw(im)
    rh = h // rows
    for r in range(rows):
        for y in range(rh):
            k = 1.0 - 0.55 * y / rh
            d.line((0, r * rh + y, w, r * rh + y), fill=tuple(int(c * k) for c in lit))
        x = 10
        while x < w - 30:
            bw = rng.choice((18, 22, 26))
            bh = int(rh * rng.uniform(0.5, 0.74))
            c = rng.choice(((150, 28, 20), (24, 92, 44), (190, 120, 24), (30, 70, 140), (120, 62, 20), (196, 190, 176)))
            low = (r + 1) * rh - 9
            for i in range(rng.randint(2, 5)):
                if x > w - 34:
                    break
                d.rounded_rectangle((x, low - bh, x + bw, low), 5, fill=c)
                d.rectangle((x + bw * 0.32, low - bh - rh * 0.12, x + bw * 0.68, low - bh + 3), fill=tuple(v * 2 // 3 for v in c))
                d.rectangle((x + 1, low - bh * 0.6, x + bw - 1, low - bh * 0.3), fill=(214, 206, 188))
                d.line((x + 4, low - bh + 6, x + 4, low - 6), fill=tuple(min(255, v + 70) for v in c), width=2)
                x += bw + 4
            x += rng.randint(3, 18)
        d.rectangle((0, (r + 1) * rh - 9, w, (r + 1) * rh), fill=(70, 66, 60))
    return im


def blackboard():
    im = Image.new("RGB", (900, 620), (24, 46, 38))
    r = np.random.default_rng(3)
    a = np.asarray(im, np.float32)
    n = np.asarray(Image.fromarray(np.uint8(r.uniform(0, 255, (9, 30)))).resize(im.size, Image.BICUBIC), np.float32)
    im = Image.fromarray(np.uint8(np.clip(a + (n[..., None] - 110) * 0.16, 0, 255)))
    m = Image.new("L", im.size)
    d = ImageDraw.Draw(m)
    for t, x, y, s in (("RED", 235, 95, 92), ("BLUE", 665, 95, 92), ("7", 235, 285, 230), ("5", 665, 285, 230), ("RACE TO 9", 450, 530, 74)):
        d.text((x, y), t, 230, font=font("SemiBold", s), anchor="mm")
    d.line((450, 60, 452, 440), fill=210, width=7)
    d.line((60, 455, 842, 459), fill=210, width=6)
    dust = Image.fromarray(np.uint8(r.uniform(90, 255, (620, 900))))      # chalk leaves gaps
    im.paste((228, 226, 214), (0, 0), ImageChops.multiply(m.filter(ImageFilter.GaussianBlur(1.6)), dust))
    return im


def calendar():
    im = Image.new("RGB", (260, 400), (214, 208, 190))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 260, 120), fill=(150, 26, 20))
    d.text((130, 62), "SATURDAY", (240, 220, 170), font=font("Bold", 50), anchor="mm")
    d.text((130, 238), "31", (150, 26, 20), font=font("Bold", 200), anchor="mm")
    d.text((130, 366), "DECEMBER", (60, 56, 50), font=font("SemiBold", 38), anchor="mm")
    return grime(im, 0.3, 4)


def clock():
    im = Image.new("RGB", (300, 300), (214, 210, 198))
    d = ImageDraw.Draw(im)
    for i in range(60):
        a = i * np.pi / 30
        q = 122 if i % 5 else 108
        d.line((150 + np.sin(a) * q, 150 - np.cos(a) * q, 150 + np.sin(a) * 134, 150 - np.cos(a) * 134), fill=(30, 28, 28), width=3 if i % 5 else 8)
    for a, q, k in ((11.35 / 12, 74, 11), (21 / 60, 112, 7)):
        d.line((150, 150, 150 + np.sin(a * 2 * np.pi) * q, 150 - np.cos(a * 2 * np.pi) * q), fill=(24, 22, 22), width=k)
    d.ellipse((140, 140, 160, 160), fill=(150, 26, 20))
    return im


def poster(top, big, low, ground, ink, seed):
    im = Image.new("RGB", (420, 600), ground)
    d = ImageDraw.Draw(im)
    d.rectangle((18, 18, 401, 581), outline=ink, width=5)
    d.text((210, 78), top, ink, font=font("SemiBold", 50), anchor="mm")
    d.ellipse((85, 140, 335, 390), fill=(224, 158, 28))
    d.ellipse((140, 195, 280, 335), fill=(236, 230, 214))
    d.text((210, 268), big, (24, 22, 22), font=font("Bold", 128), anchor="mm")
    d.text((210, 478), low, ink, font=font("Bold", 76), anchor="mm")
    return grime(im, 0.45, seed)


def tile():
    """One cement tile, 512 px: a ring round every corner, a star in the middle."""
    n = 1024
    ground, green, red = (190, 178, 148), (52, 84, 78), (142, 56, 38)
    im = Image.new("RGB", (n, n), ground)
    d = ImageDraw.Draw(im)
    for x, y in ((0, 0), (n, 0), (0, n), (n, n)):
        for r, c in ((380, green), (300, ground), (190, red)):
            d.ellipse((x - r, y - r, x + r, y + r), fill=c)
    m = n // 2
    d.polygon([(m, m - 300), (m + 90, m - 90), (m + 300, m), (m + 90, m + 90), (m, m + 300), (m - 90, m + 90), (m - 300, m), (m - 90, m - 90)], fill=green)
    d.ellipse((m - 76, m - 76, m + 76, m + 76), fill=ground)
    im = grime(im.resize((512, 512), Image.LANCZOS), 0.10, 9)
    ImageDraw.Draw(im).rectangle((0, 0, 511, 511), outline=(70, 64, 54), width=3)
    return im


os.makedirs(OUT, exist_ok=True)
put(neon("COFFEE", 900, 300, 210, (255, 58, 30), (74, 20, 12)), 200, 0)
put(neon("OPEN 24H", 800, 260, 170, (40, 190, 255), (10, 40, 50)), 1120, 0)
put(neon("NOODLES", 800, 260, 180, (255, 176, 40), (74, 50, 12)), 1120, 280)
put(neon("POOL", 640, 300, 230, (40, 230, 150)), 200, 320)
put(blackboard(), 0, 640)
put(calendar(), 920, 640)
put(clock(), 1200, 640)
put(poster("SATURDAY NIGHT", "9", "NINE BALL", (28, 58, 60), (226, 200, 140), 6), 1520, 560)
put(shelves(700, 760, 5, (30, 28, 26), (255, 196, 120)), 100, 1280)
put(shelves(460, 760, 4, (24, 30, 36), (206, 230, 255)), 820, 1280)
put(poster("EVERY MONDAY", "8", "HALF PRICE", (96, 28, 22), (236, 214, 168), 7), 1520, 1200)
art.save(os.path.join(OUT, "art.webp"), quality=94, method=6)
tile().save(os.path.join(OUT, "tile.webp"), quality=94, method=6)
