# Copyright (c) 2026 Bida Sim fork authors.
#
# splash.py — finishes the picture splash.gd took: out of focus by distance as through a
# lens, one lamp over the ball, and the name of the game. python tools/splash.py <folder>
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import median_filter
from scipy.signal import fftconvolve

import logo

UNDER = "NINE-BALL POOL"
FOCUS, LENS = 0.218, 16.0           # what is sharp [m]; blur in pixels per 1/m off it
BALL, WORDS = (0.40, 0.57), (0.93, 0.50)    # in heights. Phones show y 0.20 .. 0.80 only
GOLD = (222, 176, 96)
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
PAD = 80


def linear(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)


def disc(r):
    n = int(np.ceil(r)) + 1
    y, x = np.mgrid[-n:n + 1, -n:n + 1]
    d = np.clip(r + 0.5 - np.hypot(x, y), 0, 1)
    return (d / d.sum()).astype(np.float32)


def spread(m, k):
    return fftconvolve(np.pad(m, PAD, mode="edge"), k, "same")[PAD:-PAD, PAD:-PAD]


def lens(c, z):
    b = median_filter(((1 / FOCUS - z) * LENS).astype(np.float32), 9)
    bright = np.clip(c.mean(-1) - 0.55, 0, 1) ** 1.5
    c = c * (1 + 6 * bright * (b > 4))[..., None]            # lamps stay bright when they spread
    edges, out = [1e9, 60, 42, 29, 20, 13.5, 9, 6, 4, 2.6, 1.6, 0.8, -1e9], None
    for hi, lo in zip(edges, edges[1:]):                     # from the far wall to what is sharp
        m = ((b <= hi) & (b > lo)).astype(np.float32)
        if m.sum() < 10:
            continue
        sharp = lo < -1e8
        k = disc(0.45 if sharp else float(np.clip(np.median(b[m > 0]), 0.8, 75)))
        w = spread(m, k)
        col = np.stack([spread(c[..., i] * m, k) for i in range(3)], -1) / np.maximum(w, 1e-4)[..., None]
        if sharp:
            col = np.where(m[..., None] > 0, c, col)
        a = (np.clip(spread((b <= hi).astype(np.float32), k), 0, 1) * np.clip(w / 0.004, 0, 1))[..., None]
        out = col if out is None else out * (1 - a) + np.clip(col, 0, None) * a
    near = np.clip(-b, 0, 40)
    if near.max() > 1.5:
        m = (near > 1.5).astype(np.float32)
        k = disc(max(float(np.median(near[near > 1.5])), 1.5))
        w = np.clip(spread(m, k), 0, 1)[..., None]
        col = np.stack([spread(c[..., i] * m, k) for i in range(3)], -1) / np.maximum(w, 1e-3)
        out = out * (1 - w) + col * w
    return out


def words(text, font, size, track):
    f = ImageFont.truetype(os.path.join(HERE, "fonts", font), size)
    w = [f.getlength(c) + track for c in text]
    m = Image.new("L", (int(sum(w) - track) + 20, int(size * 1.4)))
    d, x = ImageDraw.Draw(m), 10
    for c, k in zip(text, w):
        d.text((x, 0), c, font=f, fill=255)
        x += k
    return m.crop(m.getbbox())


def main(folder):
    c = linear(np.asarray(Image.open(folder + "/sharp.png").convert("RGB")).astype(np.float32) / 255)
    z = linear(np.asarray(Image.open(folder + "/far.png").convert("L")).astype(np.float32) / 255) / 0.1
    a = lens(c, z)
    h, w = a.shape[:2]
    y, x = np.mgrid[0:h, 0:w].astype(np.float32) / h
    d = np.hypot((x - BALL[0]) * 0.80, (y - BALL[1]) * 1.15) / 0.44
    a *= (0.10 + 1.02 / (1 + d ** 3.2))[..., None]
    a *= (1 - 0.55 * np.clip((y - 0.72) / 0.28, 0, 1))[..., None]
    p = srgb(a)
    p = p * p * (3 - 2 * p) * 0.42 + p * 0.58
    im = Image.fromarray(np.uint8(np.clip(p, 0, 1) * 255 + 0.5))
    cx, top = int(WORDS[0] * h), int(WORDS[1] * h)
    name = logo.logo()
    name = name.resize((round(name.width * 150 / name.height), 150), Image.LANCZOS)
    under = words(UNDER, "BarlowCondensed-SemiBold.ttf", 46, 15)
    for m, at, color in ((name.getchannel("A"), top, name), (under, top + name.height + 58, GOLD)):
        place = (cx - m.width // 2, at)
        dark = Image.new("L", (w, h))
        dark.paste(m, place)
        im.paste((0, 0, 0), (0, 0), dark.filter(ImageFilter.GaussianBlur(14)).point(lambda v: int(v * 0.55)))
        im.paste(color, place, m)
    line = top + name.height + 26
    ImageDraw.Draw(im).rectangle((cx - name.width // 2, line, cx + name.width // 2, line + 2), fill=GOLD)
    im.save(os.path.join(HERE, "splash.png"), optimize=True)
    print(im.size, os.path.getsize(os.path.join(HERE, "splash.png")) // 1024, "KB")


main(sys.argv[1])
