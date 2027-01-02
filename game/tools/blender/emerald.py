# Copyright (c) 2026 Bida Sim fork authors.
#
# emerald.py — builds the Emerald Arena and bakes its light, the way studio.py does the studio:
# ribbed carpet in a rounded ring of desks with screens in them, white lines of light, two
# leather armchairs, two television cameras, rows of empty seats in the dark. Run from game/:
#   blender -b --python tools/blender/emerald.py -- look out.png [camera ...]   pictures
#   blender -b --python tools/blender/emerald.py -- bake                        assets/emerald/
#   blender -b --python tools/blender/emerald.py -- film <folder>               what shines mirrors: film.py, film.gd
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hall_kit
from hall_kit import MAT, TAU, Build, art_material, bake_corners, bake_picture, develop, export, film, look, material, paints, scene, shine_back, spot, tip_up, unfold

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "emerald"))
ART = os.path.join(OUT, "art.webp")
RING = (4.5, 6.0, 2.2)             # inner foot of the desks: half size x, y, radius of the corners
GATE = 1.7                         # half width of the way in, behind the head of the table
CARPET = (5.0, 6.5)                # half size of its picture
SIDE, END = 7.2, 8.7               # where the seats begin
ROWS, RISE, DEPTH = 6, 0.36, 0.82
LAMP, GRID = 3.85, 5.4
WARM, MINT = (1.0, 0.90, 0.76), (0.25, 1.0, 0.68)
hall_kit.HALF_RANGE = 4.0          # as in film_hall.gdshader
GLOW = {"art": 0.05, "shelf": 0.08, "screen": 0.13, "monitor": 0.058}      # how much a print shines by itself

LED = 0.32
METAL = {"steel": (0.95, 0.96, 0.98), "chrome": (1.3, 1.32, 1.35), "brass": (0.95, 0.60, 0.26)}      # more than they scatter: what they mirror
ROUGH = {"desk": 0.35, "chrome": 0.25, "brass": 0.30, "leather": 0.50, "steel": 0.30, "body": 0.50, "dark": 0.50}

MAT.update({
    "carpet": material("carpet", (0.084, 0.078, 0.069), 0.16, 5.0),
    "floor2": material("floor2", (0.030, 0.031, 0.032), 0.30, 1.6),
    "step": material("step", (0.040, 0.042, 0.044), 0.35, 2.5),
    "seat": material("seat", (0.033, 0.090, 0.078)),
    "shell": material("shell", (0.020, 0.021, 0.022)),
    "desk": material("desk", (0.040, 0.039, 0.037)),
    "dark": material("dark", (0.014, 0.014, 0.015)),
    "body": material("body", (0.026, 0.026, 0.028)),
    "steel": material("steel", (0.40, 0.41, 0.42)),
    "chrome": material("chrome", (0.62, 0.64, 0.66)),
    "brass": material("brass", (0.42, 0.27, 0.11)),
    "leather": material("leather", (0.47, 0.375, 0.255)),
    "seam": material("seam", (0.36, 0.285, 0.190)),
    "towel": material("towel", (0.70, 0.68, 0.64)),
    "table": material("table", (0.03, 0.03, 0.03)),
    "red": material("red", (0.42, 0.020, 0.018)),
    "led": material("led", (0.90, 1.0, 0.96), emit=LED),
    "panel": material("panel", (1.0, 0.93, 0.82), emit=5.0),
    "lens": material("lens", (1.0, 0.95, 0.88), emit=14.0),
    **{k: art_material(k, g, ART) for k, g in GLOW.items()},
})
SHINE = {"led": (LED * 0.90, LED, LED * 0.96)}
V = lambda x, y, z=0.0: Vector((x, y, z))


def ring_at(s, d=0.0):
    """A point of the ring, `s` metres along it from the middle of the way in, counted
    against the clock as seen from above; `d` outwards. And the way out."""
    x, y, r = RING
    legs = [(x - r, None), (r * TAU / 4, (x - r, r - y, -90)), (2 * (y - r), None), (r * TAU / 4, (x - r, y - r, 0)), (2 * (x - r), None),
            (r * TAU / 4, (r - x, y - r, 90)), (2 * (y - r), None), (r * TAU / 4, (r - x, r - y, 180)), (x - r, None)]
    at, way = V(0, -y), V(1, 0)
    s %= around()
    for long, turn in legs:
        q = min(s, long)
        if turn:
            a = math.radians(turn[2]) + q / r
            n = V(math.cos(a), math.sin(a))
            at, way = V(turn[0], turn[1]) + n * r, V(-n.y, n.x)
        else:
            at = at + way * q
        s -= q
        if s <= 1e-9:
            break
    n = V(way.y, -way.x)
    return at + n * d, n


def around():
    x, y, r = RING
    return 4 * (x - r) + 4 * (y - r) + TAU * r


# The section of a desk, from its foot inside, over the top, to its foot outside: distance
# from the ring, height, what the piece that ends there is made of, in how many bands.
SECTION = [(0.05, 0.0, None, 1), (0.05, 0.05, "dark", 1), (0.0, 0.05, "dark", 1), (0.05, 0.46, "panel_art", 3), (0.07, 0.485, "led", 1),
           (0.50, 0.50, "ledge_art", 4), (0.60, 1.16, "screen_art", 5), (0.555, 1.175, "dark", 1), (0.548, 1.205, "led", 1), (0.548, 1.25, "desk", 1),
           (1.32, 1.27, "desk", 3), (1.35, 1.24, "desk", 1), (1.35, 0.0, "outside", 4)]


def carpet():
    b = Build("floor")
    x, y = CARPET
    b.face([(-x, -y, 0), (x, -y, 0), (x, y, 0), (-x, y, 0)], "carpet", [(0, 0), (1, 0), (1, 1), (0, 1)])
    return b.done()


def sweep(b, s0, s1, kind, foot):
    """One desk from s0 to s1; `kind` its screen, `foot` the print under it."""
    n = max(2, round((s1 - s0) / 0.17))
    at = lambda s, d, z: ring_at(s, d)[0] + V(0, 0, z)
    for (d0, z0, *_), (d1, z1, mat, m) in zip(SECTION, SECTION[1:]):
        rect = {"screen_art": (0, 300 * kind, 2048, 300), "ledge_art": (0, 900 + 100 * kind, 2048, 100), "panel_art": (0, 1200 + 200 * foot, 2048, 200)}.get(mat)
        paint = {"screen_art": "screen", "ledge_art": "shelf", "panel_art": "art", "outside": "desk"}.get(mat, mat)
        for i in range(n):
            a, c = s0 + (s1 - s0) * i / n, s0 + (s1 - s0) * (i + 1) / n
            for j in range(m):
                (da, za), (dc, zc) = ((d0 + (d1 - d0) * k / m, z0 + (z1 - z0) * k / m) for k in (j, j + 1))
                uv = None
                if rect:                             # seen from inside, left to right runs against s
                    x, y, w, h = rect
                    # the shelf: its far edge meets the screen, that is the top of its picture
                    u0, u1 = (x + w * (1 - i / n)) / 2048, (x + w * (1 - (i + 1) / n)) / 2048
                    v0, v1 = (1 - (y + h * (1 - k / m)) / 2048 for k in (j, j + 1))
                    uv = [(u1, v0), (u0, v0), (u0, v1), (u1, v1)]
                b.face([at(c, da, za), at(a, da, za), at(a, dc, zc), at(c, dc, zc)], paint, uv, not rect)


def rib(b, s, wide=0.028):
    """The white line between two desks, up over panel, shelf and screen."""
    at = lambda q, d, z: ring_at(q, d)[0] + V(0, 0, z)
    pts = [(0.0, 0.03), (0.05, 0.48), (0.50, 0.52), (0.595, 1.18)]
    pts = [(d - 0.022, z + (0.012 if 0 < i < 3 else 0)) for i, (d, z) in enumerate(pts)]
    for (d0, z0), (d1, z1) in zip(pts, pts[1:]):
        b.face([at(s + wide / 2, d0, z0), at(s - wide / 2, d0, z0), at(s - wide / 2, d1, z1), at(s + wide / 2, d1, z1)], "led")
        for e in (-1, 1):
            q = [at(s + e * wide / 2, d0, z0), at(s + e * wide / 2, d1, z1), at(s + e * wide / 2, d1 + 0.03, z1 - 0.03), at(s + e * wide / 2, d0 + 0.03, z0 - 0.03)]
            b.face(q if e < 0 else q[::-1], "dark")


def desks():
    b = Build("boards")
    x, y, r = RING
    corner, side = r * TAU / 4, y - r
    cuts = [GATE, x - r + corner]
    for long in (side, side, corner, 2 * (x - r), corner, side, side):
        cuts.append(cuts[-1] + long)
    cuts.append(around() - GATE)
    kinds = [1, 2, 1, 1, 0, 1, 1, 2, 1]
    for i, (s0, s1) in enumerate(zip(cuts, cuts[1:])):
        sweep(b, s0, s1, kinds[i], i % 2)
        if i:
            rib(b, s0)
    at = lambda s, d, z: ring_at(s, d)[0] + V(0, 0, z)
    for s, e in ((cuts[0], 1), (cuts[-1], -1)):      # the two ends by the way in: closed, with a line of light round them
        pts = [(d, z) for d, z, *_ in SECTION]
        mid = (0.95, 0.35)
        for (d0, z0), (d1, z1) in zip(pts, pts[1:] + pts[:1]):
            q = [at(s, *mid), at(s, d0, z0), at(s, d1, z1)]
            b.face(q if e < 0 else q[::-1], "desk")
        line = [(0.0, 0.05), (0.05, 0.47), (0.50, 0.50), (0.56, 1.22), (0.60, 1.26)]
        for (d0, z0), (d1, z1) in zip(line, line[1:]):
            b.tube(at(s - e * 0.006, d0, z0), at(s - e * 0.006, d1, z1), 0.014, "led", 6)
        b.sheet(at(s - e * 0.012, 1.31 if e > 0 else 0.66, 0.28), at(s, 0.66 if e > 0 else 1.31, 0) - at(s, 1.31 if e > 0 else 0.66, 0), (0, 0, 0.236), "art", (900, 1620, 1100, 400), 3, 2)
    run = cuts[-1] - cuts[0]                         # the rail on top, along the outer edge
    n = round(run / 0.24)
    for i in range(n):
        a, c = cuts[0] + 0.06 + (run - 0.12) * i / n, cuts[0] + 0.06 + (run - 0.12) * (i + 1) / n
        b.tube(at(a, 1.22, 1.42), at(c, 1.22, 1.42), 0.021, "chrome", 8)
        if i % 7 == 0 or i == n - 1:
            b.tube(at(a if i < n - 1 else c, 1.22, 1.26), at(a if i < n - 1 else c, 1.22, 1.42), 0.014, "chrome", 6)
    for q in (-1, 1):                                # a monitor over each corner behind the table
        p, out = ring_at(around() / 2 + q * (x - r + corner * 0.36), 1.02)
        u = V(-out.y, out.x)                         # to its left as seen from the table
        turn = Matrix((-u, out, V(0, 0, 1))).transposed() @ Matrix.Rotation(-0.10, 3, "X")
        c = p + V(0, 0, 1.98)
        f = lambda a, o, h: c + turn @ V(a, o, h)
        b.sheet(f(-0.56, -0.031, -0.35), turn @ V(1.12, 0, 0), turn @ V(0, 0, 0.70), "monitor", (180, 1620, 640, 400), 5, 4)
        b.box(c, (1.16, 0.05, 0.74), "body", turn, cut=0.4)
        b.tube(p + V(0, 0, 1.26), c, 0.028, "steel", 8, 0.3)
        b.box(p + V(0, 0, 1.275), (0.34, 0.26, 0.02), "body", turn)
    return b.done()


def armchair(b, x, y, a):
    """A tub chair looking along `a`: one thick padded band runs up from the end of an arm,
    round the back and out to the other; stitched channels in the back, a flat cushion, a
    brass sled under it."""
    r = Matrix.Rotation(a, 3, "Z")
    BIG = 1.08
    at = lambda px, py, z: V(x, y, z * BIG) + r @ V(px * BIG, py * BIG)
    R, THICK, LOW, CX, FRONT = 0.345, 0.145, 0.150, -0.03, 0.37     # the middle of the band; its foot; where the back begins to turn
    ARM, ARC = FRONT - CX, math.pi * R
    CHANNELS, PER, ROUND = 11, 8, 0.060
    ends = [0.0, 0.004, 0.014, 0.030, 0.046, ROUND]
    arm = [ROUND + (ARM - ROUND) * i / 5 for i in range(1, 5)]
    way = ends + arm + [ARM + ARC * i / (CHANNELS * PER) for i in range(CHANNELS * PER + 1)]
    way += [2 * ARM + ARC - s for s in (ends + arm)[::-1]]
    smooth = lambda k: (lambda c: c * c * (3 - 2 * c))(max(0.0, min(1.0, k)))
    rings = []
    for s in way:
        back = min(s, 2 * ARM + ARC - s)                    # from the nearer end
        if s < ARM:
            c, n = V(FRONT - s, R), V(0, -1)
        elif s > ARM + ARC:
            c, n = V(FRONT - (2 * ARM + ARC - s), -R), V(0, 1)
        else:
            th = math.pi / 2 + (s - ARM) / R
            c, n = V(CX + math.cos(th) * R, math.sin(th) * R), V(-math.cos(th), -math.sin(th))
        end = math.sqrt(max(0.0, 1 - (1 - min(1.0, back / ROUND)) ** 2))      # the arms end round
        half = THICK / 2 * (0.42 + 0.58 * end)
        high = 0.585 + 0.205 * smooth((back - 0.26) / 0.40) - 0.035 * (1 - end)
        groove = 0.0
        if ARM <= s <= ARM + ARC:
            groove = 0.024 * (1 - abs(math.sin(math.pi * (s - ARM) / ARC * CHANNELS)) ** 0.55)
        side = [LOW + (high - half - LOW) * i / 5 for i in range(6)]
        ring = []
        for u, z in [(1, z) for z in side] + [(math.cos(q), high - half + half * math.sin(q)) for q in (math.pi * i / 8 for i in range(1, 8))] + [(-1, z) for z in side[::-1]]:
            lean = 0.035 * smooth((z - 0.35) / 0.45) * smooth((back - 0.30) / 0.35)      # the back leans out a little
            cut = groove * max(0.0, min(1.0, u + 0.55)) if z > 0.3 else 0.0
            p = c + n * (u * half - cut - lean)
            ring.append(at(p.x, p.y, z - (groove * 0.35 if abs(u) < 0.75 and z > 0.5 else 0.0)))
        rings.append(ring)
    m = len(rings[0])
    for p, q in zip(rings, rings[1:]):
        for k in range(m):
            b.face([p[k], p[(k + 1) % m], q[(k + 1) % m], q[k]], "leather", smooth=True)
    for k in range(m // 2):                                 # the two ends, from side to side
        for p in (rings[0], rings[-1]):
            quad = [p[k], p[k + 1], p[m - 2 - k], p[m - 1 - k]] if k + 1 < m // 2 else [p[k], p[k + 1], p[k + 2]]
            b.face(quad[::-1] if p is rings[0] else quad, "leather", smooth=True)

    hx, hy, mx = 0.345, R - THICK / 2 + 0.012, 0.040         # the seat: a box and a cushion with round corners
    def outline(inset, z, corner=0.055):
        out = []
        for i, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
            c = max(0.012, corner - inset * 0.5)
            for j in range(6):
                q = TAU / 4 * (i + j / 5)
                out.append((mx + sx * (hx - inset - c) + c * math.cos(q), sy * (hy - inset - c) + c * math.sin(q), z))
            e = ((-1, 1), (-1, -1), (1, -1), (1, 1))[i]       # the straight run to the next corner, in pieces
            p, d = out[-1], (mx + e[0] * (hx - inset - c), e[1] * (hy - inset - c))
            stop = (d[0] + c * math.cos(TAU / 4 * (i + 1)), d[1] + c * math.sin(TAU / 4 * (i + 1)))
            out += [(p[0] + (stop[0] - p[0]) * j / 5, p[1] + (stop[1] - p[1]) * j / 5, z) for j in range(1, 5)]
        return [at(*p) for p in out]
    layers = [(0.012, LOW), (0.004, LOW + 0.012), (0.004, 0.262), (0.014, 0.274), (0.014, 0.280), (0.002, 0.292), (0.0, 0.310), (0.0, 0.382), (0.005, 0.402), (0.017, 0.417), (0.040, 0.425), (0.100, 0.430), (0.180, 0.433)]
    prev = outline(*layers[0])
    b.face(prev[::-1], "leather")
    for inset, z in layers[1:]:
        cur = outline(inset, z)
        for i in range(len(cur)):
            j = (i + 1) % len(cur)
            b.face([prev[i], prev[j], cur[j], cur[i]], "seam" if z in (0.274, 0.280) else "leather", smooth=True)
        prev = cur
    b.face(prev, "leather", smooth=True)

    for e in (-1, 1):                                       # the sled: a flat loop on either side, two bars across
        loop = [(-0.27, e * 0.27, LOW - 0.006), (0.33, e * 0.33, LOW - 0.006), (0.33, e * 0.33, 0.010), (-0.27, e * 0.27, 0.010)]
        for p, q in zip(loop, loop[1:] + loop[:1]):
            b.tube(at(*p), at(*q), 0.011, "brass", 8, 0.15)
    for px, w in ((-0.27, 0.27), (0.33, 0.33)):
        b.tube(at(px, -w, LOW - 0.006), at(px, w, LOW - 0.006), 0.011, "brass", 8, 0.15)


def side_table(b, x, y, a):
    """Brass and dark glass; a bottle, a glass, a rolled towel."""
    r = Matrix.Rotation(a, 3, "Z")
    at = lambda px, py, z: V(x, y, z) + r @ V(px, py)
    w, h = 0.25, 0.47
    c = [(-w, -w), (w, -w), (w, w), (-w, w)]
    for i in range(4):
        p, q = c[i], c[(i + 1) % 4]
        b.tube(at(*p, 0), at(*p, h), 0.010, "brass", 6, 0.25)
        for z in (0.010, h):
            b.tube(at(*p, z), at(*q, z), 0.010, "brass", 6, 0.25)
    b.box(at(0, 0, h + 0.008), (2 * w, 2 * w, 0.014), "body", r, cut=0.17)
    z = h + 0.015
    b.tube(at(0.11, 0.08, z), at(0.11, 0.08, z + 0.17), 0.034, "body", 14)
    b.tube(at(0.11, 0.08, z + 0.17), at(0.11, 0.08, z + 0.21), 0.034, "body", 14, r2=0.014)
    b.tube(at(0.11, 0.08, z + 0.21), at(0.11, 0.08, z + 0.25), 0.015, "steel", 10, caps=True)
    b.tube(at(0.15, -0.07, z), at(0.15, -0.07, z + 0.085), 0.030, "steel", 12, caps=True, r2=0.034)
    p, q = at(-0.15, -0.16, z + 0.048), at(-0.07, 0.15, z + 0.048)
    b.tube(p, q, 0.048, "towel", 16, 0.12, caps=True)
    for e in (p, q):                                 # the roll, seen from its ends
        d = (e - (p + q) / 2).normalized()
        b.tube(e, e + d * 0.004, 0.030, "seam", 12, caps=True)
        b.tube(e, e + d * 0.007, 0.022, "towel", 12, caps=True)


def hoop(b, c, r, thick, mat, n=24):
    p = [c + V(math.cos(TAU * i / n) * r, math.sin(TAU * i / n) * r) for i in range(n)]
    for i in range(n):
        b.tube(p[i], p[(i + 1) % n], thick, mat, 6)


def camera(b, x, y):
    """A studio camera on its rolling pedestal, looking at the table."""
    a = math.atan2(-y, -x)
    c = V(x, y)
    up = lambda z: V(x, y, z)
    for i in range(3):
        q = a + TAU * (i + 0.5) / 3
        d = V(math.cos(q), math.sin(q))
        side = V(-d.y, d.x)
        b.tube(up(0.62) + d * 0.05, c + d * 0.56 + V(0, 0, 0.17), 0.026, "body", 8, 0.2)
        b.tube(up(0.24) + d * 0.04, c + d * 0.54 + V(0, 0, 0.15), 0.020, "body", 8, 0.2)
        b.box(c + d * 0.58 + V(0, 0, 0.17), (0.09, 0.10, 0.09), "body", Matrix.Rotation(q, 3, "Z"), cut=0.06)
        b.box(c + d * 0.58 + V(0, 0, 0.225), (0.05, 0.06, 0.03), "red", Matrix.Rotation(q, 3, "Z"))
        for e in (-1, 1):
            w = c + d * 0.58 + side * e * 0.045 + V(0, 0, 0.062)
            b.tube(w - side * 0.016, w + side * 0.016, 0.062, "dark", 16, caps=True)
            b.tube(w + side * e * 0.0165, w + side * e * 0.019, 0.030, "body", 12, caps=True)
    b.tube(up(0.20), up(0.72), 0.085, "body", 18, 0.15, caps=True)
    b.tube(up(0.72), up(0.75), 0.092, "red", 18, caps=True)
    b.tube(up(0.72), up(1.12), 0.058, "body", 16, 0.15)
    b.tube(up(1.12), up(1.24), 0.038, "steel", 14)
    hoop(b, up(0.98), 0.225, 0.013, "chrome")        # the ring it is steered by
    for i in range(3):
        d = V(math.cos(a + TAU * i / 3), math.sin(a + TAU * i / 3))
        b.tube(up(0.95) + d * 0.05, up(0.98) + d * 0.22, 0.009, "body", 6)
    r = Matrix.Rotation(a, 3, "Z") @ Matrix.Rotation(math.radians(8), 3, "Y")
    o = up(1.52)
    f = lambda px, py, pz: o + r @ V(px, py, pz)
    b.tube(up(1.23), up(1.32), 0.075, "body", 18, caps=True, r2=0.060)
    b.box(f(0.0, 0, -0.165), (0.17, 0.16, 0.09), "body", r, cut=0.08)      # the head, a red knob either side
    for e in (-1, 1):
        b.tube(f(0.02, e * 0.08, -0.165), f(0.02, e * 0.105, -0.165), 0.028, "red", 12, caps=True)
        b.tube(f(-0.05, e * 0.09, -0.17), f(-0.50, e * 0.20, -0.27), 0.011, "steel", 8, 0.15)       # the bars it is panned with
        b.tube(f(-0.42, e * 0.180, -0.252), f(-0.55, e * 0.212, -0.281), 0.019, "dark", 10, caps=True)
    b.box(f(-0.02, 0, -0.108), (0.34, 0.09, 0.022), "steel", r, cut=0.12)
    b.box(f(-0.10, 0, 0.005), (0.34, 0.145, 0.20), "body", r, cut=0.07)
    b.box(f(-0.31, 0, -0.005), (0.09, 0.115, 0.17), "dark", r, cut=0.07)                            # its battery
    b.box(f(-0.10, 0.0745, 0.03), (0.22, 0.006, 0.09), "steel", r, cut=0.08)
    b.box(f(0.20, 0, 0.0), (0.28, 0.165, 0.175), "body", r, cut=0.07)                               # the long lens
    b.tube(f(0.34, 0, 0), f(0.47, 0, 0), 0.078, "body", 20, 0.07)
    b.tube(f(0.40, 0, 0), f(0.425, 0, 0), 0.083, "steel", 20)
    b.tube(f(0.47, 0, 0), f(0.55, 0, 0), 0.082, "dark", 20, r2=0.108)
    b.tube(f(0.475, 0, 0), f(0.478, 0, 0), 0.070, "floor2", 20, caps=True)
    for px in (-0.20, 0.03):                         # the grip on top, the finder with its hood
        b.tube(f(px, 0, 0.10), f(px, 0, 0.165), 0.010, "body", 8)
    b.tube(f(-0.23, 0, 0.165), f(0.07, 0, 0.165), 0.016, "body", 10, 0.1, caps=True)
    b.tube(f(0.0, 0.0, 0.16), f(0.0, 0.0, 0.22), 0.013, "steel", 8)
    b.box(f(-0.02, 0, 0.285), (0.10, 0.23, 0.15), "body", r, cut=0.08)
    b.box(f(-0.12, 0, 0.285), (0.11, 0.21, 0.13), "dark", r, "-x", 0.08)
    b.box(f(0.035, 0.0, 0.378), (0.03, 0.05, 0.022), "red", r)
    b.tube(f(0.07, -0.10, 0.12), f(0.29, -0.10, 0.12), 0.019, "dark", 10, 0.1, caps=True)           # the microphone
    b.box(f(0.08, -0.085, 0.10), (0.03, 0.03, 0.05), "body", r)
    # its cable: down from the back, over the carpet, out by the way in
    e = 1 if x > 0 else -1
    pts = [f(-0.34, 0.02, -0.06), up(0.80) - V(math.cos(a), math.sin(a)) * 0.26, V(x - e * 0.05, y - 0.55, 0.012), V(x - e * 0.55, y - 0.62, 0.012), V(x - e * 1.05, y - 0.95, 0.012), V(e * 1.35, -6.3, 0.012), V(e * 1.25, -7.6, 0.012)]
    curve = lambda p0, p1, p2, p3, t: 0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3)
    line = []
    for i in range(len(pts) - 1):
        q = [pts[max(0, i - 1)], pts[i], pts[i + 1], pts[min(len(pts) - 1, i + 2)]]
        line += [curve(*q, k / 7) for k in range(7)]
    for p in line:
        p.z = max(p.z, 0.011)
    for p, q in zip(line, line[1:] + pts[-1:]):
        b.tube(p, q, 0.009, "dark", 6)


def furniture():
    b = Build("furniture")
    for e in (-1, 1):
        armchair(b, e * 2.55, 5.02, math.atan2(-5.02, -e * 2.55) + e * 0.10)
        side_table(b, e * 3.42, 4.62, e * 0.45)
        camera(b, e * 3.35, -4.72)
    return b.done()


def stands():
    """The dark floor round the ring, the steps under the seats."""
    b = Build("stands")
    n = 44
    for i in range(n):
        s0, s1 = (GATE + (around() - 2 * GATE) * k / n for k in (i, i + 1))
        (p, a), (q, c) = ring_at(s0, 1.34), ring_at(s1, 1.34)
        b.face([p, p + a * 8, q + c * 8, q], "floor2")
    b.face([V(-GATE - 0.01, -6.45, -0.002), V(-GATE - 0.01, -15.3, -0.002), V(GATE + 0.01, -15.3, -0.002), V(GATE + 0.01, -6.45, -0.002)], "floor2")
    for turn, start, half in BLOCKS:
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        at = lambda d, s, z: r @ V(d, s, z)
        for k in range(ROWS + 1):
            d, z, deep = start + k * DEPTH, 0.22 + k * RISE, DEPTH if k < ROWS else 2.0
            low = 0 if k == 0 else z - RISE
            b.face([at(d, half, low), at(d, -half, low), at(d, -half, z), at(d, half, z)], "step")
            b.face([at(d, half, z), at(d, -half, z), at(d + deep, -half, z), at(d + deep, half, z)], "step")
            for e in (-1, 1):
                q = [at(d, e * half, 0), at(d + deep, e * half, 0), at(d + deep, e * half, z), at(d, e * half, z)]
                b.face(q if e < 0 else q[::-1], "step")
    return b.done()


BLOCKS = [(0, SIDE, 6.3), (180, SIDE, 6.3), (90, END, 5.3), (270, END, 5.3)]


def seats():
    b = Build("seats")
    for turn, start, half in BLOCKS:
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        n = int((half - 0.15) * 2 / 0.56)
        for k in range(ROWS):
            for i in range(n):
                s = (i - (n - 1) / 2) * 0.56
                if (abs(s) < 0.60 and turn != 90) or (turn == 270 and abs(s) < GATE):
                    continue                         # the aisles, and the way in
                tip_up(b, lambda x, y, z: r @ V(start + k * DEPTH + x, s + y, 0.22 + k * RISE + z), r, i == 0, "seat")
    return b.done()


def truss(b, a, c, w=0.40, bay=0.60, r=0.022):
    a, c = Vector(a), Vector(c)
    d = (c - a).normalized()
    x = V(0, 0, 1)
    y = d.cross(x)
    n = max(1, round((c - a).length / bay))
    chord = [(x * p + y * q) * w / 2 for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for o in chord:
        b.tube(a + o, c + o, r, "body", 6, 0.9)
    for k in range(n):
        p, q = a.lerp(c, k / n), a.lerp(c, (k + 1) / n)
        for i in range(4):
            o1, o2 = chord[i], chord[(i + 1) % 4]
            if (k + i) % 2:
                o1, o2 = o2, o1
            b.tube(p + o1, q + o2, r * 0.5, "body", 4)


CANS = []                          # where, aimed at, watts, colour, angle
TX, TY = 4.4, 5.8                  # the square of truss


def cans():
    z = GRID - 0.36
    for e in (-1, 1):
        CANS.append((V(e * 1.9, TY, z), V(e * 2.75, 4.95, 0.3), 95, WARM, 34))          # an armchair each
        CANS.append((V(e * TX, -3.2, z), V(e * 3.35, -4.72, 0.9), 60, (0.80, 0.92, 1.0), 36))      # a camera each
        for q in (-3.4, 0.0, 3.4):
            CANS.append((V(e * TX, q, z), V(e * (SIDE + 2.4), q * 1.2, 1.4), 55, MINT, 62))
        for q in (-2.6, 2.6):
            CANS.append((V(q, e * TY, z), V(q * 1.2, e * (END + 2.4), 1.4), 55, MINT, 62))


def rigging():
    b = Build("rigging")
    for e in (-1, 1):
        truss(b, (-TX, e * TY, GRID), (TX, e * TY, GRID))
        truss(b, (e * TX, -TY, GRID), (e * TX, TY, GRID))
        truss(b, (e * 1.2, -TY, GRID), (e * 1.2, TY, GRID), 0.34)
        x = e * 1.2                                  # a bank: five double panels in a dark tray, flaps along it
        b.box(V(x, 0, LAMP + 0.10), (0.96, 5.2, 0.14), "body", cut=0.6)
        for q in (-1, 1):
            b.box(V(x + q * 0.56, 0, LAMP - 0.02), (0.24, 5.2, 0.012), "steel", Matrix.Rotation(q * math.radians(52), 3, "Y"), cut=0.52)
        for y in (-2.0, 2.0):
            b.tube(V(x, y, LAMP + 0.15), V(x, y, GRID - 0.15), 0.020, "body", 6)
    for at, to, *_ in CANS:
        d = (to - at).normalized()
        b.tube(at - d * 0.32, at, 0.105, "body", 12, caps=True, r2=0.088)
        b.box((at - d * 0.18).xy.to_3d() + V(0, 0, GRID - 0.22), (0.20, 0.20, 0.09), "body")
    return b.done()


def lights():
    p, q = Build("panels"), Build("lenses")
    for e in (-1, 1):
        for i in range(5):
            for k in (-1, 1):
                x, y = e * 1.2 + k * 0.225, (i - 2) * 1.02
                for j in (-1, 1):
                    c = y + j * 0.235
                    p.face([V(x - 0.20, c + 0.215, LAMP), V(x + 0.20, c + 0.215, LAMP), V(x + 0.20, c - 0.215, LAMP), V(x - 0.20, c - 0.215, LAMP)], "panel")
    for at, to, watts, color, angle in CANS:
        d = (to - at).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        c = at + d * 0.004
        q.face([c + (x * math.cos(TAU * i / 12) + y * math.sin(TAU * i / 12)) * 0.080 for i in range(12)], "lens")
        spot(at + d * 0.03, to, watts, color, angle, 0.10, 0.9)
    return p.done(), q.done()


def table():
    """Stands in for the game's table: only its shadow counts."""
    b = Build("table")
    b.face([(-19, -19, -0.05), (19, -19, -0.05), (19, 19, -0.05), (-19, 19, -0.05)], "dark")
    b.box((0, 0, 0.66), (1.48, 2.74, 0.10), "table")
    ob = b.done()
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "..", "table", "table_wedge.glb"))
    for o in set(scene.objects) - before:
        o.location.z += 0.72
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(MAT["table"])
        o.parent = ob
    return ob


cans()
SEATS, FLOOR, DESKS, FURNITURE, STANDS, RIGGING = seats(), carpet(), desks(), furniture(), stands(), rigging()
PANELS, LENSES = lights()
TABLE = table()
LENSES.visible_diffuse = PANELS.visible_diffuse = False
for ob in scene.objects:
    if ob.type == "LIGHT":
        ob.data.energy *= 5.5
for e in (-1, 1):                  # the banks throw their light down on the table, not all round (table_light.py, banks)
    li = bpy.data.lights.new("bank", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color, li.spread = "RECTANGLE", 0.85, 5.0, 44, (1.0, 0.93, 0.82), math.radians(78)
    ob = bpy.data.objects.new("bank", li)
    ob.location, ob.rotation_euler = (e * 1.2, 0, LAMP - 0.05), (0, e * 0.22, 0)
    ob.visible_camera = False
    scene.collection.objects.link(ob)

world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.14, 0.20, 0.20, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.010

CAMERAS = {
    "wide": ((0.0, -9.6, 4.6), (0.0, 0.9, 0.55), 25),
    "eye": ((0.0, -4.0, 1.60), (0, 3.0, 0.85), 24),
    "chair": ((0.6, 2.4, 1.25), (3.0, 5.2, 0.70), 32),
    "front": ((1.75, 3.35, 1.05), (2.62, 4.98, 0.42), 27),
    "beside": ((1.2, 5.0, 1.00), (2.75, 4.95, 0.42), 25),
    "cam": ((1.5, -2.2, 1.45), (3.5, -5.0, 1.10), 30),
}
args = sys.argv[sys.argv.index("--") + 1:]
print("tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"})
if args[0] == "film":
    film(os.path.abspath(args[1]), (TABLE, *TABLE.children))
if args[0] == "look":
    develop()
    for w in args[2:] or ["wide"]:
        look(os.path.abspath(args[1]).replace(".png", "_%s.png" % w), *CAMERAS[w])

if args[0] == "bake":
    k = float(os.environ.get("BAKE_K", "1"))
    if "BAKE_FINE" in os.environ:             # for the Ultra level: the floor alone, twice as fine
        bake_picture(FLOOR, 4096, int(420 * k), OUT)
        sys.exit()
    unfold(STANDS)
    bake_picture(FLOOR, 2048 if k >= 1 else 1024, int(420 * k), OUT)
    bake_picture(STANDS, 1024, int(320 * k), OUT)
    for ob in (RIGGING, DESKS, FURNITURE, SEATS):
        bake_corners(ob, int(700 * k), paints(METAL), GLOW, SHINE, ("art", "shelf", "screen"))
        shine_back(ob, ROUGH)
    for o in [*TABLE.children, TABLE]:
        bpy.data.objects.remove(o)
    export(os.path.join(OUT, "emerald.glb"))
