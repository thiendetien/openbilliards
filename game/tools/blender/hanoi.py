# Copyright (c) 2026 Bida Sim fork authors.
#
# hanoi.py — builds the Hanoi arena and bakes its light, the way studio.py does the studio:
# a red carpet inside a rounded ring of printed boards, printed walls with a pair of white
# stairs at both ends, galleries of seats, a red truss, two banks of lamps, and stars.
# Run from game/:
#   blender -b --python tools/blender/hanoi.py -- look out.png [camera ...]   pictures
#   blender -b --python tools/blender/hanoi.py -- bake                        assets/hanoi/
#   blender -b --python tools/blender/hanoi.py -- film <folder>               what shines mirrors: film.py, film.gd
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hall_kit
from hall_kit import MAT, TAU, Build, art_material, bake_corners, bake_picture, chair, develop, export, film, look, material, paints, scene, shine_back, spot, tip_up, unfold

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "hanoi"))
ART = os.path.join(OUT, "art.webp")
RING = (4.6, 5.6, 2.6)             # inner foot of the boards: half size x, y, radius of the corners
BOARDS, TALL = 20, 0.80
CARPET = (4.9, 5.9)                # half size of its picture
END, STAIR = 10.4, 9.1             # the printed wall, and the front of the stairs before it
DECK = 2.9                         # height of the galleries over the ends
IN, OUTER = 2.9, 6.4               # the stairs: from here on the floor up to there
WIDE = 9.3                         # half width of the ends
SIDE, LOW = 8.2, 1.7               # the galleries along the sides: their front, their height
RISE, DEPTH = 0.36, 0.82
GRID, LAMP = 5.7, 3.85
random.seed(4)
hall_kit.HALF_RANGE = 4.0          # as in film_hall.gdshader
PRINT, SCREEN, LED = 0.009, 0.20, 0.88      # how much these shine by themselves
METAL = {"rail": (2.0, 1.95, 1.95), "alu": (0.80, 0.80, 0.84), "steel": (0.95, 0.88, 0.88), "chair": (0.17, 0.155, 0.15)}      # more than they scatter: what they mirror
ROUGH = {"rail": 0.30, "steel": 0.30, "alu": 0.35, "chair": 0.62, "dark": 0.50}
WARM, RED, COOL = (1.0, 0.74, 0.48), (1.0, 0.075, 0.030), (0.62, 0.74, 1.0)

MAT.update({
    "carpet": material("carpet", (0.104, 0.0115, 0.0110), 0.22, 7.0),
    "concrete": material("concrete", (0.100, 0.104, 0.118), 0.40, 1.3),
    "step": material("step", (0.050, 0.052, 0.062), 0.40, 2.5),
    "seat": material("seat", (0.260, 0.018, 0.036)),
    "navy": material("navy", (0.016, 0.030, 0.105)),
    "shell": material("shell", (0.022, 0.022, 0.026)),
    "rail": material("rail", (0.62, 0.62, 0.64)),
    "alu": material("alu", (0.36, 0.37, 0.39)),
    "dark": material("dark", (0.018, 0.018, 0.021)),
    "steel": material("steel", (0.44, 0.40, 0.40)),
    "chair": material("chair", (0.057, 0.055, 0.059), 0.35, 9.0),
    "table": material("table", (0.03, 0.03, 0.03)),
    "led": material("led", (1.0, 0.80, 0.55), emit=LED),
    "far": material("far", (0.030, 0.034, 0.060)),
    "tally": material("tally", (1.0, 0.05, 0.03), emit=2.0),
    "star_a": material("star_a", (0.80, 0.88, 1.0), emit=1.0),
    "star_b": material("star_b", (0.80, 0.88, 1.0), emit=0.5),
    "star_c": material("star_c", (0.80, 0.88, 1.0), emit=0.2),
    "panel": material("panel", (1.0, 0.965, 0.92), emit=5.0),
    "lens": material("lens", (1.0, 0.95, 0.88), emit=14.0),
    "art": art_material("art", PRINT, ART),
    "screen": art_material("screen", SCREEN, ART),
})
V = lambda x, y, z=0.0: Vector((x, y, z))


def ring_at(s, d=0.0):
    """A point of the ring, `s` metres along it from the middle of the head end, counted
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


def carpet():
    b = Build("floor")
    (x, y) = CARPET
    b.face([(-x, -y, 0), (x, -y, 0), (x, y, 0), (-x, y, 0)], "carpet", [(0, 0), (1, 0), (1, 1), (0, 1)])
    return b.done()


PRINTS = [(0, 928, 1024, 448), (1024, 928, 1024, 448), (0, 1376, 1024, 448), (1024, 1376, 1024, 448)]


def boards():
    """The ring: boards inside, aluminium outside, open for one board behind the head of the
    table. The two armchairs with their tables stand in it."""
    b = Build("boards")
    w, n = around() / BOARDS, 8
    for k in range(BOARDS):
        if k == 0:
            continue
        s0 = (k - 0.5) * w
        x0, y0, pw, ph = PRINTS[(k + 2) % 4]
        for i in range(n):
            (p, _), (q, _) = ring_at(s0 + w * i / n), ring_at(s0 + w * (i + 1) / n)
            (po, _), (qo, _) = ring_at(s0 + w * i / n, 0.30), ring_at(s0 + w * (i + 1) / n, 0.30)
            h = lambda v, z: Vector((v.x, v.y, z))
            for j in range(3):                       # seen from inside, left to right runs against s
                z0, z1 = 0.03 + (TALL - 0.03) * j / 3, 0.03 + (TALL - 0.03) * (j + 1) / 3
                u0, u1 = (x0 + pw * (1 - i / n)) / 2048, (x0 + pw * (1 - (i + 1) / n)) / 2048
                v0, v1 = 1 - (y0 + ph * (1 - j / 3)) / 2048, 1 - (y0 + ph * (1 - (j + 1) / 3)) / 2048
                b.face([h(q, z0), h(p, z0), h(p, z1), h(q, z1)], "art", [(u1, v0), (u0, v0), (u0, v1), (u1, v1)])
                b.face([h(po, z0), h(qo, z0), h(qo, z1), h(po, z1)], "alu", None, True)
            (pi, _), (qi, _) = ring_at(s0 + w * i / n, -0.035), ring_at(s0 + w * (i + 1) / n, -0.035)
            b.face([h(pi, TALL + 0.03), h(po, TALL + 0.03), h(qo, TALL + 0.03), h(qi, TALL + 0.03)], "alu")
            b.face([h(qi, TALL), h(pi, TALL), h(pi, TALL + 0.03), h(qi, TALL + 0.03)], "rail")
            b.face([h(q, TALL), h(p, TALL), h(pi, TALL), h(qi, TALL)], "dark")
            b.face([h(po, TALL), h(qo, TALL), h(qo, TALL + 0.03), h(po, TALL + 0.03)], "alu")
            b.face([h(qi, 0.012), h(pi, 0.012), h(p, 0.030), h(q, 0.030)], "led")
            b.face([h(q, 0), h(p, 0), h(p, 0.03), h(q, 0.03)], "dark")
        c, _ = ring_at(s0, -0.004)                   # the post between two boards
        b.tube(c, c + V(0, 0, TALL), 0.014, "steel", 6, 0.2)
    for e in (-1, 1):                                # the ends of the gap
        p, d = ring_at(e * w / 2, 0.15)
        b.box(p + V(0, 0, TALL / 2), (0.05, 0.32, TALL + 0.02), "alu", Matrix.Rotation(0, 3, "Z"), "-z", 0.2)
    for e in (-1, 1):
        chair(b, e * 2.75, 4.55, math.radians(270 - e * 22))
        c = V(e * 1.95, 4.95)
        up = lambda z: c + V(0, 0, z)
        b.tube(up(0), up(0.018), 0.17, "dark", 20, caps=True)
        b.tube(up(0.018), up(0.50), 0.020, "steel", 8)
        b.tube(up(0.50), up(0.525), 0.225, "dark", 28, caps=True)
        for q in (-0.08, 0.08):
            b.tube(up(0.525) + V(q, 0.03), up(0.70) + V(q, 0.03), 0.030, "rail", 10, caps=True)
            b.tube(up(0.70) + V(q, 0.03), up(0.75) + V(q, 0.03), 0.030, "rail", 10, r2=0.012)
    return b.done()


def railing(b, p, q, posts):
    """White tubes: a hand rail, two thinner ones under it, posts."""
    up = V(0, 0, 1)
    for z, r in ((1.02, 0.024), (0.70, 0.014), (0.38, 0.014)):
        b.tube(p + up * z, q + up * z, r, "rail", 6, 0.8)
    for i in range(posts + 1):
        c = p.lerp(q, i / posts)
        b.tube(c, c + up * 1.02, 0.018, "rail", 6, 0.6)


def ends():
    """At both ends: the printed wall, the stairs up to the gallery with their printed fronts."""
    b, st = Build("ends"), Build("stands_ends")
    for e in (1, -1):
        f = lambda x, d, z: V(x * e, d * e, z)       # x: to the right, seen from the table
        n, m = 88, 20
        for i in range(n):
            for j in range(m):
                x0, x1 = (-OUTER + 2 * OUTER * (i + k) / n for k in (0, 1))
                z0, z1 = DECK * j / m, DECK * (j + 1) / m
                uv = [((x + OUTER) / (2 * OUTER), 1 - 464 / 2048 * (1 - z / DECK)) for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))]
                b.face([f(x0, END, z0), f(x1, END, z0), f(x1, END, z1), f(x0, END, z1)], "art", uv)
        steps = 16
        for s in (-1, 1):
            top = lambda x: DECK * min(1.0, max(0.0, (x - IN) / (OUTER - IN)))
            cells, m = 48, 18
            for i in range(cells):                   # the print, cut off by the slope of the stairs
                x0, x1 = IN + (WIDE - IN) * i / cells, IN + (WIDE - IN) * (i + 1) / cells
                h0, h1 = top(x0) + 0.10, top(x1) + 0.10
                for j in range(m):
                    pts = [(x0, h0 * j / m), (x1, h1 * j / m), (x1, h1 * (j + 1) / m), (x0, h0 * (j + 1) / m)]
                    if s < 0:
                        pts = [pts[1], pts[0], pts[3], pts[2]]
                    q = lambda x: (WIDE - x) / (WIDE - IN) if s < 0 else (x - IN) / (WIDE - IN)
                    uv = [((q(x) + (s > 0)) * 0.5, 1 - (464 + 464 * (1 - z / (DECK + 0.10))) / 2048) for x, z in pts]
                    b.face([f(s * x, STAIR, z) for x, z in pts], "art", uv)
            for k in range(steps):
                x0, x1 = IN + (OUTER - IN) * k / steps, IN + (OUTER - IN) * (k + 1) / steps
                z0, z1 = DECK * k / steps, DECK * (k + 1) / steps
                q = [f(s * x0, STAIR, z0), f(s * x0, END, z0), f(s * x0, END, z1), f(s * x0, STAIR, z1)]
                st.face(q if s < 0 else q[::-1], "step")
                q = [f(s * x0, STAIR, z1), f(s * x1, STAIR, z1), f(s * x1, END, z1), f(s * x0, END, z1)]
                st.face(q if s > 0 else q[::-1], "step")
                b.box(f(s * (x0 + 0.02), (STAIR + END) / 2, z1 + 0.006), (0.05, END - STAIR - 0.06, 0.014), "rail", cut=0.5)
            slope = V(e * s * (OUTER - IN), 0, DECK)                      # the string of the stairs, over the print
            b.box(f(s * (IN + OUTER) / 2, STAIR - 0.02, DECK / 2 + 0.10), (slope.length, 0.07, 0.10), "alu", Matrix.Rotation(-math.atan2(slope.z, slope.x), 3, "Y"), cut=0.3)
            b.box(f(s * (OUTER + WIDE) / 2, STAIR - 0.02, DECK + 0.10), (WIDE - OUTER, 0.09, 0.10), "alu", cut=0.3)
            q = [f(s * OUTER, STAIR, DECK), f(s * WIDE, STAIR, DECK), f(s * WIDE, END, DECK), f(s * OUTER, END, DECK)]
            st.face(q if s > 0 else q[::-1], "step")
            for d in (STAIR + 0.04, END - 0.04):
                railing(b, f(s * IN, d, 0.06), f(s * OUTER, d, DECK + 0.06), 6)
            railing(b, f(s * OUTER, STAIR + 0.04, DECK), f(s * WIDE, STAIR + 0.04, DECK), 4)
        b.box(f(0, END + 0.01, DECK + 0.04), (2 * OUTER, 0.12, 0.09), "alu", cut=0.3)
        railing(b, f(-OUTER, END + 0.06, DECK), f(OUTER, END + 0.06, DECK), 14)
    for e in (1, -1):                                # the low walls under the side galleries
        for i in range(4):
            y0 = e * (8.2 - 4.1 * i)
            b.sheet(V(SIDE * e, y0, 0), V(0, -4.1 * e, 0), V(0, 0, LOW), "art", (10 + 1400 * (i % 2), 20, 600, 249), 24, 10)
        for i in range(5):
            b.box(V((SIDE - 0.02) * e, 8.2 - 4.1 * i, LOW / 2), (0.06, 0.07, LOW), "alu", cut=0.3)
        b.box(V(SIDE * e, 0, LOW + 0.03), (0.12, 16.4, 0.08), "alu", cut=0.3)
        railing(b, V((SIDE + 0.06) * e, 8.2, LOW), V((SIDE + 0.06) * e, -8.2, LOW), 12)
    return b.done(), st


def galleries(st):
    """The steps the seats stand on, the grey walls under them, and the floor of the hall."""
    n = 48                                           # the floor, left open where the carpet lies
    for i in range(n):
        s0, s1 = (around() * k / n for k in (i, i + 1))
        (p, a), (q, c) = ring_at(s0, 0.29), ring_at(s1, 0.29)
        far = lambda v, w: v + w * 9.5
        st.face([p, far(p, a), far(q, c), q], "concrete")
    for e in (1, -1):
        for k in range(6):                           # over the ends
            d, z = END + 1.0 + k * DEPTH, DECK + 0.10 + k * RISE
            low = DECK if k == 0 else z - RISE
            st.face([V(-WIDE * e, d * e, low), V(WIDE * e, d * e, low), V(WIDE * e, d * e, z), V(-WIDE * e, d * e, z)], "step")
            st.face([V(-WIDE * e, d * e, z), V(WIDE * e, d * e, z), V(WIDE * e, (d + DEPTH) * e, z), V(-WIDE * e, (d + DEPTH) * e, z)], "step")
        st.face([V(-WIDE * e, END * e, DECK), V(WIDE * e, END * e, DECK), V(WIDE * e, (END + 1.0) * e, DECK), V(-WIDE * e, (END + 1.0) * e, DECK)], "step")
        half = 8.2                                   # along the sides
        st.face([V(SIDE * e, half * e, LOW), V(SIDE * e, -half * e, LOW), V((SIDE + 1.0) * e, -half * e, LOW), V((SIDE + 1.0) * e, half * e, LOW)], "step")
        for k in range(8):
            d, z = SIDE + 1.0 + k * DEPTH, LOW + 0.10 + k * RISE
            low = LOW if k == 0 else z - RISE
            st.face([V(d * e, half * e, low), V(d * e, -half * e, low), V(d * e, -half * e, z), V(d * e, half * e, z)], "step")
            st.face([V(d * e, half * e, z), V(d * e, -half * e, z), V((d + DEPTH) * e, -half * e, z), V((d + DEPTH) * e, half * e, z)], "step")
    st.name = "stands"
    return st.done()


def bowl():
    """What closes the hall behind the galleries: a wall, the front of an
    upper tier with prints on it, its rows of seats."""
    b = Build("bowl")
    X, Y, z0, z1 = 16.2, 16.9, 5.9, 6.75
    for turn, d, half in ((90, Y, X), (270, Y, X), (0, X, Y), (180, X, Y)):
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        at = lambda out, s, z: r @ V(d + out, s, z)
        n = 12
        for i in range(n):
            s0, s1 = half - 2 * half * i / n, half - 2 * half * (i + 1) / n
            x0, y0, w, h = [(6, 1382, 1012, 300), (6, 934, 1012, 300)][i % 2]
            b.sheet(at(0, s0, z0), at(0, s1, z0) - at(0, s0, z0), (0, 0, z1 - z0), "art", (x0, y0, w, h), 4, 3)
            b.face([at(0, s1, z0), at(0, s0, z0), at(1.6, s0, z0), at(1.6, s1, z0)], "dark")
            b.face([at(1.6, s0, 0), at(1.6, s1, 0), at(1.6, s1, z0), at(1.6, s0, z0)], "far")
            b.tube(at(-0.02, s0, z0 - 0.02), at(-0.02, s1, z0 - 0.02), 0.020, "led", 5)
        for k in range(5):
            z, o = z1 - 0.35 + k * 0.46, 0.5 + k * 0.85
            b.face([at(o, half + o, z - 0.46), at(o, -half - o, z - 0.46), at(o, -half - o, z), at(o, half + o, z)], "far")
            b.face([at(o, half + o, z), at(o, -half - o, z), at(o + 0.85, -half - o, z), at(o + 0.85, half + o, z)], "far")
            m = int(half * 2 / 0.58)
            for i in range(m):
                s = (i - (m - 1) / 2) * 0.58
                if i % 14 == 6:
                    continue
                q = lambda x, y, up: at(o + x, s + y, z + up)
                b.face([q(0.30, 0.24, 0.32), q(0.30, -0.24, 0.32), q(0.42, -0.22, 0.86), q(0.42, 0.22, 0.86)], "navy")
                b.face([q(0.42, 0.22, 0.86), q(0.42, -0.22, 0.86), q(0.50, -0.22, 0.84), q(0.50, 0.22, 0.84)], "navy")
        railing(b, at(0.05, half, z1 - 0.45), at(0.05, -half, z1 - 0.45), 16)
    return b.done()


def camera(b, x, y):
    """A television camera on its pedestal, looking at the table."""
    a = math.atan2(-y, -x)
    r = Matrix.Rotation(a, 3, "Z") @ Matrix.Rotation(math.radians(7), 3, "Y")
    c = V(x, y, 1.62)
    for i in range(3):
        q = a + TAU * (i + 0.5) / 3
        b.tube(V(x, y, 0.45), V(x + math.cos(q) * 0.48, y + math.sin(q) * 0.48, 0.05), 0.030, "steel", 8, 0.3)
        b.tube(V(x + math.cos(q) * 0.48, y + math.sin(q) * 0.48, 0.0), V(x + math.cos(q) * 0.48, y + math.sin(q) * 0.48, 0.11), 0.07, "dark", 10, caps=True)
    b.tube(V(x, y, 0.35), V(x, y, 1.40), 0.075, "dark", 14, 0.3, r2=0.055)
    b.tube(V(x, y, 1.02), V(x, y, 1.05), 0.21, "steel", 18, caps=True)
    b.box(c, (0.46, 0.17, 0.22), "dark", r, cut=0.12)
    b.box(c + r @ V(0.42, 0, 0.0), (0.42, 0.20, 0.21), "dark", r, cut=0.12)
    b.tube(c + r @ V(0.62, 0, 0), c + r @ V(0.72, 0, 0), 0.095, "dark", 14, r2=0.115)
    b.box(c + r @ V(-0.02, 0, 0.23), (0.20, 0.24, 0.15), "dark", r, cut=0.12)
    b.box(c + r @ V(0.02, 0.0, 0.13), (0.30, 0.04, 0.05), "steel", r)
    b.box(c + r @ V(0.10, 0, 0.315), (0.03, 0.05, 0.02), "tally", r)
    for e in (-1, 1):
        b.tube(c + r @ V(-0.1, e * 0.10, -0.12), c + r @ V(-0.62, e * 0.22, -0.20), 0.013, "steel", 6)


def seats():
    """Wine red over the wall behind the table, navy everywhere else, two aisles in each."""
    b = Build("seats")
    for turn, start, base, rows, half, cloth in ((90, END + 1.0, DECK, 6, 8.9, "seat"), (270, END + 1.0, DECK, 6, 8.9, "navy"), (0, SIDE + 1.0, LOW, 8, 7.9, "navy"), (180, SIDE + 1.0, LOW, 8, 7.9, "navy")):
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        n = int(half * 2 / 0.56)
        for k in range(rows):
            for i in range(n):
                s = (i - (n - 1) / 2) * 0.56
                if abs(abs(s) - half * 0.42) < 0.42:
                    continue
                tip_up(b, lambda x, y, z: r @ V(start + k * DEPTH + x, s + y, base + 0.10 + k * RISE + z), r, i == 0, cloth)
    return b.done()


def truss(b, a, c, w=0.46, bay=0.62, r=0.026):
    a, c = Vector(a), Vector(c)
    d = (c - a).normalized()
    x = V(0, 0, 1) if abs(d.z) < 0.9 else V(1, 0, 0)
    y = d.cross(x)
    n = max(1, round((c - a).length / bay))
    chord = [(x * p + y * q) * w / 2 for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for o in chord:
        b.tube(a + o, c + o, r, "steel", 6, 0.62)
    for k in range(n):
        p, q = a.lerp(c, k / n), a.lerp(c, (k + 1) / n)
        for i in range(4):
            o1, o2 = chord[i], chord[(i + 1) % 4]
            if (k + i) % 2:
                o1, o2 = o2, o1
            b.tube(p + o1, q + o2, r * 0.48, "steel", 4)


CANS = []                          # where, aimed at, watts, colour, angle
TX, TY = 4.3, 5.4                  # the square of truss


def glow(at, watts, color, r=0.12):
    li = bpy.data.lights.new("glow", "POINT")
    li.energy, li.color, li.shadow_soft_size = watts, color, r
    ob = bpy.data.objects.new("glow", li)
    ob.location = at
    scene.collection.objects.link(ob)


def cans():
    z = GRID - 0.42
    for e in (-1, 1):
        for x, tx, w, a in ((-3.2, -7.4, 520, 36), (0.0, 0.0, 620, 40), (3.2, 7.4, 520, 36)):      # pools on the printed walls
            CANS.append((V(x, e * (TY + 0.1), z), V(tx, e * (END - 0.4), 1.75), w, (1.0, 0.95, 0.90), a))
        for x in (-4.4, 4.4):
            spot(V(x, e * 7.5, 6.3), V(x * 0.95, e * END, 1.2), 150, (1.0, 0.42, 0.34), 44, 0.06, 0.6)
        for q in (-3.4, 0.0, 3.4):                   # over the side seats
            CANS.append((V(e * (TX + 0.1), q, z), V(e * (SIDE + 3.6), q * 1.35, 2.6), 150, COOL, 58))
    for e in (-1, 1):                                # the truss itself in red
        for i in range(5):
            glow(V((i - 2) * TX / 2, e * TY, GRID - 0.05), 34, RED)
            glow(V(e * TX, (i - 2) * TY / 2, GRID - 0.05), 34, RED)
            glow(V((i - 2) * 3.6, e * 6.9, 6.75), 26, RED)
        for q in (-1, 1):
            for z in (0.5, 2.4, 4.6):
                glow(V(q * 7.85, e * 6.9, z), 24, RED)
            spot(V(q * 14.0, e * 4.0, 3.4), V(q * 16.2, e * 4.0, 6.4), 120, (0.35, 0.45, 1.0), 95, 0.3, 1.0)
            spot(V(q * 6.0, e * 14.6, 4.2), V(q * 6.0, e * 16.9, 6.4), 120, (1.0, 0.30, 0.25), 95, 0.3, 1.0)
        spot(V(e * 5.4, -e * 6.4, 5.2), V(e * 9.2, e * 4.5, 1.2), 150, RED, 80, 0.15, 1.0)


def rigging():
    """The truss with its lights, the housings of the two banks of lamps, stars all round."""
    b = Build("rigging")
    for e in (-1, 1):
        truss(b, (-TX, e * TY, GRID), (TX, e * TY, GRID))
        truss(b, (e * TX, -TY, GRID), (e * TX, TY, GRID))
        truss(b, (e * 1.2, -TY, GRID), (e * 1.2, TY, GRID), 0.40)
        for sy in (-1, 1):
            b.tube(V(e * TX, sy * TY, GRID), V(e * TX, sy * TY, 13.0), 0.012, "dark", 4)
        x = e * 1.2                                  # a bank: five double panels in a dark tray, flaps along it
        b.box(V(x, 0, LAMP + 0.10), (0.96, 5.2, 0.14), "dark", cut=0.6)
        for q in (-1, 1):
            b.box(V(x + q * 0.56, 0, LAMP - 0.02), (0.24, 5.2, 0.012), "alu", Matrix.Rotation(q * math.radians(52), 3, "Y"), cut=0.52)
        for y in (-2.0, 2.0):
            b.tube(V(x, y, LAMP + 0.15), V(x, y, GRID - 0.15), 0.022, "dark", 6)
    for e in (-1, 1):
        for q in (-1, 1):                            # towers outside the ring, joined over the ends
            c = V(q * 7.85, e * 6.9)
            truss(b, c, c + V(0, 0, 6.9), 0.42)
            b.box(c + V(0, 0, 0.03), (0.9, 0.9, 0.06), "dark")
            b.box(c + V(0, 0, 6.98), (0.6, 0.6, 0.10), "steel")
            for k in range(7):                       # a line of loudspeakers, bent like a J
                z = 7.7 - k * 0.27
                b.box(V(q * 5.3, e * (8.7 - 0.012 * k * k), z), (0.86, 0.42, 0.25), "dark", Matrix.Rotation(e * 0.045 * k, 3, "X"), cut=0.45)
            b.tube(V(q * 5.3, e * 8.7, 7.8), V(q * 5.3, e * 8.7, 10.5), 0.012, "steel", 4)
            u, up = V(-e, 0), V(0, -e * 0.30, 1.75)       # a screen over each end of the galleries
            low = V(q * 7.6, e * 11.6, 4.55) - u * 1.45
            b.sheet(low + u * 2.9, u * -2.9, up, "screen", (640, 18, 768, 428), 6, 4)
            b.box(low + u * 1.45 + up / 2 + V(0, e * 0.07, 0), (3.06, 0.10, 1.92), "dark", Matrix.Rotation(e * 0.17, 3, "X"), cut=0.5)
            for w in (0.4, 2.5):
                b.tube(low + u * w + up, low + u * w + V(0, 0, 6.2), 0.012, "steel", 4)
            camera(b, q * 5.9, e * 5.6)
        truss(b, (-7.85, e * 6.9, 6.75), (7.85, e * 6.9, 6.75), 0.42)
        truss(b, (e * 7.85, -6.9, 6.75), (e * 7.85, 6.9, 6.75), 0.42)
        for k in range(9):                           # small spots along them, one white glint each
            x = (k - 4) * 1.5
            b.tube(V(x, e * 6.75, 6.42), V(x, e * 6.60, 6.18), 0.075, "dark", 10)
            b.face([V(x, e * 6.595, 6.175) + (V(1, 0, 0) * math.cos(TAU * i / 10) + V(0, -e * 0.85, -0.53).orthogonal().normalized().cross(V(1, 0, 0)) * math.sin(TAU * i / 10)) * 0.06 for i in range(10)], "star_a")
    for at, to, *_ in CANS:                          # moving heads: a yoke, a round body
        at, d = Vector(at), (Vector(to) - Vector(at)).normalized()
        b.tube(at - d * 0.36, at, 0.115, "dark", 12, caps=True, r2=0.095)
        b.box((at - d * 0.2).xy.to_3d() + V(0, 0, GRID - 0.26), (0.24, 0.24, 0.10), "dark")
    for i in range(2100):                            # stars on black cloth: round about and overhead
        if i < 1500:
            a, z = random.uniform(0, TAU), 8.0 + 5.4 * random.random()
            d = V(math.cos(a), math.sin(a))
            c = d * (21.5 / max(abs(d.x), abs(d.y))) + V(0, 0, z)
            u, v = V(-d.y, d.x), V(0, 0, 1)
        else:
            c = V(random.uniform(-21, 21), random.uniform(-21, 21), 13.4)
            u, v = V(1, 0), V(0, 1)
        r = random.uniform(0.026, 0.044)
        b.face([c - v * r, c - u * r, c + v * r, c + u * r], random.choice(["star_a", "star_b", "star_b", "star_c", "star_c"]))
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
        at, d = Vector(at), (Vector(to) - Vector(at)).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        c = at + d * 0.004
        q.face([c + (x * math.cos(TAU * i / 12) + y * math.sin(TAU * i / 12)) * 0.088 for i in range(12)], "lens")
        spot(at + d * 0.03, to, watts, color, angle, 0.10, 0.9)
    return p.done(), q.done()


def table():
    """Stands in for the game's table: only its shadow counts."""
    b = Build("table")
    b.face([(-19, -19, -0.05), (19, -19, -0.05), (19, 19, -0.05), (-19, 19, -0.05)], "dark")
    b.box((0, 0, 0.66), (1.48, 2.74, 0.10), "table")
    ob = b.done()
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "..", "table", "table_taper.glb"))
    for o in set(scene.objects) - before:
        o.location.z += 0.72
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(MAT["table"])
        o.parent = ob
    return ob


def fill():
    """The rest of the hall: a faint light from all over the ceiling."""
    li = bpy.data.lights.new("fill", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", 15, 17, 10, (0.80, 0.85, 1.0)
    ob = bpy.data.objects.new("fill", li)
    ob.location = (0, 0, 9.0)
    scene.collection.objects.link(ob)


cans()
fill()
SEATS, FLOOR, BOARDS_OB, RIGGING, BOWL = seats(), carpet(), boards(), rigging(), bowl()
ENDS, rest = ends()
STANDS = galleries(rest)
PANELS, LENSES = lights()
TABLE = table()
LENSES.visible_diffuse = PANELS.visible_diffuse = False
for ob in scene.objects:           # the hall stays dim: the light belongs to the table
    if ob.type == "LIGHT" and ob.data.type != "AREA":
        ob.data.energy *= 0.16
for e in (-1, 1):                  # a little on each armchair
    spot(V(e * 2.3, 1.6, 4.6), V(e * 2.65, 4.6, 0.35), 34, WARM, 24, 0.10, 1.0)
for e in (-1, 1):                  # the banks throw their light down on it, not all round
    li = bpy.data.lights.new("bank", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color, li.spread = "RECTANGLE", 0.85, 5.0, 44, (1.0, 0.93, 0.82), math.radians(78)
    ob = bpy.data.objects.new("bank", li)
    ob.location, ob.rotation_euler = (e * 1.2, 0, LAMP - 0.05), (0, e * 0.22, 0)
    ob.visible_camera = False
    scene.collection.objects.link(ob)

world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.18, 0.28, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.004

CAMERAS = {
    "wide": ((3.4, -5.2, 2.3), (-0.8, 2.4, 1.9), 19),
    "eye": ((0.0, -4.4, 1.55), (0, 3.0, 1.75), 24),
    "side": ((-3.4, -3.2, 1.35), (0.9, 1.4, 1.0), 22),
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
    size = 2048 if k >= 1 else 1024
    bake_picture(FLOOR, size, int(420 * k), OUT)
    bake_picture(STANDS, size, int(320 * k), OUT)
    star = lambda q: (0.80 * q, 0.88 * q, 1.0 * q)
    for ob in (RIGGING, BOARDS_OB, ENDS, SEATS, BOWL):
        bake_corners(ob, int(700 * k), paints(METAL), {"art": PRINT, "screen": SCREEN}, {"led": (LED, LED * 0.80, LED * 0.55), "tally": (1.6, 0.08, 0.05), "star_a": star(0.60), "star_b": star(0.22), "star_c": star(0.09)}, ("art",))
        shine_back(ob, ROUGH)
    for o in [*TABLE.children, TABLE]:
        bpy.data.objects.remove(o)
    export(os.path.join(OUT, "hanoi.glb"))
