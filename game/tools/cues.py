# Copyright (c) 2026 Bida Sim fork authors.
#
# cues.py — paints the parts a cue is put together from (cue_parts.gd), all of it worked out
# here: python tools/cues.py [id ...]   ->  assets/cues/<part>_<id>.webp and, for the workshop,
# assets/cues/side/<part>_<id>.webp
#
# A picture is the part unrolled: x round it, y from the tip towards the butt. Its alpha says
# what a place is made of (cue.gdshader): 0 metal, 0.25 leather or cloth, 0.5 lacquer, 1 mother
# of pearl. A whole butt is painted at a time and then cut where its rings are. Lengths in mm.
import os
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "cues")
ROUND, LONG = 78.5, 720.0          # round the butt in the middle, and along it
W, H = 512, 4096                   # of the picture
K = 1.5                            # drawn this much larger
w, h = int(W * K), int(H * K)
X = ((np.arange(w) + 0.5) / w * ROUND)[None].astype(np.float32)
Y = ((np.arange(h) + 0.5) / h * LONG)[:, None].astype(np.float32)
AA = 0.09                          # half a pixel [mm]
METAL, MATTE, LACQUER, PEARL = 0.0, 0.25, 0.5, 1.0
PARTS = {"fore": (5.5, 325.5), "wrap": (334.5, 581.5), "sleeve": (590.5, 695.5)}      # between the rings
RINGS = ((0, 5.5), (325.5, 334.5), (695.5, 720))      # the collar at the joint, a ring, the end
SILVER, GOLD, IVORY = (0.78, 0.79, 0.81), (0.88, 0.66, 0.30), (0.92, 0.90, 0.84)


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255


def noise(seed, sx, sy):
    """Smooth, seamless round the cue, sizes in mm; 0 in the middle, about -2..2."""
    r = np.random.default_rng(seed)
    f = max(1, int(min(sx * w / ROUND, sy * h / LONG) / 3))           # drawn small when it is coarse
    n = gaussian_filter(r.standard_normal((h // f + 2, w // f)).astype(np.float32), (sy * h / LONG / f, sx * w / ROUND / f), mode=("reflect", "wrap"))
    n = n / n.std()
    if f == 1:
        return n[:h]
    if f > 1:
        n = np.concatenate([n[:, -2:], n, n[:, :2]], 1)
        im = Image.fromarray(n).resize((n.shape[1] * f, n.shape[0] * f), Image.BICUBIC)
        n = np.asarray(im)[:h, 2 * f:2 * f + w]
        if n.shape[1] < w:
            n = np.concatenate([n, np.asarray(im)[:h, 2 * f + n.shape[1]:2 * f + w]], 1)
    return n


def sample(img, x, y):
    """Picture `img` looked up at places in mm, round the cue without a seam."""
    i, j = (x / ROUND * w).astype(np.int32) % w, np.clip(y / LONG * h, 0, h - 1).astype(np.int32)
    return img[j, i]


def cover(d):
    """How much of a pixel lies inside, from the distance to the edge (inside > 0)."""
    return np.clip(d / (2 * AA) + 0.5, 0, 1)


def off(cx):
    """Distance round the cue to a line along it, signed."""
    return (X - cx + ROUND / 2) % ROUND - ROUND / 2


class Butt:
    def __init__(self, color):
        self.c = np.ones((h, w, 3), np.float32) * np.asarray(color, np.float32)
        self.a = np.full((h, w), LACQUER, np.float32)

    def put(self, mask, color, made=LACQUER):
        m = np.broadcast_to(mask, (h, w)).astype(np.float32)
        color = np.asarray(color, np.float32)
        self.c += (color - self.c) * m[..., None]
        if made is not None:
            self.a += (made - self.a) * m

    def ring(self, y, wide, color, made=METAL):
        self.put(cover(wide / 2 - np.abs(Y - y)), color, made)

    def band(self, y, metal=SILVER, kind="checks", ground=(0.02, 0.02, 0.022), light=IVORY, made=LACQUER):
        """A ring of the ring maker: metal, a row of something, metal. 9 mm."""
        self.put(cover(4.5 - np.abs(Y - y)), ground)
        for e in (-1, 1):
            self.ring(y + e * 4.0, 1.0, metal)
        n = 16
        u, v = (X / ROUND * n) % 1 - 0.5, (Y - y)
        cell = ROUND / n
        if kind == "checks":
            d = np.minimum(cell * 0.27 - np.abs(u) * cell, 1.7 - np.abs(v))
        elif kind == "lozenges":
            d = (1 - np.abs(u) * cell / 2.1 - np.abs(v) / 2.6) * 1.6
        elif kind == "steps":
            up = ((X / ROUND * n).astype(np.int32) % 2) * 2 - 1
            d = np.minimum(cell * 0.5 - np.abs(u) * cell, 0.95 - np.abs(v - up * 0.95))
        else:                                        # dots
            d = 1.25 - np.hypot(u * cell, v)
        self.put(cover(d), light, made)

    def pixels(self, crisp=True):
        im = Image.fromarray(np.uint8(np.clip(np.dstack([self.c, self.a]) * 255 + 0.5, 0, 255)), "RGBA")
        # colours and what they are made of are shrunk apart, alpha is no transparency here
        rgbx, a = im.convert("RGB").resize((W, H), Image.LANCZOS), im.getchannel("A").resize((W, H), Image.LANCZOS)
        if crisp:
            rgbx = rgbx.filter(ImageFilter.UnsharpMask(0.8, 40, 0))
        return np.dstack([np.asarray(rgbx), np.asarray(a)])

    def save(self, name, parts):
        px = self.pixels(name not in CARVED)
        at = lambda mm: int(round(mm / LONG * H))
        for part in parts:
            if part == "shaft":
                store(part, name, px[:, ::2].reshape(2048, 2, 256, 4).mean(1).astype(np.uint8), 0.21, 0.36, 703)
            elif part == "ring":
                store(part, name, np.concatenate([px[at(a):at(b)] for a, b in RINGS]), 0.44, 0.44, 39)
            else:
                a, b = PARTS[part]
                store(part, name, px[at(a):at(b)], 0.36 + 0.13 * a / LONG, 0.36 + 0.13 * b / LONG, b - a)


def store(part, name, px, r0, r1, long):
    """The picture, its height made to suit the blocks textures are packed in, and the thumbnail."""
    im = Image.fromarray(px[np.linspace(0, len(px) - 1, len(px) // 4 * 4).round().astype(int)], "RGBA")
    os.makedirs(os.path.join(OUT, "side"), exist_ok=True)
    path = os.path.join(OUT, "%s_%s.webp" % (part, name))
    im.save(path, quality=90, method=4, exact=True, alpha_quality=90)
    side(np.asarray(im).astype(np.float32) / 255, r0, r1, long).save(os.path.join(OUT, "side", "%s_%s.webp" % (part, name)), quality=90, method=6)
    print(part, name, os.path.getsize(path) // 1024, "KB", flush=True)


def side(px, r0, r1, mm):
    """The part lying on its side, tip end left, 40 px high; `r0`, `r1` of that."""
    n, s = 40, 4
    long = {703: 640, 39: 78}.get(mm, int(mm * 1.0))
    tall, wide = px.shape[:2]
    out = np.zeros((n * s, long * 2, 4), np.float32)
    H2, W2 = out.shape[:2]
    y = np.linspace(0, 1, W2)
    r = r0 + (r1 - r0) * y
    v = (np.arange(H2) + 0.5) / H2 - 0.5
    t = np.clip(v[:, None] / r[None], -1, 1)
    u = (np.arcsin(t) / (2 * np.pi) + 0.25) % 1
    c = px[(y[None] * (tall - 1)).astype(int).repeat(H2, 0), (u * wide).astype(int) % wide]
    z = np.sqrt(1 - t * t)
    light = 0.30 + 0.85 * np.clip(-0.55 * t + 0.80 * z, 0, 1)
    col = c[..., :3] * light[..., None]
    pearl = np.clip((c[..., 3] - 0.6) / 0.3, 0, 1)[..., None]
    q = (y[None] * mm / 21 + u * 5 + c[..., 0] * 1.3)[..., None]
    col = col * (1 + pearl * (0.55 * np.cos(2 * np.pi * (q + np.array([0.15, 0.45, 0.70]))) + 0.35))
    gloss = 1 - 0.8 * np.clip(1 - np.abs(c[..., 3] - MATTE) / 0.12, 0, 1)
    shine = np.exp(-((t + 0.50) / 0.13) ** 2)[..., None] * (gloss * (0.42 + 0.3 * np.clip(1 - c[..., 3] * 6, 0, 1)))[..., None]
    out[..., :3] = np.clip(col * (1 - shine) + shine, 0, 1)
    out[..., 3] = (np.abs(v[:, None]) < r[None]) * 1.0
    return Image.fromarray(np.uint8(out * 255), "RGBA").resize((long, n), Image.LANCZOS)


# ---- woods, resins --------------------------------------------------------------
def wood(seed, dark, light, coarse=1.0, vein=0.5):
    a, b = noise(seed, 1.3 * coarse, 60), noise(seed + 1, 0.30, 24)
    ring = 0.5 + 0.5 * np.sin(noise(seed + 2, 7 * coarse, 150) * 5 + a * 0.8)
    k = np.clip(0.45 + 0.20 * a + 0.12 * b + vein * (ring - 0.5), 0, 1)[..., None]
    pore = np.clip(noise(seed + 3, 0.14, 2.6) - 1.5, 0, 1)[..., None]
    return (np.asarray(dark, np.float32) * (1 - k) + np.asarray(light, np.float32) * k) * (1 - 0.35 * pore)


def maple(seed):
    """Curly maple: bands of light across the grain."""
    c = wood(seed, (0.80, 0.62, 0.40), (0.93, 0.79, 0.57), 1.2, 0.25)
    curl = noise(seed + 9, 9, 2.2)
    return np.clip(c * (1 + 0.065 * curl)[..., None], 0, 1)


def ebony(seed=40):
    return wood(seed, (0.016, 0.013, 0.012), (0.075, 0.055, 0.045), 1.0, 0.35)


def resin(seed, stops, size=9.0, veins=None):
    """Poured colours: a smooth field stirred by others, dark and light folds in it."""
    a, b = noise(seed, size, size * 1.7), noise(seed + 1, size, size * 1.7)
    x, y = X + a * size * 0.55, Y + b * size * 0.9
    f = sample(noise(seed + 2, size * 0.55, size * 1.0), x, y) + 0.45 * sample(noise(seed + 3, size * 0.16, size * 0.28), x, y)
    ridge = np.abs(sample(noise(seed + 4, size * 0.5, size * 0.9), x + b * 3, y + a * 4))
    t = 0.5 + 0.5 * np.sin(f * 1.7)
    at = np.linspace(0, 1, len(stops))
    c = np.stack([np.interp(t, at, [s[i] for s in stops]) for i in range(3)], -1).astype(np.float32)
    c *= (0.62 + 0.55 * np.clip(ridge * 1.3, 0, 1))[..., None]
    if veins is not None:
        k = np.exp(-(ridge / 0.055) ** 2)[..., None] * 0.9
        c = c * (1 - k) + np.asarray(veins, np.float32) * k
    glow = np.clip(1 - ridge / 0.5, 0, 1) * np.clip(f * 0.5 + 0.5, 0, 1)
    return np.clip(c, 0, 1), LACQUER + 0.22 * glow          # flakes of pearl in the folds


def pearl(seed=70):
    """Abalone: green, blue and rose in bands; the shader turns them with the light."""
    f = noise(seed, 2.6, 5.0) + 0.5 * noise(seed + 1, 0.8, 1.6)
    q = 0.5 + 0.5 * np.sin(f * 2.6)[..., None]
    c = np.array([0.10, 0.46, 0.46]) * (1 - q) + np.array([0.40, 0.66, 0.62]) * q
    rose = np.clip(noise(seed + 2, 3, 6) - 0.7, 0, 1)[..., None]
    c = c * (1 - rose) + np.array([0.62, 0.36, 0.58]) * rose
    return (c * (0.80 + 0.12 * noise(seed + 3, 0.5, 1.2))[..., None]).astype(np.float32)


HANDLE = cover(np.minimum(Y - 332, 584 - Y))


def birdseye(seed, dark=(0.70, 0.50, 0.30), light=(0.93, 0.78, 0.55)):
    """Maple full of small eyes, each a dark knot in a pale ring."""
    c = wood(seed, dark, light, 1.6, 0.25)
    n = noise(seed + 5, 0.75, 0.95)
    eye, halo = np.clip((n - 2.15) * 2.4, 0, 1), np.clip((n - 1.35) * 1.4, 0, 1)
    c = c * (1 + 0.10 * halo * (1 - eye) + 0.05 * noise(seed + 6, 5, 4))[..., None]
    return np.clip(c * (1 - np.array([0.42, 0.52, 0.60]) * eye[..., None]), 0, 1)


def linen(seed, base, fleck, much=0.45):
    """Thread wound round, 0.8 mm at a turn, spun of two colours."""
    turn = Y / 0.8
    row = np.broadcast_to(turn.astype(np.int32), (h, 1))[:, 0]
    r = np.random.default_rng(seed)
    n = gaussian_filter(r.standard_normal((row.max() + 1, w)).astype(np.float32), (0, 1.3 / ROUND * w), mode="wrap")
    n = (n / n.std())[row]
    k = np.clip((n - (0.9 - much * 1.6)) * 3, 0, 1)[..., None]
    c = np.asarray(base, np.float32) * (1 - k) + np.asarray(fleck, np.float32) * k
    round_it = 0.42 + 0.58 * np.sin(np.pi * (turn % 1)) ** 0.7
    return np.clip(c * round_it[..., None] * (1 + 0.10 * noise(seed + 1, 0.2, 0.2))[..., None], 0, 1)


def scaled(seed, base, wide=4.6, long=5.4, deep=0.75):
    """Hide in scales: every one its own dome, dark in the creases."""
    r = np.random.default_rng(seed)
    nx, ny = int(round(ROUND / wide)), int(LONG / long) + 2
    gx, gy = np.meshgrid(np.arange(nx), np.arange(ny))
    px = ((gx + 0.5 * (gy % 2) + 0.5 + r.uniform(-0.20, 0.20, gx.shape)) * ROUND / nx).ravel() % ROUND
    py = ((gy + r.uniform(-0.16, 0.16, gx.shape)) * long).ravel()
    q = long / wide                                                     # (measured as if the scales were square)
    pts = np.concatenate([np.stack([px + k * ROUND, py / q], 1) for k in (-1, 0, 1)])
    x, y = np.broadcast_to(X, (h, w)) + 0.25 * noise(seed + 1, 1.2, 1.2), (np.broadcast_to(Y, (h, w)) + 0.25 * noise(seed + 2, 1.2, 1.2)) / q
    d, i = cKDTree(pts).query(np.stack([x.ravel(), y.ravel()], 1), k=2, workers=-1)
    edge = ((d[:, 1] - d[:, 0]) / wide).reshape(h, w)
    tone = r.uniform(0.82, 1.18, len(px))[i[:, 0] % len(px)].reshape(h, w)
    lit = np.clip(edge / 0.22, 0, 1) ** 0.6
    top = np.clip(-(y - pts[i[:, 0], 1].reshape(h, w)) / wide, -0.5, 0.5)       # lit from one side
    c = np.asarray(base, np.float32) * (tone * (1 - deep + deep * lit) * (1 + 0.5 * top))[..., None]
    return np.clip(c * (1 + 0.06 * noise(seed + 3, 0.25, 0.25))[..., None], 0, 1)


def stacked(seed, a, b):
    """Rings of leather, pressed on one after the other and turned smooth."""
    k = (Y / 2.6).astype(np.int32)
    t = np.random.default_rng(seed).uniform(0, 1, k.max() + 1)[k]
    c = np.asarray(a, np.float32) * (1 - t[..., None]) + np.asarray(b, np.float32) * t[..., None]
    seam = np.clip(np.abs((Y / 2.6) % 1 - 0.5) * 2.6 - 1.12, 0, 0.18) / 0.18
    return np.clip(c * (1 - 0.6 * seam)[..., None] * (1 + 0.10 * noise(seed + 1, 2.0, 0.35) + 0.06 * noise(seed + 2, 0.3, 0.3))[..., None], 0, 1)


def malachite(seed, dark=(0.004, 0.085, 0.055), light=(0.10, 0.52, 0.33)):
    """Green stone in bands that run round each other."""
    f = noise(seed, 8, 11) + 0.35 * noise(seed + 1, 3, 4)
    b = 0.5 + 0.5 * np.sin(f * 11 + 0.8 * noise(seed + 2, 1.5, 2))
    b = np.clip(b * 0.75 + 0.25 * (0.5 + 0.5 * np.sin(f * 37)), 0, 1)[..., None]
    return (np.asarray(dark, np.float32) * (1 - b) + np.asarray(light, np.float32) * b).astype(np.float32)


# ---- inlays ---------------------------------------------------------------------
def spike(cx, tip, base, half, bow=1.0):
    """Inside a point let into the wood: from `tip` (y) to `base`; `bow` < 1 bulges."""
    t = np.clip((Y - tip) / (base - tip), 0, None)
    d = half * t ** bow - np.abs(off(cx))
    slope = half / abs(base - tip)
    return np.where((t > 0) & (t <= 1), d / np.sqrt(1 + slope * slope), -1.0)


def lozenge(cx, cy, a, b):
    return (1 - np.abs(off(cx)) / a - np.abs(Y - cy) / b) * a * b / np.hypot(a, b)


def oval(cx, cy, a, b):
    q = np.hypot(off(cx) / a, (Y - cy) / b)
    return (1 - q) * min(a, b)


def needle(cx, cy, a, b):
    """A long lens, sharp at both ends."""
    return a * (1 - ((Y - cy) / b) ** 2) - np.abs(off(cx))


def nested(p, d, layers):
    """Colours one inside the other: (how far in, colour, made of)."""
    for deep, color, made in layers:
        p.put(cover(d - deep), color, made)


def ends(p, metal, kind="checks", light=IVORY, made=LACQUER, dark=(0.02, 0.02, 0.022)):
    """The rings every butt shares: at the joint, round the handle, over the end cap."""
    p.ring(2.5, 5, metal)
    for y in (330, 586, 700):
        p.band(y, metal, kind, dark, light, made)
    p.put(cover(Y - 712), dark)
    p.ring(709, 1.6, metal)


# ---- a dragon --------------------------------------------------------------------
class Relief:
    """Carved work: how high every place stands [mm], what it is, and how it is lit. Shapes are
    laid one over the other, each swelling from its own edge."""
    KINDS = ("ground", "cloud", "body", "belly", "flame", "horn", "claw", "mouth", "tongue", "eye", "pupil")

    def __init__(self):
        self.z = np.zeros((h, w), np.float32)
        self.kind = np.zeros((h, w), np.uint8)
        self.edge = np.zeros((h, w), np.float32)        # the cut round a shape
        self.tip = np.zeros((h, w), np.float32)         # how far along a lock

    def lay(self, shape, kind, swell=1.0, lift=0.0, cut=0.30, tip=None, grain=None, sit=0.5):
        """`shape`: an outline in mm. `swell`: how far in it goes on rising; `lift`: over what
        lies there, of whose height it keeps `sit`."""
        q = np.asarray(shape, float)
        kx, ky = w / ROUND, h / LONG
        pad = 6
        x0, y0 = int(q[:, 0].min() * kx) - pad, max(0, int(q[:, 1].min() * ky) - pad)
        x1, y1 = int(q[:, 0].max() * kx) + pad, min(h, int(q[:, 1].max() * ky) + pad)
        if y1 - y0 < 4 or x1 - x0 < 4:
            return
        im = Image.new("L", ((x1 - x0) * 3, (y1 - y0) * 3))
        ImageDraw.Draw(im).polygon([((a * kx - x0) * 3, (b * ky - y0) * 3) for a, b in q], fill=255)
        soft = np.asarray(im.resize((x1 - x0, y1 - y0), Image.BOX)).astype(np.float32) / 255
        on = soft > 0.5
        if not on.any():
            return
        near = distance_transform_edt(on, sampling=(1 / ky, 1 / kx)).astype(np.float32)
        t = np.clip(gaussian_filter(near, 1.1) / swell, 0, 1)
        up = swell * 0.75 * np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1))
        rows, cols = np.arange(y0, y1)[:, None], (np.arange(x0, x1) % w)[None]
        base = float(np.median(self.z[rows, cols][on])) * sit + lift
        z = up + base
        if grain is not None:
            z = z + grain((cols + 0.5) / kx, (rows + 0.5) / ky) * t
        far = distance_transform_edt(~on, sampling=(1 / ky, 1 / kx)).astype(np.float32)
        old = self.z[rows, cols]
        self.z[rows, cols] = np.where(on, z, old)
        e = self.edge[rows, cols]
        self.edge[rows, cols] = np.where(on, np.clip(1 - near / 0.16, 0, 1) * 0.7, np.maximum(e, np.clip(1 - far / cut, 0, 1) if cut else 0))
        k = self.kind[rows, cols]
        self.kind[rows, cols] = np.where(on, self.KINDS.index(kind), k)
        if tip is not None:
            a, b = np.asarray(tip[0], float), np.asarray(tip[1], float)
            d = (b - a) / max(np.dot(b - a, b - a), 1e-6)
            along = ((np.arange(x0, x1)[None] + 0.5) / kx - a[0]) * d[0] + ((rows + 0.5) / ky - a[1]) * d[1]
            self.tip[rows, cols] = np.where(on, np.clip(along, 0, 1), self.tip[rows, cols])
        else:
            self.tip[rows, cols] = np.where(on, 0, self.tip[rows, cols])

    def groove(self, points, r=0.22, deep=0.5):
        """A line cut into what is there."""
        c = curve(points)
        q = stroke(points, [r, r * 1.2, 0.05])
        kx, ky = w / ROUND, h / LONG
        x0, y0 = int(q[:, 0].min() * kx) - 6, int(q[:, 1].min() * ky) - 6
        x1, y1 = int(q[:, 0].max() * kx) + 6, int(q[:, 1].max() * ky) + 6
        im = Image.new("L", ((x1 - x0) * 3, (y1 - y0) * 3))
        ImageDraw.Draw(im).polygon([((a * kx - x0) * 3, (b * ky - y0) * 3) for a, b in q], fill=255)
        m = np.asarray(im.resize((x1 - x0, y1 - y0), Image.BOX).filter(ImageFilter.GaussianBlur(0.8))).astype(np.float32) / 255
        rows, cols = np.arange(y0, y1)[:, None] % h, (np.arange(x0, x1) % w)[None]
        self.z[rows, cols] -= deep * m
        self.edge[rows, cols] = np.maximum(self.edge[rows, cols], 0.75 * m)

    def light(self):
        """Lit from one side, dark where it lies deep: 0..1.5."""
        z = gaussian_filter(self.z, 0.7, mode=("nearest", "wrap"))
        gy, gx = np.gradient(z, LONG / h, ROUND / w)
        n = np.sqrt(1 + gx * gx + gy * gy)
        lamp = np.array([0.52, 0.42, 0.74])
        d = np.clip((gx * lamp[0] + gy * lamp[1] + lamp[2]) / n, 0, 1)
        half = lamp + np.array([0, 0, 1.0])
        half /= np.linalg.norm(half)
        s = np.clip((gx * half[0] + gy * half[1] + half[2]) / n, 0, 1) ** 26
        deep = np.zeros_like(z)
        for mm in (0.6, 1.6, 4.0):
            deep += np.clip((gaussian_filter(self.z, (mm * h / LONG, mm * w / ROUND), mode=("nearest", "wrap")) - self.z) / (mm * 0.9), 0, 1)
        return d, s, np.clip(1 - 0.75 * deep, 0.12, 1)


class Dragon:
    """Wound round the cue like one round the pillar of a temple. Its body is worked out from the
    nearest place on its spine, the rest are shapes hung on it."""

    def __init__(self, x0=21.0, y0=112.0, y1=556.0, turns=4.3, fat=9.4):
        t = np.linspace(0, 1, 5200)
        # straight behind the head, then round and round, and out along the cue at the tail
        pace = np.interp(t, [0, 0.05, 0.16, 0.80, 0.93, 1.0], [0.05, 0.25, 1.0, 1.0, 0.55, 0.25])
        pace = gaussian_filter(pace, 90, mode="nearest")
        turn = np.cumsum(pace)
        turn = turn / turn[-1]
        self.x = x0 + ROUND * turns * turn + 3.2 * np.sin(t * 2 * np.pi * 8.6) * np.clip(t * 8, 0, 1)
        self.y = y0 + (y1 - y0) * t + 5.0 * np.sin(t * 2 * np.pi * 6.4) * np.clip(t * 6, 0, 1) * np.clip((1 - t) * 5, 0, 1)
        dx, dy = np.gradient(self.x), np.gradient(self.y)
        step = np.hypot(dx, dy)
        self.s = np.concatenate([[0], np.cumsum(np.hypot(np.diff(self.x), np.diff(self.y)))])
        self.long = self.s[-1]
        self.dx, self.dy = dx / step, dy / step
        self.nx, self.ny = -self.dy, self.dx
        self.fat = fat
        gx, gy = np.broadcast_to(X, (h, w)), np.broadcast_to(Y, (h, w))
        pts = np.concatenate([np.stack([self.x % ROUND + k, self.y], 1) for k in np.arange(-1, 2) * ROUND])
        dist, i = cKDTree(pts).query(np.stack([gx.ravel(), gy.ravel()], 1), distance_upper_bound=16, workers=-1)
        far = ~np.isfinite(dist)
        i[far] = 0
        px, py = pts[i, 0], pts[i, 1]
        i = i % len(t)
        lay = lambda v, out: np.where(far, out, v).reshape(h, w).astype(np.float32)
        self.at = lay(self.s[i], 0)
        self.off = lay((gx.ravel() - px) * self.nx[i] + (gy.ravel() - py) * self.ny[i], 99)
        self.along = lay((gx.ravel() - px) * self.dx[i] + (gy.ravel() - py) * self.dy[i], 99)      # (beyond the ends)

    def wide(self, s):
        """Half its width there: a neck, the chest, the loins, a long tail."""
        t = np.asarray(s) / self.long
        return self.fat * np.interp(t, [0, 0.04, 0.10, 0.17, 0.30, 0.46, 0.56, 0.74, 0.90, 1.0], [0.66, 0.68, 0.84, 1.0, 0.92, 0.88, 0.94, 0.62, 0.30, 0.10])

    def frame(self, t, side=0.0):
        k = min(int(np.searchsorted(self.s, t * self.long)), len(self.x) - 1)
        q = side * self.wide(self.s[k])
        o = np.array([self.x[k] + self.nx[k] * q, self.y[k] + self.ny[k] * q])
        return o, np.array([self.dx[k], self.dy[k]]), np.array([self.nx[k], self.ny[k]])

    # the parts, onto a relief
    def carve(self, r, clouds=7):
        self.sky(r, clouds)
        self.tail(r, ((-1.0, 0.72), (1.0, 0.72)))
        self.comb(r)
        for t, side, way in ((0.150, -1, -1), (0.590, -1, 1)):       # the far legs, behind the body
            self.leg(r, t, side, way, 0.86)
        self.body(r)
        for t, side, way in ((0.205, -1, -1), (0.535, -1, 1)):
            self.leg(r, t, side, way, 1.0, True)
        self.tail(r, ((-0.62, 0.90), (0.62, 0.90), (0.0, 1.12)))
        self.head(r)

    def body(self, r):
        half = self.wide(self.at)
        t = self.off / np.maximum(half, 0.2)
        on = (np.abs(self.along) < 0.4) & (np.abs(t) < 1)
        dome = half * 0.62 * np.sqrt(np.clip(1 - t * t, 0, 1))
        # scales in rows, smaller where it is thin; each lies over the next one behind
        n = 7.0                                      # across
        size = half * 2 / n
        run = np.interp(self.at, self.s, np.concatenate([[0], np.cumsum(np.diff(self.s) / (self.wide(self.s[1:]) * 2 / n * 0.80))]))
        best = np.full((h, w), -1.0, np.float32)
        for k in range(3):
            row = np.floor(run) - 1 + k
            c = t * n / 2 - 0.5 * (row % 2)
            u, v = c - np.round(c), run - row
            q = np.hypot(u / 0.58, np.clip(v, 0, None) / 1.62)
            hit = (q < 1) & (v >= 0) & (best < 0)
            best = np.where(hit, 1 - q, best)
            ridge = np.where(hit, np.clip(1 - np.abs(u) / 0.10, 0, 1) * np.clip(1 - v / 1.1, 0, 1), 0) if k == 0 else np.where(hit, np.clip(1 - np.abs(u) / 0.10, 0, 1) * np.clip(1 - v / 1.1, 0, 1), ridge)
        best = np.clip(best, 0, 1)
        scale = size * (0.42 * np.clip(best / 0.30, 0, 1) ** 0.7 - 0.10 * best + 0.07 * ridge)
        plate = (self.at / (size * 1.15)) % 1
        belly = t < -0.52
        plates = size * 0.42 * np.clip(plate / 0.80, 0, 1) ** 0.8 * np.clip((1 - plate) / 0.14, 0, 1)
        z = dome + np.where(belly, plates, scale)
        r.edge = np.where(on, np.maximum(np.clip(1 - (1 - np.abs(t)) * half / 0.22, 0, 1), np.clip(1 - np.abs(t + 0.52) * half / 0.20, 0, 1)), np.maximum(r.edge, np.clip(1 - (np.abs(t) - 1) * half / 0.35, 0, 1) * (np.abs(self.along) < 0.4)))
        cutline = np.where(belly, np.clip(1 - np.minimum(plate, 1 - plate) / 0.10, 0, 1), np.clip(1 - best / 0.13, 0, 1))
        r.edge = np.where(on, np.maximum(r.edge, 0.85 * cutline), r.edge)
        r.z = np.where(on, z + 0.8, r.z)
        r.kind = np.where(on, np.where(belly, 3, 2), r.kind).astype(np.uint8)
        r.tip = np.where(on, 0.5 + 0.5 * t, r.tip)

    def comb(self, r):
        """Flames down its back, the longer ones over the chest."""
        s, k = 10.0, 0
        while s < self.long - 8:
            half = float(self.wide(s))
            o, a, n = self.frame(s / self.long, 0.80)
            tall = half * (0.98 if k % 2 else 0.74) + 0.6
            lean = half * 1.05 + 1.2
            r.lay(stroke([o - a * 0.5, o + n * tall * 0.50 + a * lean * 0.18, o + n * tall * 0.88 + a * lean * 0.75, o + n * tall * 0.98 + a * lean * 1.45], [half * 0.36, half * 0.30, half * 0.15, 0.04]),
                "flame", 0.9, 0.2, tip=(o, o + n * tall + a * lean))
            s += half * 0.62 + 0.4
            k += 1

    def lock(self, r, points, fat, kind="flame", lift=0.5):
        """A lock of hair or of fire, with a hair's line down it."""
        r.lay(stroke(points, [fat * 0.75, fat, fat * 0.62, 0.05]), kind, fat * 0.9, lift, tip=(points[0], points[-1]))
        if fat > 0.75:
            p = np.asarray(points, float)
            r.groove(p[:-1] * 0.8 + p[1:] * 0.2, 0.10, 0.25)

    def tail(self, r, locks):
        o, a, n = self.frame(0.992)
        m = lambda q: o + a * q[0] + n * q[1]
        for side, long in locks:
            pts = [(-7, side * 0.6), (1, side * 4.2), (10, side * 5.6 + 0.8), (19 * long, side * 3.0 - 1.4), (28 * long, side * 5.4 + 1.6)]
            self.lock(r, [m(q) for q in pts], 1.9, lift=0.6)

    def leg(self, r, t, side, way, size, near=False):
        """Thigh, shank and a foot with four talons; fire streams from the joint."""
        o, a, n = self.frame(t, 0.35 * side if near else 0.75 * side)
        k = size * self.fat / 9.4
        m = lambda q: o + a * q[0] * k * -way + n * side * q[1] * k
        for q in ([(-3, 7), (-8, 8.0), (-13, 6.0), (-19, 8.6)], [(-2, 9), (-7, 11.2), (-12, 10.0), (-17, 13.0)], [(-1, 11), (-5, 14.0), (-9, 14.2), (-13, 17.5)]):
            self.lock(r, [m(p) for p in q], 1.25 * k, lift=0.4)
        sit = 0.85 if near else 0.5
        foot = np.array([10.4, 15.2])
        # the toes, a talon on each
        for ang, long in ((-2.35, 0.80), (-0.42, 1.0), (0.18, 1.06), (0.80, 0.96)):
            c, s = np.cos(ang + 0.45), np.sin(ang + 0.45)
            f = lambda u, v: m(foot + np.array([c * u - s * v, s * u + c * v]) * long)
            r.lay(stroke([f(4.8, 0.9), f(6.6, 0.7), f(8.4, -0.5), f(9.4, -2.2)], [0.85 * k, 0.80 * k, 0.45 * k, 0.04]), "claw", 0.7, 0.5)
            r.lay(stroke([f(-0.6, 0), f(2.0, 0.9), f(4.0, 1.2), f(5.8, 0.7)], [1.35 * k, 1.15 * k, 1.25 * k, 0.75 * k]), "body", 1.0, 0.7, grain=hide)
            r.groove([f(2.4, 0.1), f(2.6, 1.0), f(2.4, 1.9)], 0.12, 0.3)
        r.lay(stroke([m((3.0, -4.6)), m((0.6, 0.6)), m((-1.6, 5.0)), m((-1.4, 9.2)), m((3.4, 12.0)), m((7.6, 13.6)), m((11.2, 15.6))], [2.2 * k, 4.9 * k, 4.2 * k, 2.9 * k, 2.1 * k, 1.75 * k, 1.9 * k]), "body", 2.8 * k, 0.6, grain=hide, sit=sit)
        r.groove([m((2.2, 3.0)), m((2.6, 6.4)), m((1.0, 9.0))], 0.16, 0.45)
        r.groove([m((3.0, 10.4)), m((5.6, 12.0)), m((8.6, 12.7))], 0.14, 0.4)

    def head(self, r, size=1.30):
        o, a, n = self.frame(0.004)
        m = lambda q: o + a * q[0] * size + n * q[1] * size
        M = lambda pts: [m(q) for q in pts]
        z = size
        lock = lambda pts, fat, kind="flame", lift=0.5: self.lock(r, M(pts), fat * z, kind, lift)
        # the mane, from the back to the front
        for q, fat in (([(6, 7), (13, 10.4), (21, 9.2), (29, 11.8), (36, 10.4)], 1.35), ([(6, -5), (12, -9.0), (20, -8.8), (27, -12.2), (34, -11.4)], 1.35),
                       ([(7, 5), (15, 7.6), (23, 5.8), (31, 8.0), (39, 6.2)], 1.45), ([(7, -3), (15, -5.8), (23, -4.8), (31, -7.8), (38, -6.4)], 1.45),
                       ([(7, 2), (16, 3.6), (24, 1.2), (33, 3.2), (42, 0.6)], 1.55), ([(7, 0), (16, -1.8), (24, -1.4), (32, -3.8), (40, -2.6)], 1.45),
                       ([(3, -6), (8, -10.4), (15, -12.0), (20, -15.2), (26, -14.8)], 1.25), ([(-1, -7), (3, -11.8), (9, -14.2), (13, -17.4), (18, -17.6)], 1.10)):
            lock(q, fat)
        # far horn, near horn
        for q, fat in (([(1, 8), (7, 11.8), (15, 12.6), (24, 15.2)], 1.05), ([(9.5, 12.0), (12, 14.6), (16, 16.4)], 0.7)):
            r.lay(stroke(M([(x + 3.5, y + 1.2) for x, y in q]), [fat * z, fat * 0.8 * z, fat * 0.5 * z, 0.1]), "horn", 0.9, 0.3)
        # the mouth: dark, the tongue in it, the teeth
        r.lay(curve(M([(-23.6, 2.6), (-16, 3.4), (-7, 0.0), (-4.4, -3.0), (-10, -5.6), (-18, -6.0), (-20.6, -4.0), (-17.0, -1.2), (-23.6, 2.6)])), "mouth", 0.4, 0.0)
        r.lay(stroke(M([(-7, -2.8), (-12, -3.0), (-17, -1.2), (-21.5, -1.8), (-25.5, 0.8), (-28.4, 0.0)]), [1.1 * z, 1.3 * z, 1.05 * z, 0.7 * z, 0.35 * z, 0.05]), "tongue", 0.9, 0.3)
        for x, y, long in ((-17.6, 2.4, 2.4), (-15.2, 2.1, 2.1), (-12.9, 1.4, 2.0), (-10.7, 0.3, 1.8)):
            r.lay(stroke(M([(x, y + 0.8), (x + 0.1, y - long * 0.5), (x + 0.5, y - long)]), [0.72 * z, 0.5 * z, 0.05]), "claw", 0.5, 0.6)
        for x, y, long in ((-16.4, -5.2, 2.1), (-14.0, -5.2, 2.0), (-11.6, -4.8, 1.8), (-9.4, -4.2, 1.5)):
            r.lay(stroke(M([(x, y - 0.8), (x + 0.1, y + long * 0.5), (x + 0.5, y + long)]), [0.68 * z, 0.48 * z, 0.05]), "claw", 0.5, 0.6)
        # the beard under the jaw
        for q, fat in (([(-6, -8), (-3.6, -12), (1, -14.6), (4, -18.4)], 0.95), ([(-10, -8.6), (-8.4, -12.4), (-4.2, -15.0), (-2.4, -19.0)], 1.0), ([(-14, -8.4), (-13.4, -12.2), (-9.6, -14.6), (-8.8, -18.4)], 0.95), ([(-17.6, -7.6), (-18.0, -11.0), (-15.0, -13.4), (-15.4, -16.6)], 0.85)):
            lock(q, fat, lift=0.4)
        # the lower jaw
        r.lay(curve(M([(3.0, -4.0), (-3.2, -3.2), (-7.4, -4.4), (-12.4, -5.6), (-16.6, -5.4), (-19.4, -3.4), (-21.6, -3.6), (-22.2, -5.8), (-20.6, -8.0), (-16.4, -9.0), (-10.4, -9.4), (-4.4, -9.4), (1.6, -8.8), (5.0, -6.4), (3.0, -4.0)])), "body", 2.0, 0.8)
        r.groove(M([(-19.0, -5.4), (-14.6, -7.0), (-8.6, -6.6), (-3.4, -5.6)]), 0.18, 0.5)
        r.lay(stroke(M([(-19.6, -5.0), (-20.2, -2.2), (-19.4, 1.2)]), [1.0 * z, 0.72 * z, 0.05]), "claw", 0.7, 0.8)
        # skull and upper jaw in one
        r.lay(curve(M([(15, 5.6), (9, 8.0), (3, 9.4), (-3, 9.6), (-7.4, 8.4), (-10.4, 6.0), (-14.0, 5.2), (-17.6, 5.8), (-20.6, 8.0), (-23.8, 8.6), (-26.6, 6.8), (-27.0, 4.0), (-25.2, 2.0), (-22.4, 1.4),
            (-19.0, 2.4), (-15.4, 2.4), (-11.4, 0.8), (-7.6, -1.6), (-4.6, -3.6), (-0.4, -6.2), (5.6, -7.4), (13, -5.4), (16.5, 0.0), (15, 5.6)])), "body", 4.6, 1.2, grain=hide)
        r.lay(stroke(M([(-22.8, 2.6), (-22.6, -0.6), (-21.2, -3.6)]), [1.15 * z, 0.85 * z, 0.05]), "claw", 0.8, 0.9)
        for q in ([(-23.0, 3.6), (-29.0, 4.0), (-32.6, 8.4), (-29.4, 13.0), (-23.0, 13.2), (-17.0, 11.4), (-12.0, 13.6)], [(-22.0, 3.0), (-26.4, -1.4), (-30.4, -5.6), (-29.4, -11.4), (-24.0, -13.6), (-19.6, -17.6), (-21.0, -21.6)]):
            r.lay(stroke(M(q), [0.85 * z, 0.74 * z, 0.62 * z, 0.52 * z, 0.42 * z, 0.30 * z, 0.05]), "horn", 0.6, 0.8, cut=0.25)
        # lip, nose, the folds over it
        r.lay(stroke(M([(-25.6, 2.6), (-22.0, 2.2), (-18.6, 3.4), (-14.8, 3.2), (-10.8, 1.6), (-7.0, -0.8), (-4.4, -3.0)]), [0.7 * z, 0.95 * z, 0.85 * z, 0.85 * z, 0.8 * z, 0.7 * z, 0.3 * z]), "belly", 0.8, 0.9)
        r.lay(stroke(M([(-19.4, 5.0), (-20.4, 7.4), (-23.2, 8.2), (-25.4, 6.4), (-24.4, 4.6), (-22.6, 5.0)]), [0.5 * z, 1.05 * z, 1.15 * z, 1.05 * z, 0.8 * z, 0.35 * z]), "body", 1.0, 1.3)
        r.lay(oval_at(m, -22.7, 6.1, 0.95, 0.65), "mouth", 0.3, 0.1)
        for x in (-17.6, -15.4, -13.2):
            r.groove(M([(x + 0.3, 5.3), (x - 0.7, 4.5), (x + 0.1, 3.8)]), 0.17, 0.5)
        # the cheek: curls, and a fin of three points behind the jaw
        for q, fat in (([(9, 4.4), (14, 5.4), (19, 4.2), (25, 6.0)], 1.35), ([(1, -6.0), (5, -8.4), (9, -8.6), (13, -11.0)], 1.15), ([(9, 2.2), (15, 2.4), (20, 0.8), (27, 2.0)], 1.45), ([(8, -4.4), (13, -6.6), (18, -6.0), (24, -8.4)], 1.35), ([(9, -1.8), (15, -3.0), (20, -1.8), (27, -3.8)], 1.45),
                       ([(3, -4.6), (8, -6.0), (12, -5.0), (17, -6.8)], 1.25), ([(4, 1.8), (10, 2.6), (14, 1.2), (19, 2.4)], 1.30), ([(4, -1.6), (9, -2.4), (14, -1.0), (20, -2.6)], 1.35)):
            lock(q, fat, lift=0.9)
        r.lay(stroke(M([(1.6, -5.0), (4.8, -2.4), (4.4, 1.6), (1.0, 3.0), (-1.6, 0.8), (-0.6, -1.8), (1.4, -1.4)]), [0.3 * z, 0.85 * z, 1.05 * z, 1.05 * z, 0.95 * z, 0.75 * z, 0.35 * z]), "body", 1.0, 1.1)
        r.groove(M([(-3.4, -1.8), (-3.6, 0.6), (-5.4, 2.0)]), 0.17, 0.5)
        r.groove(M([(-5.4, -0.8), (-6.0, 1.0), (-8.0, 2.2)]), 0.17, 0.5)
        # the ear, the near horn with its branch
        r.lay(curve(M([(3.4, 5.4), (6.0, 8.6), (11.0, 9.8), (15.4, 8.6), (11.4, 6.0), (7.4, 4.4), (3.4, 5.4)])), "body", 1.2, 1.0)
        r.lay(stroke(M([(5.6, 6.2), (9.0, 7.6), (13.0, 8.4)]), [0.3 * z, 0.65 * z, 0.05]), "mouth", 0.3, 0.1)
        r.lay(stroke(M([(8.4, 11.4), (11.4, 14.2), (16.4, 15.2)]), [0.95 * z, 0.7 * z, 0.06]), "horn", 0.9, 0.9)
        r.lay(stroke(M([(0.0, 8.0), (3.6, 10.8), (9.4, 12.0), (16.0, 11.4), (22.4, 11.8), (28.4, 14.6)]), [1.7 * z, 1.45 * z, 1.25 * z, 1.0 * z, 0.7 * z, 0.06]), "horn", 1.4, 1.0)
        for x, y in ((2.8, 10.2), (4.6, 11.0), (6.6, 11.5)):
            r.groove(M([(x - 0.7, y + 1.3), (x + 0.2, y), (x + 0.3, y - 1.3)]), 0.14, 0.4)
        # the eye glares from under a burning brow
        r.lay(stroke(M([(-10.4, 3.0), (-8.0, 5.0), (-5.0, 5.6), (-2.2, 5.0), (-0.6, 3.6)]), [0.4 * z, 1.7 * z, 2.0 * z, 1.5 * z, 0.3 * z]), "mouth", 0.5, 0.5)
        r.lay(oval_at(m, -6.1, 4.7, 1.75, 1.45), "eye", 1.4, 1.2)
        r.lay(oval_at(m, -6.9, 4.6, 0.55, 0.80), "pupil", 0.4, 0.9)
        r.lay(stroke(M([(-10.0, 2.8), (-7.0, 2.4), (-4.0, 2.7), (-1.4, 4.0)]), [0.3 * z, 0.70 * z, 0.75 * z, 0.3 * z]), "body", 0.8, 1.2)
        for q, fat in (([(-4.0, 8.2), (-1.0, 11.6), (3.4, 12.6), (6.4, 15.4)], 0.95), ([(-7.0, 7.8), (-5.6, 11.4), (-1.8, 13.4), (0.6, 16.4)], 0.95), ([(-9.4, 6.6), (-10.0, 10.0), (-7.4, 12.6), (-6.6, 15.6)], 0.85)):
            lock(q, fat, lift=0.8)
        r.lay(stroke(M([(-12.2, 3.0), (-10.0, 5.0), (-6.6, 6.7), (-2.6, 7.6), (1.6, 7.4)]), [0.7 * z, 1.30 * z, 1.55 * z, 1.30 * z, 0.3 * z]), "body", 1.3, 1.5)
        r.groove(M([(-10.2, 5.4), (-6.8, 7.2), (-2.6, 8.0)]), 0.13, 0.35)

    def sky(self, r, seed):
        """Clouds of curls between its coils, thin and low."""
        g = np.random.default_rng(seed)
        clear = distance_transform_edt(np.tile((np.abs(self.off) > self.wide(self.at) * 1.7) | (np.abs(self.along) > 14), (1, 3))[::8, ::8]) * 8 * ROUND / w
        clear = clear[:, clear.shape[1] // 3: 2 * clear.shape[1] // 3]
        o, a, n = self.frame(0.004)
        taken = [(o + a * u, 24.0) for u in (-34, -12, 10, 32)]
        for _ in range(900):
            c = np.array([g.uniform(0, ROUND), g.uniform(14, 700)])
            if clear[min(int(c[1] / LONG * h / 8), clear.shape[0] - 1), min(int(c[0] / ROUND * w / 8), clear.shape[1] - 1)] < 5.5:
                continue
            if any(np.hypot((c[0] - q[0] + ROUND / 2) % ROUND - ROUND / 2, c[1] - q[1]) < d for q, d in taken):
                continue
            taken.append((c, 21.0))
            way, big, turn = g.choice([-1, 1]), g.uniform(0.70, 1.20), g.uniform(-0.35, 0.35)
            m = lambda u, v: c + np.array([(v * np.cos(turn) + u * np.sin(turn)) * way, u * np.cos(turn) - v * np.sin(turn)]) * big
            curls = [(0, 0, g.uniform(3.6, 4.8), 1), (g.uniform(5.6, 6.8), 1.2, g.uniform(2.4, 3.6), 1), (-g.uniform(5.0, 6.0), 1.4, g.uniform(2.0, 3.0), -1)][:g.integers(1, 4)]
            for u, v, s, e in curls:
                pts = [m(u + e * np.cos(q) * s * (1 - q / 9.4), v + np.sin(q) * s * (1 - q / 9.4)) for q in np.linspace(-0.6, 7.6, 15)]
                r.lay(stroke(pts, [0.12, 0.62, 0.62, 0.5, 0.36], 5), "cloud", 0.5, 0.0, cut=0.0)
            e = g.uniform(0.7, 1.35)
            r.lay(stroke([m(-9 * e, -1.6), m(-2, -3.9), m(6, -2.9), m(14 * e, -4.0), m(21 * e, -2.2)], [0.08, 0.6, 0.62, 0.4, 0.05]), "cloud", 0.5, 0.0, cut=0.0)
            if g.uniform() < 0.7:
                r.lay(stroke([m(-3, -5.8), m(4, -5.3), m(10 * e, -6.2), m(16 * e, -5.0)], [0.06, 0.45, 0.4, 0.05]), "cloud", 0.4, 0.0, cut=0.0)


def hide(x, y):
    """Small scales for legs and cheeks, lying the way of the cue."""
    b, a = x * 5 / ROUND * 12, y / 1.15                  # (as many as go round without a seam)
    best = np.zeros(np.broadcast(x, y).shape, np.float32)
    for k in range(3):
        row = np.floor(a) - 1 + k
        c = b - 0.5 * (row % 2)
        q = np.hypot((c - np.round(c)) / 0.60, np.clip(a - row, 0, None) / 1.55)
        best = np.where((best == 0) & (q < 1) & (a >= row), 1 - q, best)
    return 0.26 * np.clip(best / 0.35, 0, 1) - 0.13


def oval_at(m, x, y, a, b):
    return [m((x + a * np.cos(q), y + b * np.sin(q))) for q in np.linspace(0, 2 * np.pi, 28, endpoint=False)]


def stroke(points, radii, n=12):
    """The outline of a stroke through the points, its half width going through `radii`."""
    c = curve(points, n)
    g = np.gradient(c, axis=0)
    g /= np.linalg.norm(g, axis=1)[:, None] + 1e-9
    r = np.interp(np.linspace(0, 1, len(c)), np.linspace(0, 1, len(radii)), radii)[:, None]
    m = np.stack([-g[:, 1], g[:, 0]], 1)
    end = c[0] - g[0] * r[0] * 0.6              # a blunt root
    return np.concatenate([[end], c + m * r, (c - m * r)[::-1]])


def draw(paint):
    """A mask from a function that draws with PIL, in mm, laid three times round the cue."""
    im = Image.new("L", (w, h))
    d = ImageDraw.Draw(im)
    for lap in (-3, -2, -1, 0, 1):
        def to(pts):
            return [((q[0] + lap * ROUND) / ROUND * w, q[1] / LONG * h) for q in pts]
        paint(d, to)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(0.7))).astype(np.float32) / 255


def curve(points, n=14):
    """Smooth through the points (Catmull-Rom)."""
    p = [np.asarray(q, float) for q in points]
    p = [2 * p[0] - p[1], *p, 2 * p[-1] - p[-2]]
    out = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [p[-2]])


def tapered(points, r0, r1, n=14, power=1.0):
    """The outline of a stroke that thins out."""
    c = curve(points, n)
    g = np.gradient(c, axis=0)
    g /= np.linalg.norm(g, axis=1)[:, None] + 1e-9
    t = np.linspace(0, 1, len(c)) ** power
    r = (r0 + (r1 - r0) * t)[:, None]
    m = np.stack([-g[:, 1], g[:, 0]], 1)
    return np.concatenate([c + m * r, (c - m * r)[::-1]])


def filled(shapes):
    return draw(lambda d, to: [d.polygon([tuple(q) for q in to(s)], fill=255) for s in shapes])


def grown(mask, mm):
    """The mask, thicker by about so much."""
    s = mm / ROUND * w
    return np.clip(gaussian_filter(mask, s, mode=("nearest", "wrap")) * 5.5, 0, 1)


def ramp(t, stops):
    at = [s[0] for s in stops]
    return np.stack([np.interp(t, at, [s[1][i] for s in stops]) for i in range(3)], -1).astype(np.float32)


# ---- the cues --------------------------------------------------------------------
BLACK = (0.020, 0.018, 0.020)
CARVED = ("carved",)


def lagoon():
    c, a = resin(11, [rgb("06232c"), rgb("0a5f66"), rgb("14a39a"), rgb("0b6f78"), rgb("0a3a4c")], 7.0, rgb("8ff0df"))
    p = Butt(c)
    p.a[:] = a
    p.put(cover(np.minimum(Y - 334, 582 - Y)), ebony())
    for k in range(4):                               # long points up the forearm, small ones between
        nested(p, spike(k * ROUND / 4, 40, 326, 6.8), [(0, IVORY, LACQUER), (0.7, BLACK, LACQUER), (1.5, rgb("0c0d10"), LACQUER)])
        nested(p, spike((k + 0.5) * ROUND / 4, 190, 326, 5.2), [(0, SILVER, METAL), (0.6, BLACK, LACQUER)])
    for k in range(3):                               # windows in the sleeve
        nested(p, needle((k + 0.5) * ROUND / 3, 643, 7.5, 42), [(0, IVORY, LACQUER), (0.9, BLACK, LACQUER), (4.0, pearl(), PEARL)])
    c2, a2 = resin(23, [rgb("06232c"), rgb("0a5f66"), rgb("14a39a"), rgb("0a3a4c")], 6.0, rgb("8ff0df"))
    m = cover(np.minimum(np.minimum(Y - 336, 580 - Y), needle(0, 458, 11, 118)))
    p.put(m, c2)
    ends(p, SILVER, "lozenges")
    return p, "maple", SILVER


def amethyst():
    c, a = resin(31, [rgb("0b0612"), rgb("2a0f4a"), rgb("6a2aa0"), rgb("c79be8"), rgb("3a1466"), rgb("120820")], 8.5, rgb("f0c768"))
    p = Butt(c)
    p.a[:] = a
    ends(p, GOLD, "steps", GOLD, METAL)
    for y in (24, 306):
        p.ring(y, 0.8, GOLD)
    return p, "carbon", GOLD


def lava():
    c, a = resin(47, [rgb("090505"), rgb("1a0806"), rgb("7a1406"), rgb("f0600c"), rgb("5a0c06"), rgb("0c0606")], 8.0, rgb("ffd070"))
    p = Butt(c)
    p.a[:] = a
    p.put(HANDLE, leather(5, (0.035, 0.030, 0.030)), MATTE)
    ends(p, SILVER, "checks", rgb("e2560e"))
    return p, "carbon", SILVER


def leather(seed, color):
    """Stacked leather, pressed: small cells."""
    n = noise(seed, 0.55, 0.65)
    return np.clip(np.asarray(color, np.float32) * (1 + 0.55 * np.clip(n, -1.4, 1.4))[..., None], 0, 1)


def carved_dragon(clouds):
    r = Relief()
    dr = Dragon()
    dr.carve(r, clouds)
    return r, dr


def dragon():
    """Cut into red lacquer and gilded, like the pillars of a temple; what burns, burns."""
    p = Butt(np.clip(np.array([0.085, 0.006, 0.006]) * (1 + 0.25 * noise(33, 6, 14))[..., None], 0, 1))
    r, dr = carved_dragon(7)
    d, s, deep = r.light()
    v = np.clip((1.22 * d - 0.24) * deep, 0, 1.2)             # (what lies flat is 0.66)
    gold = [(0, (0.10, 0.018, 0.006)), (0.30, (0.36, 0.115, 0.018)), (0.58, (0.76, 0.42, 0.085)), (0.82, (0.96, 0.70, 0.24)), (1.05, (1.0, 0.90, 0.56))]
    pale = [(0, (0.14, 0.035, 0.010)), (0.35, (0.50, 0.24, 0.060)), (0.65, (0.92, 0.68, 0.28)), (1.05, (1.0, 0.95, 0.72))]
    root = [(0, (0.09, 0.004, 0.004)), (0.40, (0.42, 0.030, 0.012)), (0.75, (0.80, 0.12, 0.020)), (1.05, (1.0, 0.36, 0.08))]
    ivory = [(0, (0.20, 0.10, 0.05)), (0.45, (0.70, 0.58, 0.40)), (1.0, (1.0, 0.96, 0.86))]
    cloud = [(0, (0.10, 0.008, 0.006)), (0.55, (0.34, 0.075, 0.018)), (1.0, (0.62, 0.24, 0.050))]
    k = lambda name: (r.kind == Relief.KINDS.index(name)).astype(np.float32)
    burn = np.clip(r.tip * 1.25 - 0.15, 0, 1)[..., None]
    fire = ramp(v, root) * (1 - burn) + ramp(v, pale) * burn
    for name, color in (("cloud", ramp(v, cloud)), ("body", ramp(v, gold)), ("belly", ramp(v, pale)), ("flame", fire), ("horn", ramp(v, pale)), ("claw", ramp(v, ivory)),
            ("mouth", ramp(v, [(0, (0.03, 0, 0)), (1, (0.22, 0.012, 0.010))])), ("tongue", ramp(v, [(0, (0.20, 0.0, 0.0)), (0.6, (0.72, 0.06, 0.03)), (1.05, (1.0, 0.32, 0.18))])),
            ("eye", ramp(v, [(0, (0.50, 0.30, 0.05)), (0.6, (1.0, 0.74, 0.16)), (1, (1.0, 0.96, 0.66))])), ("pupil", np.zeros((h, w, 3), np.float32) + 0.01)):
        p.put(gaussian_filter(k(name), 0.45, mode=("nearest", "wrap")), color)
    lit = np.isin(r.kind, [Relief.KINDS.index(q) for q in ("body", "belly", "flame", "horn", "claw")])
    p.c += (s * deep * lit * 0.55)[..., None] * np.array([1.0, 0.86, 0.52], np.float32)
    p.c *= (1 - 0.80 * np.clip(r.edge, 0, 1) * (r.kind != 1))[..., None]
    # the pearl it is after, burning
    o, a, n = dr.frame(0.004)
    c = o - a * 54 + n * 2
    u, y = off(c[0] % ROUND), Y - c[1]
    q = np.hypot(u, y)
    p.put(np.clip(np.exp(-((q - 5.6) / 4.2) ** 2) * (q > 5.6), 0, 1) * 0.75, (0.86, 0.20, 0.02))
    p.put(cover(6.5 - q), (0.72, 0.42, 0.10))
    p.put(cover(5.7 - q), (0.03, 0.0, 0.0))
    p.put(cover(5.3 - q), np.clip(pearl(90) * 0.45 + np.array([0.50, 0.47, 0.42]), 0, 1) * np.clip(1.05 - 0.5 * np.hypot(u + 1.6, y + 1.6) / 6, 0, 1)[..., None], PEARL)
    ends(p, GOLD, "lozenges", GOLD, METAL)
    p.c = np.clip(p.c, 0, 1)
    return p, "maple", GOLD


def carved():
    """The same dragon cut into pale maple and smoked: dark in the depths, bare wood on top."""
    p = Butt(maple(60))
    r, dr = carved_dragon(19)
    d, s, deep = r.light()
    on = gaussian_filter((r.kind > 0).astype(np.float32), 0.6, mode=("nearest", "wrap"))
    v = np.clip((0.10 + 1.0 * d) * deep ** 1.3, 0, 1.1)
    smoke = [(0, (0.055, 0.022, 0.010)), (0.35, (0.24, 0.105, 0.045)), (0.62, (0.60, 0.37, 0.19)), (0.90, (0.90, 0.72, 0.48)), (1.1, (1.0, 0.88, 0.66))]
    grain = (p.c / np.array([0.86, 0.70, 0.48])).astype(np.float32)
    low = (r.kind == 1)
    # the ground round it burnt brown, fading out
    near = np.clip(gaussian_filter((r.kind > 1).astype(np.float32), (4.0 * h / LONG, 4.0 * w / ROUND), mode=("nearest", "wrap")) * 1.9, 0, 1)
    p.c = p.c * (1 - 0.80 * near[..., None] * np.array([0.72, 0.88, 0.97], np.float32))
    p.put(on, np.clip(ramp(v, smoke) * (0.7 + 0.3 * grain), 0, 1) * np.where(low, 0.75, 1.0)[..., None])
    dark = np.isin(r.kind, [Relief.KINDS.index(q) for q in ("mouth", "pupil")])
    p.c *= (1 - 0.85 * gaussian_filter(dark.astype(np.float32), 0.5))[..., None]
    p.c *= (1 - 0.88 * np.clip(r.edge, 0, 1) * (r.kind != 1))[..., None]
    p.c = np.clip(p.c, 0, 1)
    ends(p, SILVER, "checks", (0.86, 0.72, 0.50), LACQUER, (0.10, 0.045, 0.020))
    return p, "maple", SILVER


def abalone():
    """Black, with feathers of abalone and white checks."""
    p = Butt(BLACK)
    shell = pearl()
    for row, (y, long, n) in enumerate(((66, 62, 5), (150, 74, 5), (244, 74, 5), (392, 60, 6), (458, 60, 6), (524, 60, 6), (640, 52, 6))):
        for k in range(n):
            cx = (k + 0.5 * (row % 2)) * ROUND / n
            bend = 4.6 * np.sin((Y - y) / long * np.pi * 1.1)
            d = np.where(np.abs(Y - y) < long * 0.66, 4.3 * (1 - ((Y - y) / (long * 0.66)) ** 2) - np.abs(off(cx) - bend), -1)
            barb = (np.abs(((Y - y) - np.abs(off(cx) - bend) * 1.7) / 4.4 % 1 - 0.5) - 0.40) * 4.4
            d = np.minimum(np.minimum(d, 0.0 - barb), np.abs(off(cx) - bend) - 0.22)
            p.put(cover(d), shell, PEARL)
    ends(p, SILVER, "checks", IVORY)
    return p, "carbon", SILVER


def royal():
    """Ebony points with abalone in them, edged in ivory and gold."""
    p = Butt(wood(80, (0.13, 0.055, 0.028), (0.36, 0.17, 0.085), 1.0, 0.6))
    shell = pearl(84)
    p.put(cover(np.minimum(Y - 334, 582 - Y)), ebony(82))
    for k in range(4):
        c = k * ROUND / 4
        nested(p, spike(c, 26, 326, 8.6), [(0, IVORY, LACQUER), (0.7, BLACK, LACQUER), (2.1, GOLD, METAL), (2.6, shell, PEARL)])
        nested(p, spike(c + ROUND / 8, 178, 326, 6.0), [(0, GOLD, METAL), (0.5, ebony(83), LACQUER)])
        nested(p, lozenge(c + ROUND / 8, 156, 2.6, 8.5), [(0, IVORY, LACQUER)])
        nested(p, lozenge(c + ROUND / 8, 262, 2.0, 7.0), [(0, IVORY, LACQUER)])
        nested(p, needle(c + ROUND / 8, 458, 3.0, 70), [(0, GOLD, METAL), (0.5, shell, PEARL)])
        for y in (372, 544):
            nested(p, lozenge(c + ROUND / 8, y, 2.4, 8), [(0, IVORY, LACQUER)])
        nested(p, oval(c, 643, 6.0, 24), [(0, IVORY, LACQUER), (0.7, BLACK, LACQUER), (1.5, GOLD, METAL), (2.0, shell, PEARL)])
        nested(p, lozenge(c + ROUND / 8, 643, 3.0, 16), [(0, IVORY, LACQUER)])
    ends(p, GOLD, "lozenges", IVORY)
    return p, "maple", GOLD


def bronze_drum():
    """The rings of an old bronze drum: sun, birds, combs and circles, cut in brass."""
    p = Butt(wood(100, (0.020, 0.030, 0.026), (0.050, 0.070, 0.058), 1.0, 0.3))
    line = lambda y, k=0.7: p.ring(y, k, GOLD)
    brass = np.clip(np.array(GOLD) * (0.92 + 0.10 * noise(104, 0.5, 4))[..., None], 0, 1)

    def row(kind, y, n, tall):
        u = ((X / ROUND * n) % 1 - 0.5) * ROUND / n
        v = Y - y
        if kind == "comb":
            d = np.minimum(0.42 - np.abs(u), tall / 2 - np.abs(v))
        elif kind == "circles":
            q = np.hypot(u, v)
            d = np.maximum(0.38 - np.abs(q - tall * 0.36), 0.75 - q)
        elif kind == "saw":
            d = (tall / 2 - np.abs(v)) * 0 + (0.5 - np.abs(u) * n / ROUND * 1.0 - (v / tall + 0.5) * 0.5) * 3.4
            d = np.minimum(d, tall / 2 - np.abs(v))
        elif kind == "key":                          # the S of the drum, square
            s = np.sign(v)
            a = np.maximum(np.abs(np.abs(v) - tall * 0.30) - 0.36, np.abs(u) - ROUND / n * 0.36)
            b = np.maximum(np.abs(u) - 0.36, np.abs(v) - tall * 0.30)
            c = np.maximum(np.abs(u - s * ROUND / n * 0.36) - 0.36, np.abs(np.abs(v) - tall * 0.16) - tall * 0.16)
            d = -np.minimum(np.minimum(a, b), c)
        p.put(cover(d), brass, METAL)

    def sun(cx, cy, r, rays=14):
        x, y = off(cx), Y - cy
        q, a = np.hypot(x, y), np.arctan2(y, x)
        k = np.abs((a / (2 * np.pi) * rays) % 1 - 0.5) * 2
        d = np.where(q < r, (k - (q - r * 0.26) / (r * 0.74)) * q * 0.20, -1)
        p.put(cover(np.maximum(d, r * 0.30 - q)), brass, METAL)
        for e, t in ((1.10, 0.35), (1.24, 0.35)):
            p.put(cover(t - np.abs(q - r * e)), brass, METAL)

    def birds(y, n, s, left):
        """Long-billed birds flying round, wings out behind."""
        shapes = []
        for k in range(n):
            o = np.array([(k + 0.5) * ROUND / n, y])
            m = lambda pts: [o + np.array([q[0] * s * left, -q[1] * s]) for q in pts]
            shapes += [m([(-11, 0.8), (-5, 1.6), (-2.6, 2.9), (-1.0, 2.6), (0, 1.0), (4, 1.4), (7.5, 0.9), (11.5, 2.2), (11.5, -0.6), (7, -0.9), (3, -1.3), (-1.5, -1.0), (-4, 0.4)]),
                m([(-0.5, 0.8), (3.2, 7.4), (6.4, 7.6), (4.6, 1.0)]), m([(0.5, -0.8), (3.4, -5.6), (6.0, -5.8), (4.4, -0.8)]), m([(-2.6, 2.6), (1.4, 4.4), (-1.0, 2.2)])]
        p.put(filled(shapes), brass, METAL)

    for y0 in (12, 214):
        for i, (kind, n, tall) in enumerate((("comb", 40, 5), ("circles", 16, 5), ("key", 13, 7), ("circles", 16, 5), ("comb", 40, 5))):
            line(y0 + i * 9 - 4.6)
            row(kind, y0 + i * 9, n, tall)
        line(y0 + 40.6)
    birds(74, 3, 1.05, 1)
    for k in range(2):
        sun(k * ROUND / 2 + 10, 132, 15.5)
    for k in range(2):
        row_y = 132
        nested(p, lozenge((k + 0.5) * ROUND / 2 + 10, row_y, 2.2, 16), [(0, brass, METAL)])
    birds(190, 3, 1.05, -1)
    row("saw", 268, 20, 9)
    line(274)
    birds(296, 3, 1.05, 1)
    line(318)
    p.put(HANDLE, leather(105, (0.075, 0.045, 0.030)), MATTE)
    for y in (604, 684):
        line(y - 4.6)
        row("comb", y, 40, 5)
        line(y + 4.6)
    for k in range(2):
        sun(k * ROUND / 2 + 10, 644, 15.5, 12)
        nested(p, lozenge((k + 0.5) * ROUND / 2 + 10, 644, 2.2, 16), [(0, brass, METAL)])
    ends(p, GOLD, "dots", GOLD, METAL)
    return p, "maple", GOLD


def spliced(base, layers, sleeve, metal, seed):
    """Long rounded points of many veneers, up the forearm and again in the sleeve."""
    p = Butt(maple(seed))
    n = 4
    for k in range(n):
        c = k * ROUND / n
        d = spike(c, 22, 330, 11.6, 0.80)
        nested(p, d, [(i * 1.15, col, LACQUER) for i, col in enumerate(layers)])
        nested(p, spike(c, 88, 330, 6.4, 0.80), [(0, layers[0], LACQUER), (0.5, base, LACQUER)])
        nested(p, spike(c + ROUND / n / 2, 214, 330, 6.0, 0.72), [(0, layers[-1], LACQUER), (0.9, layers[1], LACQUER), (1.8, layers[0], LACQUER), (2.6, base, LACQUER)])
    m = cover(Y - 330)
    p.put(m, base)
    for k in range(n):
        c = k * ROUND / n
        nested(p, spike(c, 694, 598, 8.4, 0.74), [(i * 1.05, col, LACQUER) for i, col in enumerate(layers)])
        nested(p, spike(c + ROUND / n / 2, 604, 690, 5.0, 0.74), [(0, layers[-1], LACQUER), (0.9, sleeve, LACQUER)])
    ends(p, metal, "steps")
    return p, "maple", metal


def azure():
    return spliced(wood(120, (0.17, 0.085, 0.045), (0.42, 0.245, 0.135), 1.0, 0.55), [rgb("0a0b0e"), rgb("0d6fc0"), rgb("16b8d8"), rgb("0a0b0e"), rgb("e8e2d2"), rgb("0c3f86")], maple(125), SILVER, 121)


def emerald():
    return spliced(wood(130, (0.115, 0.014, 0.030), (0.34, 0.045, 0.075), 1.0, 0.5), [rgb("0a0b0c"), rgb("0a7d5a"), rgb("0a0b0c"), rgb("e8e2d2"), rgb("0c5a40")], wood(136, (0.55, 0.26, 0.07), (0.82, 0.48, 0.16), 1.0, 0.4), GOLD, 131)


def brocade():
    """Woven bands in red and turquoise, silver sleeves with scrolls, ovals of stone."""
    p = Butt(BLACK)
    red, teal, cream, amber = rgb("a01c16"), rgb("119c98"), rgb("ecdcb4"), rgb("e08a1c")
    cell = ROUND / 32
    i, j = np.floor(X / cell).astype(int), np.floor(Y / cell).astype(int)      # cross stitch: a picture of cells
    u, v = np.abs((i % 16) - 7.5) + 0.5, np.abs((j % 24) - 11.5) + 0.5
    e = u + v
    pat = np.zeros((h, w), int)
    for lim, c in ((13.5, 1), (11.5, 2), (9.5, 0), (7.5, 3), (5.5, 1), (3.5, 4), (1.6, 2)):
        pat = np.where(e < lim, c, pat)
    pat = np.where((e >= 15) & ((i + j) % 2 == 0), 3, pat)
    colors = np.stack([rgb("16090c"), red, cream, teal, amber])
    thread = 0.80 + 0.20 * np.abs(np.sin(X / cell * np.pi)) * np.abs(np.sin(Y / cell * np.pi)) ** 0.5
    woven = colors[pat] * (thread * (1 + 0.05 * noise(140, 0.3, 0.3)))[..., None]
    p.put(cover(np.minimum(Y - 40, 322 - Y)), woven)
    p.put(HANDLE, leather(141, (0.050, 0.022, 0.018)), MATTE)
    for y0, y1 in ((8, 38), (594, 612), (676, 696)):          # engraved silver
        mid, half = (y0 + y1) / 2, (y1 - y0) / 2
        p.put(cover(half - np.abs(Y - mid)), SILVER, METAL)
        q = noise(143, 1.6, 2.0)
        scroll = np.clip(1 - np.abs(np.sin(q * 4.2)) / 0.42, 0, 1) * cover(half - 1.6 - np.abs(Y - mid))
        p.put(scroll * 0.85, (0.10, 0.10, 0.11), None)
    p.put(cover(np.minimum(Y - 612, 676 - Y)), wood(144, (0.22, 0.035, 0.020), (0.55, 0.11, 0.05), 1.0, 0.5))
    stone = np.clip(np.array([0.10, 0.62, 0.66]) * (1 + 0.10 * noise(146, 2, 2))[..., None], 0, 1)
    crack = np.exp(-(noise(147, 2.2, 2.8) / 0.05) ** 2)[..., None]
    stone = stone * (1 - 0.7 * crack) + np.array([0.12, 0.10, 0.07]) * 0.7 * crack
    for k in range(4):
        c = k * ROUND / 4
        nested(p, oval(c, 644, 6.6, 22), [(0, SILVER, METAL), (1.0, BLACK, LACQUER), (1.4, stone, LACQUER)])
        for q in (-1, 1):
            nested(p, spike(c + ROUND / 8, 644, 644 + q * 26, 5.0), [(0, amber, LACQUER), (0.8, IVORY, LACQUER)])
    ends(p, SILVER, "dots", SILVER, METAL)
    return p, "maple", SILVER


def lotus():
    """Lotus flowers on dark green lacquer, gold round every petal."""
    p = Butt(np.clip(np.array([0.010, 0.085, 0.062]) * (1 + 0.30 * noise(150, 6, 14))[..., None], 0, 1))
    speck = np.clip(noise(152, 0.18, 0.18) - 2.3, 0, 1) * np.clip(noise(153, 9, 22), 0, 1)
    p.put(np.clip(speck * 3, 0, 1), GOLD, METAL)

    def petal(o, a, long, wide, tone):
        d, n = np.array([np.sin(a), -np.cos(a)]), np.array([np.cos(a), np.sin(a)])
        s = np.linspace(0, 1, 18)
        r = wide * np.sin(np.pi * s ** 0.80) ** 0.85 * (1 - 0.15 * s)
        pts = np.concatenate([o + d * (long * s)[:, None] + n * r[:, None], (o + d * (long * s)[:, None] - n * r[:, None])[::-1]])
        m = filled([pts])
        t = np.clip(((off(o[0] % ROUND)) * d[0] + (Y - o[1]) * d[1]) / long, 0, 1)
        vein = 0.92 + 0.08 * np.cos(((off(o[0] % ROUND)) * n[0] + (Y - o[1]) * n[1]) * 5.0)
        p.put(grown(m, 0.26), GOLD, METAL)
        p.put(m, np.clip(ramp(t, [(0, (0.98, 0.90, 0.84)), (0.45, (0.95, 0.62, 0.68)), (1, (0.78, 0.16, 0.36))]) * (tone * vein)[..., None], 0, 1))

    def leaf(o, r):
        x, y = off(o[0] % ROUND), (Y - o[1])
        q, a = np.hypot(x, y * 1.5), np.arctan2(y * 1.5, x)
        edge = r * (1 + 0.05 * np.sin(a * 7))
        p.put(cover(edge - q + 0.35), GOLD, METAL)
        rib = np.abs(((a / (2 * np.pi) * 13) % 1) - 0.5) * q * 0.48
        p.put(cover(edge - q), np.clip(np.array([0.05, 0.36, 0.22]) * (0.55 + 0.6 * q / r)[..., None], 0, 1))
        p.put(cover(np.minimum(0.16 - rib, edge - q - 0.6)) * 0.9, GOLD, METAL)

    def flower(x, y, s):
        o = np.array([x, y])
        for a, l, q, t in ((-1.45, 15, 3.4, 0.62), (1.45, 15, 3.4, 0.62), (-1.0, 18, 4.0, 0.74), (1.0, 18, 4.0, 0.74), (-0.38, 21, 4.4, 0.84), (0.38, 21, 4.4, 0.84),
                (-0.70, 16, 4.2, 0.95), (0.70, 16, 4.2, 0.95), (0.0, 18, 4.9, 1.05), (-1.25, 10, 3.0, 1.0), (1.25, 10, 3.0, 1.0)):
            petal(o, a, l * s, q * s, np.float32(t))

    for x, y0, y1 in ((22, 96, 300), (58, 196, 318), (40, 640, 690)):       # stems
        m = filled([tapered([(x, y0), (x + 3, (y0 * 2 + y1) / 3), (x - 3, (y0 + y1 * 2) / 3), (x + 1, y1)], 0.55, 0.75)])
        p.put(m, GOLD, METAL)
    for x, y, r in ((60, 60, 13), (24, 170, 14), (62, 268, 13), (24, 300, 11), (4, 640, 11), (62, 612, 9)):
        leaf((x, y), r)
    flower(22, 98, 1.25)
    flower(60, 200, 1.15)
    flower(22, 262, 0.95)
    flower(40, 660, 1.15)
    flower(2, 688, 0.7)
    p.put(HANDLE, leather(155, (0.030, 0.040, 0.034)), MATTE)
    ends(p, GOLD, "dots", IVORY)
    return p, "maple", GOLD


def star(p, cx, cy, size, color, made, rays=4):
    """Two or four long rays, crossing."""
    long = [lozenge(cx, cy, size * 0.17, size), lozenge(cx, cy, size * 0.62, size * 0.13)]
    p.put(cover(np.maximum(*long)), color, made)
    if rays > 4:
        x, y = off(cx), Y - cy
        for a, b in ((x + y, x - y), (x - y, x + y)):
            p.put(cover((1 - np.abs(a) / (size * 0.10) - np.abs(b) / (size * 0.52)) * size * 0.09), color, made)


# ---- the first six ----------------------------------------------------------------
def ebony_cue():
    """Bird's eye maple, ebony points edged in four veneers, ivory diamonds, Irish linen."""
    p = Butt(birdseye(200))
    dark, red = ebony(203), rgb("8c1c14")
    p.put(cover(Y - 318), dark)
    for k in range(4):
        c = k * ROUND / 4
        nested(p, spike(c, 30, 320, 9.6), [(0, BLACK, LACQUER), (0.7, IVORY, LACQUER), (1.4, red, LACQUER), (2.1, IVORY, LACQUER), (2.7, dark, LACQUER)])
        nested(p, spike(c + ROUND / 8, 168, 320, 7.4), [(0, BLACK, LACQUER), (0.7, IVORY, LACQUER), (1.4, red, LACQUER), (2.1, dark, LACQUER)])
        for y, a in ((206, 1.5), (240, 2.0), (278, 2.5)):
            nested(p, lozenge(c, y, a, a * 4.6), [(0, IVORY, LACQUER), (0.8, dark, LACQUER), (1.2, SILVER, METAL)])
        nested(p, lozenge(c + ROUND / 8, 296, 1.7, 7), [(0, IVORY, LACQUER)])
    p.put(cover(np.minimum(Y - 588, 698 - Y)), dark)
    for k in range(4):
        c = k * ROUND / 4
        nested(p, needle(c, 643, 7.2, 40), [(0, IVORY, LACQUER), (0.7, red, LACQUER), (1.3, IVORY, LACQUER), (1.9, birdseye(206), LACQUER)])
        nested(p, lozenge(c, 643, 2.6, 13), [(0, dark, LACQUER), (0.7, SILVER, METAL)])
        nested(p, lozenge(c + ROUND / 8, 643, 2.2, 12), [(0, IVORY, LACQUER), (0.9, dark, LACQUER)])
        for y in (614, 672):
            nested(p, lozenge(c + ROUND / 8, y, 1.4, 6), [(0, IVORY, LACQUER)])
    p.put(HANDLE, linen(210, (0.030, 0.030, 0.034), (0.80, 0.79, 0.74), 0.34), MATTE)
    ends(p, SILVER, "checks")
    return p


def mahogany():
    """Red mahogany, floating points of amber burl in brass, handle of stacked leather."""
    body = wood(220, (0.13, 0.022, 0.012), (0.44, 0.105, 0.045), 1.0, 0.6)
    burl = birdseye(224, (0.62, 0.30, 0.08), (0.95, 0.60, 0.22))
    p = Butt(body)
    for k in range(5):
        c = k * ROUND / 5
        nested(p, needle(c, 176, 5.6, 142), [(0, GOLD, METAL), (0.5, BLACK, LACQUER), (1.5, burl, LACQUER)])
        nested(p, needle(c + ROUND / 10, 236, 3.4, 82), [(0, GOLD, METAL), (0.45, BLACK, LACQUER)])
        nested(p, lozenge(c, 176, 2.3, 12), [(0, BLACK, LACQUER), (0.6, GOLD, METAL)])
        for y in np.linspace(40, 142, 9):
            p.put(cover(0.75 - np.hypot(off(c + ROUND / 10), Y - y)), GOLD, METAL)
        nested(p, oval(c, 643, 6.0, 38), [(0, GOLD, METAL), (0.5, BLACK, LACQUER), (1.5, burl, LACQUER)])
        nested(p, lozenge(c, 643, 2.2, 14), [(0, BLACK, LACQUER), (0.6, GOLD, METAL)])
        for y in (606, 618, 630, 643, 656, 668, 680):
            p.put(cover(0.75 - np.hypot(off(c + ROUND / 10), Y - y)), GOLD, METAL)
    for y in (18, 316, 600, 687):
        p.ring(y, 0.8, GOLD)
    p.put(HANDLE, stacked(230, (0.17, 0.075, 0.030), (0.40, 0.20, 0.085)), MATTE)
    ends(p, GOLD, "lozenges", rgb("e8a040"))
    return p


def night():
    """Curly maple stained blue as the sky after dusk, silver stars, navy linen."""
    grey = np.mean(maple(240), -1, keepdims=True)
    low = np.clip(Y / 330, 0, 1)[..., None] * 0.6 + 0.2
    p = Butt(np.clip((grey - 0.36) * 1.9, 0.04, 1) * (rgb("1f6fd0") * (1 - low) + rgb("0a2a78") * low))
    r = np.random.default_rng(7)
    for k in range(4):
        c = k * ROUND / 4
        nested(p, spike(c, 150, 326, 7.6), [(0, SILVER, METAL), (0.55, rgb("050914"), LACQUER)])
        nested(p, spike(c + ROUND / 8, 226, 326, 6.0), [(0, SILVER, METAL), (0.5, rgb("0a3aa0"), LACQUER), (1.8, rgb("050914"), LACQUER)])
        star(p, c, 262, 13, SILVER, METAL)
        star(p, c + ROUND / 8, 128 + 18 * (k % 2), 17, SILVER, METAL, 8)
        star(p, c, 78 + 14 * ((k + 1) % 2), 10, SILVER, METAL)
    for _ in range(90):
        x, y, q = r.uniform(0, ROUND), r.uniform(12, 320), r.uniform(0.18, 0.5)
        p.put(cover(q - np.hypot(off(x), Y - y)), SILVER, METAL)
    m = cover(np.minimum(Y - 588, 698 - Y))
    p.put(m, rgb("070d1e"))
    for k in range(3):
        c = k * ROUND / 3
        nested(p, oval(c, 643, 10.5, 34), [(0, SILVER, METAL), (0.5, np.clip((grey - 0.36) * 1.9, 0.04, 1) * rgb("1a5cc0"), LACQUER)])
        star(p, c, 643, 25, SILVER, METAL, 8)
        star(p, c + ROUND / 6, 620, 9, SILVER, METAL)
        star(p, c + ROUND / 6, 668, 9, SILVER, METAL)
    p.put(HANDLE, linen(248, rgb("0a1534"), rgb("7f93bd"), 0.30), MATTE)
    ends(p, SILVER, "dots", SILVER, METAL, (0.02, 0.03, 0.08))
    return p


def ash():
    """Bird's eye stained silver grey, black points with pearl, hide in grey scales."""
    p = Butt(birdseye(260, (0.30, 0.31, 0.33), (0.66, 0.67, 0.70)))
    dark, shell = ebony(263), pearl(266)
    for k in range(4):
        c = k * ROUND / 4
        nested(p, spike(c, 24, 326, 9.4), [(0, SILVER, METAL), (0.5, BLACK, LACQUER), (1.5, SILVER, METAL), (1.9, dark, LACQUER)])
        nested(p, spike(c + ROUND / 8, 196, 326, 6.8), [(0, SILVER, METAL), (0.5, dark, LACQUER)])
        nested(p, needle(c, 268, 2.6, 42), [(0, SILVER, METAL), (0.35, shell, PEARL)])
        nested(p, lozenge(c + ROUND / 8, 172, 2.5, 12), [(0, BLACK, LACQUER), (0.6, shell, PEARL)])
        nested(p, lozenge(c + ROUND / 8, 288, 1.9, 9), [(0, SILVER, METAL), (0.4, shell, PEARL)])
        nested(p, spike(c, 690, 600, 8.2), [(0, SILVER, METAL), (0.5, BLACK, LACQUER), (1.5, SILVER, METAL), (1.9, dark, LACQUER)])
        nested(p, lozenge(c, 616, 2.4, 9), [(0, SILVER, METAL), (0.4, shell, PEARL)])
        nested(p, lozenge(c + ROUND / 8, 664, 2.6, 13), [(0, BLACK, LACQUER), (0.6, shell, PEARL)])
    p.put(HANDLE, scaled(270, (0.22, 0.225, 0.24)), MATTE)
    ends(p, SILVER, "steps", rgb("b9bdc6"), METAL)
    return p


def jade():
    """Ebony with windows of malachite, set in silver."""
    dark, stone = ebony(280), malachite(283)
    p = Butt(dark)
    for k in range(4):
        c = k * ROUND / 4
        nested(p, spike(c, 20, 326, 8.8), [(0, SILVER, METAL), (0.55, BLACK, LACQUER), (1.2, stone, LACQUER)])
        nested(p, needle(c + ROUND / 8, 214, 4.4, 88), [(0, SILVER, METAL), (0.5, BLACK, LACQUER), (1.1, stone, LACQUER)])
        nested(p, lozenge(c + ROUND / 8, 102, 2.6, 13), [(0, SILVER, METAL), (0.5, stone, LACQUER)])
        nested(p, lozenge(c + ROUND / 8, 68, 1.6, 8), [(0, SILVER, METAL)])
    p.put(cover(np.minimum(Y - 588, 698 - Y)), stone)
    for k in range(3):
        c = k * ROUND / 3
        nested(p, oval(c, 643, 9.0, 38), [(0, SILVER, METAL), (0.6, dark, LACQUER)])
        nested(p, needle(c, 643, 4.0, 27), [(0, SILVER, METAL), (0.5, stone, LACQUER)])
    p.put(HANDLE, scaled(290, (0.030, 0.115, 0.080)), MATTE)
    ends(p, SILVER, "lozenges", rgb("1f9c68"))
    return p


def gold():
    """Black lacquer ruled in gold, as on the front of an old picture house."""
    p = Butt(BLACK)
    n = 4
    cell = ROUND / n
    u = (X / cell) % 1 - 0.5
    fan = np.abs(u) * cell
    for i in range(9):                             # lines that run together towards the joint
        a = cell * 0.5 * (i + 0.5) / 9
        t = np.clip((Y - 60) / 200, 0, 1)
        p.put(cover(np.minimum(0.20 - np.abs(fan - a * t ** 0.8), np.minimum(Y - (60 + i * 6), 262 - Y))), GOLD, METAL)
    for k in range(n):                             # sunrises over them
        c = (k + 0.5) * cell
        for q in (11.5, 9.2, 6.9, 4.6):
            d = np.hypot(off(c), (Y - 290) * 1.0)
            p.put(cover(np.minimum(q - d, 290 - Y)), BLACK)
            p.put(cover(np.minimum(0.28 - np.abs(q - d), 290.3 - Y)), GOLD, METAL)
        p.put(cover(np.minimum(2.6 - np.hypot(off(c), Y - 290), 290.3 - Y)), GOLD, METAL)
        nested(p, lozenge(k * cell, 40, 2.6, 18), [(0, GOLD, METAL), (0.6, BLACK, LACQUER), (1.2, GOLD, METAL)])
        nested(p, lozenge((k + 0.5) * cell, 32, 1.4, 9), [(0, GOLD, METAL)])
    for y, t in ((262, 0.5), (290.5, 0.9), (293, 0.4), (320, 0.7), (14, 0.7), (17, 0.35)):
        p.ring(y, t, GOLD)
    m = 12                                          # a row of steps
    v = (X / ROUND * m) % 1
    step = np.where(v < 0.5, v, 1 - v) * 2
    for q in (0, 6.5, 13):
        p.put(cover(np.minimum(0.32 - np.abs((Y - 297 - q) - np.floor(step * 4) * 1.35), 319 - Y)), GOLD, METAL)
    for k in range(3):                              # the sun itself in the end
        c = k * ROUND / 3
        x, y = off(c), Y - 643
        d, a = np.hypot(x, y * 0.36), np.arctan2(y * 0.36, x)
        ray = np.abs((a / (2 * np.pi) * 28) % 1 - 0.5) * d * 0.20
        p.put(cover(np.minimum(0.22 - ray, np.minimum(d - 4.6, 12.2 - d))), GOLD, METAL)
        for q in (4.4, 12.4):
            p.put(cover(0.26 - np.abs(d - q)), GOLD, METAL)
        p.put(cover(3.4 - d), GOLD, METAL)
        p.put(cover(1.7 - d), BLACK)
    for y in (597, 599.5, 687, 689.5):
        p.ring(y, 0.6, GOLD)
    p.put(HANDLE, linen(300, (0.022, 0.020, 0.018), (0.62, 0.44, 0.16), 0.24), MATTE)
    ends(p, GOLD, "checks", GOLD, METAL)
    return p


# ---- plain ones, for the wood itself ------------------------------------------------
def turned(body, trim, light):
    p = Butt(body)
    for y in (14, 316, 600, 686):
        p.ring(y, 3.4, BLACK, LACQUER)
        p.ring(y, 1.6, trim)
        for e in (-2.6, 2.6):
            p.ring(y + e, 0.6, light, LACQUER)
    return p


def birds():
    return turned(birdseye(310), SILVER, rgb("8c1c14"))


def cocobolo():
    return turned(wood(320, (0.10, 0.018, 0.008), (0.62, 0.22, 0.07), 1.5, 0.9), GOLD, IVORY)


def zebra():
    stripe = 0.5 + 0.5 * np.sin((X + 1.3 * noise(330, 8, 90)) / ROUND * 2 * np.pi * 18)
    k = np.clip((stripe - 0.62) * 4, 0, 1)[..., None]
    c = wood(332, (0.58, 0.42, 0.24), (0.84, 0.68, 0.44), 1.0, 0.3)
    return turned(np.float32(c * (1 - k) + np.array([0.16, 0.085, 0.045]) * k), GOLD, IVORY)


def snakewood():
    c = wood(340, (0.30, 0.075, 0.025), (0.60, 0.21, 0.075), 1.0, 0.4)
    n = noise(343, 1.5, 2.6)
    k = np.clip((np.abs(np.sin(n * 2.4 + noise(344, 5, 9))) - 0.72) * 6, 0, 1)[..., None]
    return turned(np.float32(c * (1 - 0.85 * k)), GOLD, IVORY)


def purpleheart():
    return turned(wood(350, (0.13, 0.018, 0.085), (0.44, 0.10, 0.30), 1.0, 0.5), SILVER, IVORY)


def handle(paint, made=MATTE):
    p = Butt(BLACK)
    p.put(HANDLE, paint, made)
    return p


def rubber():
    k = np.abs((Y / 6.0) % 1 - 0.5) * 2
    dot = np.hypot((X / ROUND * 26 + 0.5 * ((Y / 6.0).astype(np.int32) % 2)) % 1 - 0.5, (Y / 6.0) % 1 - 0.5)
    return handle(np.array([0.045, 0.045, 0.048]) * (0.6 + 0.6 * np.clip((0.42 - dot) * 8, 0, 1) - 0.1 * k)[..., None])


# ---- shafts: the same, 13 mm thick and as long -----------------------------------------
def shaft_maple():
    return Butt(np.clip(wood(400, (0.76, 0.59, 0.39), (0.94, 0.81, 0.61), 2.2, 0.30), 0, 1))


def shaft_curly():
    c = wood(410, (0.74, 0.54, 0.33), (0.95, 0.80, 0.57), 1.6, 0.28)
    return Butt(np.clip(c * (1 + 0.13 * noise(412, 22, 1.9) * (0.6 + 0.4 * noise(413, 9, 40)))[..., None], 0, 1))


def shaft_roasted():
    return Butt(np.clip(wood(420, (0.32, 0.165, 0.075), (0.58, 0.34, 0.17), 1.8, 0.40), 0, 1))


def shaft_ash():
    c = wood(430, (0.78, 0.68, 0.52), (0.93, 0.86, 0.72), 1.5, 0.2)
    arch = np.abs(np.sin(noise(432, 16, 170) * 7 + Y / 110))
    k = np.clip(1 - arch / 0.16, 0, 1) * np.clip(0.75 + 0.5 * noise(434, 0.5, 4), 0, 1)
    return Butt(np.clip(c * (1 - 0.55 * k)[..., None], 0, 1))


def shaft_spliced():
    c = wood(440, (0.76, 0.60, 0.41), (0.94, 0.82, 0.63), 2.0, 0.25)
    piece = (X / ROUND * 8).astype(np.int32) % 8
    tone = np.array([1.0, 0.82, 0.96, 0.78, 1.02, 0.84, 0.94, 0.80])[piece]
    seam = np.clip(np.abs((X / ROUND * 8) % 1 - 0.5) * ROUND / 8 * 2 - (ROUND / 8 - 0.55), 0, 0.3) / 0.3
    return Butt(np.clip(c * (tone * (1 - 0.35 * seam))[..., None], 0, 1))


def shaft_carbon():
    a, b = X / ROUND * 26, Y / 3.0
    over = ((a + b).astype(np.int32) % 2) == 0
    t = np.where(over, np.sin(np.pi * (a % 1)), np.sin(np.pi * (b % 1)))
    v = 0.030 + np.where(over, 0.050, 0.022) * t ** 0.8
    return Butt((v * (1 + 0.10 * noise(452, 0.2, 0.2)))[..., None] * np.array([0.96, 1.0, 1.08]))


def shaft_forged():
    """Chips of carbon pressed together, each turned another way."""
    r = np.random.default_rng(9)
    n = 2600
    pts = np.stack([r.uniform(0, ROUND, n), r.uniform(0, LONG, n) / 1.7], 1)
    all_ = np.concatenate([pts + [k * ROUND, 0] for k in (-1, 0, 1)])
    x, y = np.broadcast_to(X, (h, w)) + 0.9 * noise(460, 2, 3), (np.broadcast_to(Y, (h, w)) + 0.9 * noise(461, 2, 3)) / 1.7
    _, i = cKDTree(all_).query(np.stack([x.ravel(), y.ravel()], 1), workers=-1)
    i = (i % n).reshape(h, w)
    a = r.uniform(0, np.pi, n)[i]
    grain = 0.5 + 0.5 * np.sin((x * np.cos(a) + y * np.sin(a)) * 9)
    v = r.uniform(0.018, 0.115, n)[i] * (0.80 + 0.35 * grain)
    return Butt(np.float32(v[..., None] * np.array([0.98, 1.0, 1.05])))


BUTT = ("fore", "wrap", "sleeve", "ring")
WOOD = ("fore", "sleeve")
JOBS = {f.__name__: (f, BUTT) for f in (lagoon, amethyst, lava, dragon, carved, abalone, royal, bronze_drum, azure, emerald, brocade, lotus, mahogany, night, ash, jade, gold)}
JOBS["ebony"] = (ebony_cue, BUTT)
JOBS.update({f.__name__: (f, WOOD) for f in (birds, cocobolo, zebra, snakewood, purpleheart)})
JOBS.update({f.__name__[6:] + "_shaft": (f, ("shaft",)) for f in (shaft_maple, shaft_curly, shaft_roasted, shaft_ash, shaft_spliced, shaft_carbon, shaft_forged)})
HANDLES = {
    "linen_white": lambda: handle(linen(500, (0.72, 0.70, 0.64), (0.10, 0.11, 0.14), 0.22)),
    "linen_wine": lambda: handle(linen(504, rgb("4a0c14"), rgb("c99a86"), 0.26)),
    "croc_black": lambda: handle(scaled(510, (0.050, 0.048, 0.050))),
    "croc_brown": lambda: handle(scaled(514, (0.30, 0.135, 0.055))),
    "lizard": lambda: handle(scaled(518, (0.40, 0.30, 0.17), 2.2, 2.4, 0.6)),
    "rubber": rubber,
}
JOBS.update({k: (f, ("wrap",)) for k, f in HANDLES.items()})


def job(name):
    paint, parts = JOBS[name]
    p = paint()
    (p[0] if isinstance(p, tuple) else p).save(name.removesuffix("_shaft"), parts)


if __name__ == "__main__":
    with Pool(4) as pool:
        pool.map(job, sys.argv[1:] or list(JOBS), chunksize=1)
