# Copyright (c) 2026 Bida Sim fork authors.
#
# club.py — builds the Nine Ball Club and bakes its light, the way studio.py does the studio: a
# big pool room late at night. Tan leather benches along the walls, a blue mural, racks of cues, a
# bar, three more tables under dimmed lamps, a ceiling of tiles. The game's own table and the
# lamp over it (arena_lamp.gd) only lend their light and shadow. Run from game/:
#   blender -b --python tools/blender/club.py -- look out.png [camera ...]   pictures
#   blender -b --python tools/blender/club.py -- bake                        assets/club/
#   blender -b --python tools/blender/club.py -- film <folder>               what shines mirrors: film.py, film.gd
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hall_kit
from hall_kit import MAT, TAU, Build, art_material, bake_corners, bake_picture, develop, export, film, look, material, paints, scene, shine_back

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "club"))
ART = os.path.join(OUT, "art.webp")
X0, X1, Y, H = -6.8, 10.8, 5.0, 3.15          # the room; it is long to one side
TABLES = (-4.1, 4.1, 8.2)                     # the other tables; the game's stands at 0
LAMP = 1.77                                   # underside of every lamp
hall_kit.HALF_RANGE = 4.0                     # as in film_hall.gdshader
GLOW = {"mural": 0.030, "poster": 0.020, "sign": 0.55, "slat": 0.0}      # how much a print shines by itself
LED, COVE = 3.2, 0.30
METAL = {"steel": (0.26, 0.26, 0.27), "chrome": (0.20, 0.205, 0.215)}       # more than they scatter: what they mirror
ROUGH = {"chrome": 0.22, "steel": 0.35, "leather": 0.48, "oak": 0.50, "black": 0.40, "ball": 0.12, "bottle": 0.15, "mural": 0.75}
BALLS = {"b1": (0.55, 0.33, 0.02), "b2": (0.01, 0.05, 0.30), "b3": (0.42, 0.015, 0.015), "b4": (0.09, 0.02, 0.19), "b5": (0.58, 0.13, 0.01), "b6": (0.0, 0.14, 0.06), "b7": (0.20, 0.02, 0.02), "b8": (0.012, 0.012, 0.012), "b0": (0.62, 0.58, 0.48)}
GLASS = {"g1": (0.02, 0.10, 0.03), "g2": (0.16, 0.06, 0.01), "g3": (0.30, 0.29, 0.26), "g4": (0.20, 0.02, 0.02), "g5": (0.02, 0.05, 0.16)}
ROUGH.update({k: 0.12 for k in BALLS})
ROUGH.update({k: 0.18 for k in GLASS})
random.seed(7)

MAT.update({
    "carpet": material("carpet", (0.105, 0.100, 0.098), 0.10, 5.0),
    "wall": material("wall", (0.045, 0.052, 0.075)),
    "tile": material("tile", (0.24, 0.24, 0.235)),
    "bar": material("bar", (0.10, 0.10, 0.10)),
    "skirt": material("skirt", (0.13, 0.13, 0.13)),
    "oak": material("oak", (0.105, 0.080, 0.062)),
    "leather": material("leather", (0.30, 0.150, 0.060)),
    "seam": material("seam", (0.070, 0.030, 0.010)),
    "black": material("black", (0.018, 0.018, 0.020)),
    "cloth": material("cloth", (0.150, 0.150, 0.150)),
    "steel": material("steel", (0.16, 0.16, 0.17)),
    "chrome": material("chrome", (0.13, 0.133, 0.140)),
    "maple": material("maple", (0.40, 0.27, 0.13)),
    "table": material("table", (0.03, 0.03, 0.03)),
    "led": material("led", (1.0, 0.96, 0.90), emit=LED),
    "cove": material("cove", (0.20, 0.48, 1.0), emit=COVE),
    "warm": material("warm", (1.0, 0.62, 0.28), emit=0.9),
    "panel": material("panel", (1.0, 0.975, 0.94), emit=10.2),
    **{k: material(k, c) for k, c in (BALLS | GLASS).items()},
    **{k: art_material(k, g, ART) for k, g in GLOW.items()},
})
SHINE = {"led": (LED, LED * 0.96, LED * 0.90), "cove": (COVE * 0.2, COVE * 0.48, COVE), "warm": (0.9, 0.56, 0.25)}
MURAL, SLATS, SIGN = (0, 0, 2048, 512), (0, 540, 1024, 320), (870, 940, 1160, 220)
POSTERS = ((0, 900, 400, 480), (440, 900, 400, 480))
V = lambda x, y, z=0.0: Vector((x, y, z))


def net(b, rows, mat, smooth=True):
    """A skin over rows of points, each as long as the next."""
    for p, q in zip(rows, rows[1:]):
        for k in range(len(p) - 1):
            b.face([p[k], p[k + 1], q[k + 1], q[k]], mat, smooth=smooth)


# ---- the room -------------------------------------------------------------------
def floor():
    b = Build("floor")
    b.face([(X0, -Y, 0), (X1, -Y, 0), (X1, Y, 0), (X0, Y, 0)], "carpet", [(0, 0), (1, 0), (1, 1), (0, 1)])
    return b.done()


def walls():
    """Only seen from inside: a camera behind one looks through it."""
    b = Build("walls")
    long, wide = X1 - X0, 2 * Y
    up = (0, 0, H)
    white = (0, 1900, 100, 100)
    b.sheet((X0, Y, 0), (long, 0, 0), up, "wall", white, 44, 8)
    b.sheet((X1, -Y, 0), (-long, 0, 0), up, "wall", white, 44, 8)
    b.sheet((X1, Y, 0), (0, -wide, 0), up, "wall", white, 25, 8)
    b.sheet((X0, -Y, 0), (0, wide, 0), up, "wall", white, 25, 8)
    b.sheet((-5.4, Y - 0.010, 0.10), (11.0, 0, 0), (0, 0, 2.75), "mural", MURAL, 60, 16)
    for i in range(5):                               # slats along the other wall, a shelf on top
        b.sheet((-5.6 + 2 * (i + 1), -Y + 0.012, 0.10), (-2, 0, 0), (0, 0, 1.10), "slat", SLATS, 10, 6)
    b.box((-0.6, -Y + 0.03, 1.215), (10.0, 0.06, 0.03), "oak", None, "-y", 0.4)
    for e in (-1, 1):
        b.box(((X0 + X1) / 2, e * (Y - 0.012), 0.05), (long, 0.024, 0.10), "skirt", None, "-z" + ("+y" if e > 0 else "-y"), 0.5)
        b.box(((X0 + X1) / 2, e * (Y - 0.11), H - 0.11), (long, 0.22, 0.22), "wall", None, "+z" + ("+y" if e > 0 else "-y"), 0.5)
    b.box(((X0 + X1) / 2, Y - 0.10, H - 0.226), (long, 0.05, 0.010), "cove", None, "+z")
    for x, rect in zip((-3.6, -2.4), POSTERS):
        b.box((x, -Y + 0.02, 1.95), (0.80, 0.04, 0.95), "black", None, "-y", 0.3)
        b.sheet((x + 0.36, -Y + 0.043, 1.95 - 0.432), (-0.72, 0, 0), (0, 0, 0.864), "poster", rect, 4, 5)
    b.sheet((3.55, -Y + 0.03, 1.72), (-2.3, 0, 0), (0, 0, 0.436), "sign", SIGN, 8, 2)
    return b.done()


def ceiling():
    """Tiles in a dark grid, four grilles."""
    b = Build("ceiling")
    b.face([(X0, Y, H + 0.006), (X1, Y, H + 0.006), (X1, -Y, H + 0.006), (X0, -Y, H + 0.006)], "bar")
    n, m = round((X1 - X0) / 0.6), round(2 * Y / 0.6)
    w, d, g = (X1 - X0) / n, 2 * Y / m, 0.011
    for i in range(n):
        for j in range(m):
            x, y = X0 + i * w, -Y + j * d
            grille = (i in (7, 15, 23)) and j in (4, 12)
            b.face([(x + g, y + d - g, H), (x + w - g, y + d - g, H), (x + w - g, y + g, H), (x + g, y + g, H)], "skirt" if grille else "tile")
            if grille:
                for k in range(4):
                    b.box((x + w * (0.2 + 0.2 * k), y + d / 2, H - 0.006), (0.05, d * 0.8, 0.010), "black", None, "+z")
    return b.done()


# ---- what stands in it ------------------------------------------------------------
def bench(b, x, y, turn, long=1.55):
    """Leather, looking along `turn`: a thick seat, a back in stitched channels, steel legs."""
    r = Matrix.Rotation(turn, 3, "Z")
    at = lambda px, py, z: V(x, y, z) + r @ V(px, py)        # px forward, py along it
    channels, per = 6, 6
    steps = [i / (channels * per) for i in range(channels * per + 1)]
    ring = []                                                # the back's section, from its foot in front, over the top
    for px, z in ((-0.085, 0.42), (-0.10, 0.50), (-0.125, 0.62), (-0.15, 0.75), (-0.165, 0.83), (-0.185, 0.875), (-0.22, 0.895), (-0.255, 0.875), (-0.27, 0.82), (-0.27, 0.40)):
        ring.append((px, z))
    rows = []
    for s in steps:
        groove = 0.022 * (1 - abs(math.sin(math.pi * s * channels)) ** 0.5)
        end = 0.030 * (1 - math.sqrt(max(0.0, 1 - (1 - min(1.0, min(s, 1 - s) * long / 0.04)) ** 2)))
        rows.append([at(px - (groove + end if k < 7 else -end), (s - 0.5) * long, z - ((groove + end) * 0.6 if 3 < k < 8 else 0)) for k, (px, z) in enumerate(ring)][::-1])
    net(b, rows, "leather")
    b.face(rows[0][::-1], "leather")
    b.face(rows[-1], "leather")
    section = [(-0.20, 0.27), (0.285, 0.27), (0.310, 0.285), (0.320, 0.32), (0.320, 0.395), (0.308, 0.430), (0.275, 0.448), (0.15, 0.456), (0.0, 0.456), (-0.20, 0.450)]
    rows = []
    for i in range(11):
        e = 1 if i in (0, 10) else 0
        rows.append([at(px - (0.012 * e if px > 0.2 else 0), ((i / 10) - 0.5) * (long - 0.004), z - (0.012 * e if z > 0.4 else 0)) for px, z in section][::-1])
    net(b, rows, "leather")
    b.face(rows[0][::-1], "leather")
    b.face(rows[-1], "leather")
    b.box(at(0.02, 0, 0.245), (0.50, long - 0.08, 0.05), "black", r, cut=0.4)
    for e in (-1, 1):
        for px in (-0.18, 0.22):
            b.tube(at(px, e * (long / 2 - 0.12), 0), at(px, e * (long / 2 - 0.12), 0.22), 0.016, "steel", 8)


def side_table(b, x, y):
    b.tube((x, y, 0), (x, y, 0.015), 0.19, "black", 20, caps=True)
    b.tube((x, y, 0.015), (x, y, 0.60), 0.022, "steel", 10, 0.2)
    b.tube((x, y, 0.60), (x, y, 0.625), 0.27, "black", 28, caps=True)
    for dx, dy, m in ((-0.11, 0.05, "g2"), (0.09, -0.08, "g3")):
        b.tube((x + dx, y + dy, 0.625), (x + dx, y + dy, 0.745), 0.027, m, 14, caps=True, r2=0.034)


def sphere(b, c, r, mat, n=12):
    rows = [[Vector(c) + r * V(math.sin(a) * math.cos(t), math.sin(a) * math.sin(t), math.cos(a)) for t in (TAU * j / n for j in range(n + 1))] for a in (math.pi * i / 7 for i in range(8))]
    for p, q in zip(rows, rows[1:]):
        for k in range(n):
            f = [p[k], q[k], q[k + 1], p[k + 1]]
            f = [c for i, c in enumerate(f) if (c - f[i - 1]).length > 1e-6]
            b.face(f, mat, smooth=True)


def pool_table(b, x):
    """Much simpler than the game's, but its size and shape."""
    bed, top, w, l = 0.72, 0.762, 1.27 / 2, 2.54 / 2
    out = 0.145
    b.face([(x - w, -l, bed - 0.02), (x + w, -l, bed - 0.02), (x + w, l, bed - 0.02), (x - w, l, bed - 0.02)], "black")
    b.sheet((x - w, -l, bed), (2 * w, 0, 0), (0, 2 * l, 0), "cloth", (0, 1900, 100, 100), 10, 18)
    for e in (-1, 1):
        for q in (-1, 1):                            # the cushions between the pockets
            m = (l - 0.13) / 2 + 0.03
            b.box((x + e * (w - 0.022), q * m, bed + 0.020), (0.046, l - 0.20, 0.040), "cloth", None, "-z", 0.25)
        b.box((x, e * (l - 0.022), bed + 0.020), (2 * w - 0.17, 0.046, 0.040), "cloth", None, "-z", 0.25)
        b.box((x + e * (w + out / 2 - 0.004), 0, top - 0.03), (out, 2 * l + 0.02, 0.06), "oak", None, "-z", 0.35)
        b.box((x, e * (l + out / 2 - 0.004), top - 0.03), (2 * w - 0.02, out, 0.06), "oak", None, "-z", 0.35)
        b.box((x + e * (w + out - 0.03), 0, top - 0.17), (0.05, 2 * l + 0.05, 0.22), "oak", None, "", 0.35)
        b.box((x, e * (l + out - 0.03), top - 0.17), (2 * w + 0.05, 0.05, 0.22), "oak", None, "", 0.35)
        for y in (-l - 0.015, 0, l + 0.015):         # pockets, and castings on the corners
            px = x + e * (w + (0.035 if y == 0 else 0.015))
            b.tube((px, y, top + 0.001), (px, y, top + 0.0035), 0.060, "black", 18, caps=True)
            if y:
                s = math.copysign(1, y)
                foot = [V(x + e * (w + dx), s * (l + dy), top - 0.265) for dx, dy in ((0.06, 0.06), (0.128, 0.06), (0.128, 0.128), (0.06, 0.128))]
                head = [V(x + e * (w + dx), s * (l + dy), top + 0.0005) for dx, dy in ((-0.03, -0.03), (0.150, -0.03), (0.150, 0.150), (-0.03, 0.150))]
                for k in range(4):
                    q = [foot[k], foot[(k + 1) % 4], head[(k + 1) % 4], head[k]]
                    b.face(q if e * s > 0 else q[::-1], "chrome")
                b.face(head if e * s > 0 else head[::-1], "chrome")
        for q in (-1, 1):                            # legs, splayed, wider at the top
            c = V(x + e * 0.50, q * 0.86)
            t = lambda dx, dy, z: V(c.x + dx, c.y + dy, z)
            lo = [(-0.07, -0.09), (0.07, -0.09), (0.07, 0.09), (-0.07, 0.09)]
            low = [t(dx + e * 0.05, dy + q * 0.10, 0) for dx, dy in lo]
            mid = [t(dx, dy * 1.2, 0.34) for dx, dy in lo]
            high = [t(dx * 1.1, dy * 2.4 - q * 0.10, 0.56) for dx, dy in lo]
            for p, r in ((low, mid), (mid, high)):
                for k in range(4):
                    b.face([p[k], p[(k + 1) % 4], r[(k + 1) % 4], r[k]], "oak")
    b.face([(x - w, l, 0.50), (x + w, l, 0.50), (x + w, -l, 0.50), (x - w, -l, 0.50)], "black")
    r, taken = 0.028575, []
    for m in BALLS:
        while True:
            p = V(x + random.uniform(-0.50, 0.50), random.uniform(-1.1, 1.1), bed + r)
            if all((p - q).length > 0.09 for q in taken):
                break
        taken.append(p)
        sphere(b, p, r, m)


def ring(b, x, dark, glow, slim=0.146):
    """A lamp: a dark frame about the size of the table, shining down. As arena_lamp.gd."""
    for sx, sy, w, d in ((0.715, 0, slim, 2.82), (-0.715, 0, slim, 2.82), (0, 1.337, 1.43 - slim, slim), (0, -1.337, 1.43 - slim, slim)):
        if dark:
            b.box((x + sx, sy, LAMP + 0.03), (w + (0.024 if w < 0.2 else 0), d + 0.024, 0.055), dark, None, "", 0.5)
        n = 6
        for i in range(n):
            a, c = ((sy - d / 2 + d * i / n, sy - d / 2 + d * (i + 1) / n) if d > w else (sx - w / 2 + w * i / n, sx - w / 2 + w * (i + 1) / n))
            q = [(x + sx - w / 2, c), (x + sx + w / 2, c), (x + sx + w / 2, a), (x + sx - w / 2, a)] if d > w else [(x + a, sy + d / 2), (x + c, sy + d / 2), (x + c, sy - d / 2), (x + a, sy - d / 2)]
            b.face([(*p, LAMP) for p in q], glow)
    if dark:
        for e in (-1, 1):
            for q in (-1, 1):
                b.tube((x + e * 0.715, q * 1.07, LAMP + 0.05), (x + e * 0.715, q * 1.07, H), 0.003, "black", 5)


def cues(b, x, y, turn, n=6):
    """A rack on the wall behind, looking along `turn`."""
    r = Matrix.Rotation(turn, 3, "Z")
    at = lambda px, py, z: V(x, y, z) + r @ V(px, py)
    long = n * 0.13 + 0.10
    b.box(at(0.03, 0, 1.36), (0.05, long, 0.07), "oak", r, "-x", 0.3)
    b.box(at(0.05, 0, 0.42), (0.10, long, 0.05), "oak", r, "-x", 0.3)
    for i in range(n):
        py = (i - (n - 1) / 2) * 0.13
        m = random.choice(("oak", "black", "b7", "b2", "black"))
        b.tube(at(0.065, py, 0.445), at(0.060, py, 1.16), 0.0145, m, 8, 0.4, r2=0.0105)
        b.tube(at(0.060, py, 1.16), at(0.050, py, 1.90), 0.0105, "maple", 8, 0.4, r2=0.0065)


def counter(b):
    x, y = 8.6, -Y
    b.box((x, y + 1.00, 0.53), (3.6, 0.50, 1.06), "oak", None, "-z", 0.3)
    b.box((x, y + 1.00, 1.08), (3.8, 0.66, 0.045), "black", None, "", 0.35)
    for k in range(3):
        z = 1.35 + k * 0.40
        b.box((x, y + 0.13, z), (3.4, 0.24, 0.03), "oak", None, "-y", 0.35)
        b.box((x, y + 0.03, z + 0.022), (3.4, 0.02, 0.012), "warm", None, "-y-z", 0.5)
        for i in range(17):
            if random.random() < 0.15:
                continue
            bx, h = x - 1.6 + i * 0.20 + random.uniform(-0.03, 0.03), random.uniform(0.15, 0.20)
            m = random.choice(list(GLASS))
            for z0, z1, r0, r1 in ((0.016, h, 0.036, 0.036), (h, h + 0.04, 0.036, 0.013), (h + 0.04, h + 0.10, 0.013, 0.012)):
                b.tube((bx, y + 0.14, z + z0), (bx, y + 0.14, z + z1), r0, m, 8, r2=r1, caps=z0 > h)
    for i in range(4):
        sx, sy = x - 1.35 + i * 0.9, y + 1.62
        b.tube((sx, sy, 0), (sx, sy, 0.02), 0.19, "chrome", 20, caps=True)
        b.tube((sx, sy, 0.02), (sx, sy, 0.70), 0.022, "chrome", 10, 0.25)
        b.tube((sx, sy, 0.70), (sx, sy, 0.77), 0.175, "leather", 22, caps=True, r2=0.165)


def furniture():
    b = Build("furniture")
    for x in (-4.55, -2.75, -0.95, 0.95, 2.75, 4.55, 6.75):
        bench(b, x, Y - 0.32, -TAU / 4)
    for x in (-3.65, 1.85, 5.65):
        side_table(b, x, Y - 0.40)
    for x in (-3.0, -0.9, 1.2, 3.0):
        bench(b, x, -Y + 0.36, TAU / 4)
    side_table(b, 0.15, -Y + 0.42)
    side_table(b, 2.1, -Y + 0.42)
    for y in (-2.6, -0.9, 0.8, 2.5):
        cues(b, X0, y, 0.0)
        cues(b, X1, y + 0.4, TAU / 2)
    cues(b, 8.6, Y, -TAU / 4, 10)
    cues(b, 5.6, -Y, TAU / 4, 7)
    counter(b)
    return b.done()


def others():
    b = Build("tables")
    for x in TABLES:
        pool_table(b, x)
    return b.done()


def lamps():
    b = Build("lamps")
    for x in TABLES:
        ring(b, x, "black", "led")
    return b.done()


def lights():
    """The game's own lamp, and what every lamp lets go up to the ceiling."""
    b = Build("lamp")
    ring(b, 0, "", "panel")
    for x, w in ((0, 34), *((x, 20) for x in TABLES)):
        li = bpy.data.lights.new("up", "AREA")
        li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", 1.3, 2.7, w, (1.0, 0.95, 0.88)
        ob = bpy.data.objects.new("up", li)
        ob.location, ob.rotation_euler = (x, 0, LAMP + 0.09), (math.pi, 0, 0)
        ob.visible_camera = False
        scene.collection.objects.link(ob)
    long = X1 - X0
    for e, w, c in ((1, 26, (0.55, 0.74, 1.0)), (-1, 20, (1.0, 0.80, 0.58))):      # a wash down either long wall
        li = bpy.data.lights.new("wash", "AREA")
        li.shape, li.size, li.size_y, li.energy, li.color, li.spread = "RECTANGLE", long - 1, 0.12, w, c, math.radians(140)
        ob = bpy.data.objects.new("wash", li)
        ob.location, ob.rotation_euler = ((X0 + X1) / 2, e * (Y - 0.75), H - 0.10), (e * math.radians(30), 0, 0)
        ob.visible_camera = False
        scene.collection.objects.link(ob)
    return b.done()


def table():
    """Stands in for the game's table: only its shadow counts."""
    b = Build("table")
    b.face([(-19, -19, -0.05), (19, -19, -0.05), (19, 19, -0.05), (-19, 19, -0.05)], "bar")
    b.box((0, 0, 0.66), (1.48, 2.74, 0.10), "table")
    ob = b.done()
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "..", "table", "table_prism.glb"))
    for o in set(scene.objects) - before:
        o.location.z += 0.72
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(MAT["table"])
        o.parent = ob
    return ob


FLOOR, WALLS, CEILING, FURNITURE, TABLES_OB, LAMPS = floor(), walls(), ceiling(), furniture(), others(), lamps()
LAMP_OB = lights()
TABLE = table()

world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.13, 0.20, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.010

CAMERAS = {
    "wide": ((-2.1, -4.0, 1.75), (1.45, 1.6, 0.90), 21),
    "eye": ((0.10, -1.75, 1.06), (0.0, 0.0, 0.74), 24),
    "back": ((-1.9, 3.9, 1.75), (2.0, -1.8, 0.90), 21),
    "bench": ((0.6, 2.6, 1.10), (1.9, 4.9, 0.55), 30),
}
args = sys.argv[sys.argv.index("--") + 1:]
print("tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"})
if args[0] == "film":
    film(os.path.abspath(args[1]), (TABLE, *TABLE.children, LAMP_OB))
if args[0] == "look":
    develop()
    for w in args[2:] or ["wide"]:
        look(os.path.abspath(args[1]).replace(".png", "_%s.png" % w), *CAMERAS[w])

if args[0] == "bake":
    k = float(os.environ.get("BAKE_K", "1"))
    if "BAKE_FINE" in os.environ:             # for the Ultra level: the floor alone, twice as fine
        bake_picture(FLOOR, 4096, int(420 * k), OUT)
        sys.exit()
    bake_picture(FLOOR, 2048 if k >= 1 else 1024, int(420 * k), OUT)
    for ob in (WALLS, CEILING, FURNITURE, TABLES_OB, LAMPS):
        bake_corners(ob, int(700 * k), paints(METAL), GLOW, SHINE, ("mural", "poster", "sign", "slat", "wall", "cloth"))
        shine_back(ob, ROUGH)
    for o in [*TABLE.children, TABLE, LAMP_OB]:
        bpy.data.objects.remove(o)
    export(os.path.join(OUT, "club.glb"))
