# Copyright (c) 2026 Bida Sim fork authors.
#
# hanoi_art.py — the prints of the Hanoi arena: the wall behind the table, the two under
# its stairs, the boards round the floor, the big screens. The words go on the pictures of
# hanoi_scenes.py: python tools/blender/hanoi_art.py <folder of those>
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from studio_art import S, font, lozenge, round_ball, save

WHITE, GOLD, INK, PINK = (250, 246, 246), (240, 186, 92), (52, 8, 20), (206, 20, 58)


def scene(name, w, h, crop=None):
    im = Image.open(os.path.join(sys.argv[1], name + ".png")).convert("RGB")
    return (im.crop(crop) if crop else im).resize((w * S, h * S), Image.LANCZOS)


def graded(im, gain=1.0, tint=(1.0, 1.0, 1.0), edge=0.0, gamma=1.0):
    """Brighter or darker, and falling off towards the edges."""
    px = (np.asarray(im).astype(np.float32) / 255) ** gamma * gain * np.array(tint)
    if edge:
        h, w = px.shape[:2]
        u, v = np.linspace(-1, 1, w)[None], np.linspace(-1, 1, h)[:, None]
        px *= (1 - edge * np.clip(np.abs(u) ** 3 * 0.8 + np.abs(v) ** 3 * 0.5, 0, 1))[..., None]
    return Image.fromarray(np.uint8(np.clip(px * 255, 0, 255)))


def silk(w, h, at, gain=0.80):
    """A piece of the silk, `at` 0..1 along it."""
    wide = min(4096, int(928 * w / h))
    x = int((4096 - wide) * at)
    return graded(scene("silk", w, h, (x, 0, x + wide, 928)), gain, (1.0, 0.72, 0.86), 0.45, 1.25)


def words(im, text, cx, cy, px, kind="white", width=None):
    """Letters that stand off the ground: a soft shadow, a slope of light over the face."""
    f = font(px)
    l, t, r, b = f.getbbox(text)
    m = Image.new("L", (r - l, b - t))
    ImageDraw.Draw(m).text((-l, -t), text, font=f, fill=255)
    if width and m.width > width * S:
        m = m.resize((int(width * S), int(m.height * width * S / m.width)), Image.LANCZOS)
    at = (int(cx * S - m.width / 2), int(cy * S - m.height / 2))
    dark = Image.new("L", im.size)
    q = max(1, int(px * S * 0.030))
    dark.paste(m, (at[0] + q, at[1] + int(q * 1.6)))
    im.paste((26, 0, 6), (0, 0), dark.filter(ImageFilter.GaussianBlur(q * 1.5)).point(lambda k: int(k * 0.62)))
    v = np.linspace(0, 1, m.height)[:, None]
    if kind == "gold":
        stops = np.array([[255, 238, 178], [244, 196, 100], [186, 116, 40], [248, 206, 120]], np.float32)
        k = np.stack([np.interp(v[:, 0], [0, 0.42, 0.58, 1], stops[:, c]) for c in range(3)], -1)
    else:
        k = np.array([255, 252, 250]) * (1 - v) + np.array([226, 208, 210]) * v
    im.paste(Image.fromarray(np.uint8(np.repeat(k[:, None], m.width, 1))), at, m)


def rule(im, x0, x1, y, thick=3):
    ImageDraw.Draw(im).rectangle([x0 * S, y * S, x1 * S, (y + thick) * S], fill=GOLD)


def name(im, x, y, k):
    words(im, "HANOI", x, y - 34 * k, 150 * k)
    words(im, "POOL CHAMPIONSHIP", x, y + 66 * k, 46 * k, "gold")


def wall():
    w, h = 2048, 464
    im = silk(w, h, 0.5, 1.05)
    glow = Image.new("L", im.size)
    ImageDraw.Draw(glow).ellipse([(w / 2 - 420) * S, -60 * S, (w / 2 + 420) * S, 460 * S], fill=120)
    im = Image.composite(graded(im, 1.5), im, glow.filter(ImageFilter.GaussianBlur(120 * S)))
    words(im, "HANOI", w / 2, 172, 230)
    words(im, "POOL CHAMPIONSHIP", w / 2, 316, 74, "gold")
    for e in (-1, 1):
        rule(im, w / 2 + e * 390 - 90, w / 2 + e * 390 + 90, 314)
    return im.resize((w, h), Image.LANCZOS)


def under_stairs(e):
    """e = -1: left of the wall. Its inner end is cut off by the stairs, so what counts is outside."""
    w, h = 1024, 464
    im = graded(scene("tower" if e < 0 else "balls", w, h), 1.35, edge=0.15, gamma=0.86)
    name(im, 490 if e < 0 else 430, 200 if e < 0 else 250, 0.80)
    return im.resize((w, h), Image.LANCZOS)


def board(kind):
    w, h = 1024, 448
    im = silk(w, h, (0.08, 0.36, 0.64, 0.92)[kind], 0.95)
    strip = 312
    if kind == 0:
        words(im, "HANOI", 330, 158, 178)
        words(im, "POOL", 728, 104, 92)
        words(im, "CHAMPIONSHIP", 728, 210, 84, "gold", 360)
        ImageDraw.Draw(im).rectangle([532 * S, 70 * S, 535 * S, 246 * S], fill=GOLD)
    elif kind == 1:
        for i in range(9):
            round_ball(im, 112 + i * 100, 158, 43, i + 1)
    elif kind == 2:
        words(im, "POOL CHAMPIONSHIP", w / 2, 158, 136, width=880)
    else:
        words(im, "HANOI", w / 2, 158, 190, "gold")
        for q in (-1, 1):
            for i in range(3):
                lozenge(ImageDraw.Draw(im), w / 2 + q * (260 + i * 74), 158, 15 - 3 * i, 36 - 8 * i, GOLD)
    # the lower strip: satin white, a gold line on it, a shade under it
    v = np.linspace(0, 1, (h - strip) * S)[:, None, None]
    im.paste(Image.fromarray(np.uint8(np.repeat(np.array([240, 236, 236]) * (1 - v) + np.array([196, 188, 190]) * v, w * S, 1))), (0, strip * S))
    rule(im, 0, w, strip - 3, 5)
    d = ImageDraw.Draw(im)
    if kind == 2:
        for i in range(9):
            lozenge(d, w / 2 + (i - 4) * 96, 382, 12, 28, PINK)
    else:
        d.text((w / 2 * S, 382 * S), ["POOL CHAMPIONSHIP", "HANOI", "", "THE RED ARENA"][kind], font=font(72), fill=INK if kind else PINK, anchor="mm")
    # the frame of the board: a bright bead, a dark joint
    d.rectangle([0, 0, w * S - 1, h * S - 1], outline=(24, 20, 22), width=9 * S)
    d.rectangle([9 * S, 9 * S, (w - 9) * S, (h - 9) * S], outline=(150, 146, 148), width=3 * S)
    return im.resize((w, h), Image.LANCZOS)


if __name__ == "__main__":
    atlas = Image.new("RGB", (2048, 2048), (12, 10, 11))
    atlas.paste(wall(), (0, 0))
    for i, e in enumerate((-1, 1)):
        atlas.paste(under_stairs(e), (i * 1024, 464))
    for k in range(4):
        atlas.paste(board(k), ((k % 2) * 1024, 928 + (k // 2) * 448))
    atlas.paste((255, 255, 255), (0, 1845, 160, 2048))        # hall_kit.py WHITE_UV
    save(atlas, "hanoi")
