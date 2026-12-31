# Copyright (c) 2026 Bida Sim fork authors.
#
# club_art.py — draws what is printed in the Nine Ball Club (tools/blender/club.py): the mural,
# the slats, two posters, the sign; and the carpet. All of it made here, nothing taken from
# anywhere. Run from game/:  python tools/club_art.py      -> assets/club/art.webp, carpet.webp
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(GAME, "assets", "club")
FONT = os.path.join(GAME, "assets", "fonts", "BarlowCondensed-Bold.ttf")
W, H = 2048, 512
rng = np.random.default_rng(3)


def cloud(w, h, base, wide, seed):
    r = np.random.default_rng(seed)
    n, a = np.zeros((h, w), np.float32), 0.5
    for o in range(7):
        k = base * 2 ** o
        q = Image.fromarray(np.float32(r.random((h * k // 512 + 2, int(w * k / 512 / wide) + 2))))
        n += a * np.asarray(q.resize((w, h), Image.BICUBIC))
        a *= 0.55
    return (n - n.min()) / (n.max() - n.min())


def ball(im, cx, cy, r, color, number, stripe):
    """A ball, lit from above on the left, a blue rim on its far side."""
    h, w = im.shape[:2]
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = (x - cx) / r, (y - cy) / r
    d = u * u + v * v
    z = np.sqrt(np.clip(1 - d, 0, 1))
    inside = np.clip((1 - np.sqrt(d)) * r, 0, 1)[..., None]
    c = np.zeros_like(im)
    c[:] = color
    if stripe:
        c = np.where((np.abs(v * 0.97 - u * 0.25) > 0.56)[..., None], np.float32((225, 218, 200)), c)
    disc = np.clip((0.40 - np.sqrt((u - 0.06) ** 2 + (v + 0.02) ** 2)) * r, 0, 1)[..., None]
    c = c * (1 - disc) + np.float32((228, 222, 206)) * disc
    t = Image.new("L", (w, h))
    ImageDraw.Draw(t).text((cx + 0.06 * r, cy - 0.03 * r), str(number), 255, font=ImageFont.truetype(FONT, int(r * 0.56)), anchor="mm")
    t = (np.asarray(t, np.float32) / 255)[..., None]
    c = c * (1 - t) + 10 * t
    light = np.clip(u * -0.45 + v * -0.62 + z * 0.64, 0, 1)
    rim = (1 - z) ** 3 * np.clip(0.4 + u * 0.8, 0, 1)
    c = c * (0.06 + 0.78 * light)[..., None] + rim[..., None] * np.float32((30, 110, 190)) * 0.7
    c += (np.clip(u * -0.30 + v * -0.52 + z * 0.80, 0, 1) ** 60)[..., None] * 110
    im[:] = im * (1 - inside) + c * inside


def mural():
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    im = np.zeros((H, W, 3), np.float32)
    im[:] = (5, 10, 22)
    glow = lambda cx, cy, rad: np.exp(-(((x - cx) / rad) ** 2 + ((y - cy) / (rad * 0.75)) ** 2))[..., None]
    im += glow(1425, 250, 450) * np.float32((14, 72, 140)) * cloud(W, H, 3, 2.2, 1)[..., None] ** 2 * 2.6
    im += glow(450, 300, 550) * np.float32((9, 42, 98)) * cloud(W, H, 5, 3.0, 2)[..., None] ** 2 * 2.2
    for i in range(70):                    # streaks behind the ball, soft
        cy, w, long = 250 + rng.normal(0, 85), rng.uniform(1.2, 5), rng.uniform(250, 900)
        c = np.float32([(30, 130, 220), (70, 170, 220), (200, 100, 30)][rng.choice(3, p=[0.6, 0.3, 0.1])])
        m = np.exp(-((y - cy) / w) ** 2) * np.clip((1425 - x) / long, 0, 1) ** 0.3 * np.clip(1 - (1425 - x) / long, 0, 1) * (x < 1425)
        im += m[..., None] * c * rng.uniform(0.08, 0.28)
    ball(im, 1780, 325, 118, (14, 14, 16), 8, False)
    ball(im, 1425, 240, 200, (214, 150, 18), 9, True)
    p = Image.fromarray(np.uint8(np.clip(im, 0, 255)))
    d = ImageDraw.Draw(p)
    font = lambda s: ImageFont.truetype(FONT, s)
    d.text((450, 200), "NINE BALL CLUB", (196, 204, 216), font=font(115), anchor="mm")
    d.line((165, 272, 735, 272), (44, 112, 180), 3)
    d.text((450, 312), "POOL  &  COFFEE   ·   OPEN 24H", (112, 142, 176), font=font(42), anchor="mm")
    return p


def slats():
    """Two metres of grey oak slats, a dark gap between each two."""
    im = np.zeros((320, 1024, 3), np.float32)
    grain = cloud(1024, 320, 24, 0.12, 5)
    for i in range(20):
        a, b = int(i * 51.2) + 8, int((i + 1) * 51.2) - 8
        im[:, a:b] = np.float32((106, 92, 80)) * rng.uniform(0.80, 1.08) * (0.70 + 0.45 * grain[:, a:b, None])
        im[:, a:a + 4] *= 0.6
        im[:, b - 4:b] *= 0.6
    im[:] += np.float32((9, 9, 10))
    return Image.fromarray(np.uint8(np.clip(im, 0, 255)))


def poster(color, number, stripe):
    im = np.zeros((480, 400, 3), np.float32)
    im[:] = (7, 11, 20)
    im += cloud(400, 480, 4, 1.0, number)[..., None] ** 2 * np.float32((12, 50, 100))
    ball(im, 200, 215, 135, color, number, stripe)
    p = Image.fromarray(np.uint8(np.clip(im, 0, 255)))
    ImageDraw.Draw(p).text((200, 420), "RACE TO %d" % number, (150, 160, 172), font=ImageFont.truetype(FONT, 50), anchor="mm")
    return p


def carpet():
    """Four by four squares of loops, half a metre each, turned by turns."""
    im = np.zeros((1024, 1024), np.float32)
    for i in range(4):
        for j in range(4):
            q = np.repeat(np.repeat(rng.uniform(0.25, 0.80, (1, 64)), 4, 1), 256, 0)
            q = (q + rng.uniform(-0.10, 0.10, (256, 256))) * rng.uniform(0.86, 1.10)
            im[i * 256:i * 256 + 256, j * 256:j * 256 + 256] = q if (i + j) % 2 else q.T
    return Image.fromarray(np.uint8(np.clip(im, 0, 1) * 255))


atlas = Image.new("RGB", (2048, 2048), (0, 0, 0))
atlas.paste(mural(), (0, 0))
atlas.paste(slats(), (0, 540))
atlas.paste(slats(), (1024, 540))
atlas.paste(poster((14, 14, 16), 8, False), (0, 900))
atlas.paste(poster((214, 150, 18), 9, True), (440, 900))
ImageDraw.Draw(atlas).text((1450, 1050), "NINE BALL CLUB", (120, 180, 235), font=ImageFont.truetype(FONT, 170), anchor="mm")
atlas.paste((255, 255, 255), (0, 1840, 400, 2048))          # white, for what is not printed
os.makedirs(OUT, exist_ok=True)
atlas.save(os.path.join(OUT, "art.webp"), quality=92, method=6)
carpet().save(os.path.join(OUT, "carpet.webp"), quality=80, method=6)
