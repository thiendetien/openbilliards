# Copyright (c) 2026 Bida Sim fork authors.
#
# street.py — a small pool hall in a tube house, its shutter rolled up on a street in the
# rain: cement tiles, plastic stools, a blackboard, a fridge, two motorbikes at the door,
# shop signs and a tangle of wires across. Metres; z up, the long side of the table along
# y, the street at +y, floor at 0. Run from game/, after street_art.py:
#   blender -b --python tools/blender/street.py -- look out.png [camera ...]   pictures
#   blender -b --python tools/blender/street.py -- film <dir>                  what film.gd needs: how the picture is
#                                                                             developed, and what the wet ground mirrors
#   blender -b --python tools/blender/street.py -- bake                        assets/street/ (BAKE_TMP: the raw pictures)
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hall_kit
from hall_kit import MAT, TAU, Build, art_material, bake_corners, bake_picture, export, look, material, only, paints, scene, unfold
from motorbike import Bike, helmet

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "street"))
ART = os.path.join(OUT, "art.webp")
X, Y, H = 3.4, 4.9, 3.8            # half width, half depth and height of the room
ACROSS = Y + 9.6                   # the shop fronts across
LAMP = 1.80                        # mouth of the lamp shades (table_light.py: shades)
SHADES = (-0.62, 0.62)
WARM = (1.0, 0.72, 0.42)
TILE = (0.318, 0.271, 0.184)       # the mean of tile.webp, by which street_wet.gdshader divides
hall_kit.HALF_RANGE = 4.0          # as in film_hall.gdshader
V = Vector
random.seed(4)
rot = lambda a, ax="Z": Matrix.Rotation(a, 3, ax)

MAT.update({
    "tile": material("tile", TILE),
    "plaster": material("plaster", (0.350, 0.345, 0.185), 0.72, 1.1),
    "dado": material("dado", (0.050, 0.130, 0.112), 0.55, 1.6),
    "ceiling": material("ceiling", (0.300, 0.285, 0.240), 0.30, 1.0),
    "wood": material("wood", (0.105, 0.040, 0.016), 0.30, 9.0),
    "shutter": material("shutter", (0.085, 0.140, 0.155), 0.35, 3.0),
    "road": material("road", (0.050, 0.051, 0.056), 0.45, 1.3),
    "kerb": material("kerb", (0.110, 0.105, 0.098), 0.35, 2.4),
    "iron": material("iron", (0.020, 0.021, 0.024)),
    "steel": material("steel", (0.34, 0.35, 0.37)),
    "cream": material("cream", (0.40, 0.385, 0.33)),
    "red": material("red", (0.50, 0.022, 0.018)),
    "blue": material("blue", (0.022, 0.095, 0.38)),
    "green": material("green", (0.028, 0.110, 0.060)),
    "wine": material("wine", (0.26, 0.016, 0.014)),
    "teal": material("teal", (0.020, 0.085, 0.175)),
    "amber": material("amber", (0.60, 0.17, 0.015)),
    "leaf": material("leaf", (0.030, 0.105, 0.024)),
    "clay": material("clay", (0.220, 0.082, 0.040)),
    "cord": material("cord", (0.008, 0.008, 0.009)),
    "coffee": material("coffee", (0.060, 0.022, 0.010)),
    "maple": material("maple", (0.42, 0.28, 0.13)),
    "table": material("table", (0.03, 0.03, 0.03)),
    "dark": material("dark", (0.030, 0.032, 0.040)),
    "panel": material("panel", (1.0, 0.76, 0.46), emit=14.0),
    "tube": material("tube", (0.70, 0.90, 1.0), emit=9.0),
    "window": material("window", (1.0, 0.56, 0.24), emit=0.9),
    "window2": material("window2", (0.50, 0.72, 1.0), emit=0.55),
    "art": art_material("art", 0.0, ART),
    "sign": art_material("sign", 3.2, ART),
    "shop": art_material("shop", 0.9, ART),
})
FRONTS = [(0.10, 0.20, 0.21), (0.32, 0.27, 0.20), (0.34, 0.23, 0.075), (0.36, 0.115, 0.060), (0.19, 0.225, 0.14), (0.34, 0.26, 0.10), (0.27, 0.10, 0.07)]
for i, c in enumerate(FRONTS):
    MAT["front%d" % i] = material("front%d" % i, c, 0.40, 1.3)
GLOW = {"art": 0.0, "sign": 3.2, "shop": 0.9}
SHINE = {"panel": (4.0, 3.0, 1.9), "tube": (3.2, 3.8, 4.0)}
# how rough each thing is, and so how much it shines back; what is not here is dull
ROUGH = {"tile": 0.28, "dado": 0.40, "wood": 0.30, "shutter": 0.42, "road": 0.30, "kerb": 0.40, "iron": 0.35, "steel": 0.28, "cream": 0.35, "red": 0.30, "wine": 0.16, "teal": 0.16, "amber": 0.2,
    "blue": 0.30, "green": 0.32, "leaf": 0.42, "clay": 0.6, "cord": 0.45, "coffee": 0.15, "maple": 0.25, "art": 0.45}


# ---- the room ------------------------------------------------------------------
def floor():
    b = Build("floor")
    b.face([(-X, -Y, 0), (X, -Y, 0), (X, Y + 0.10, 0), (-X, Y + 0.10, 0)], "tile", [(0, 0), (1, 0), (1, 1), (0, 1)])
    return b.done()


def room():
    """Walls and ceiling; seen from inside only."""
    b = Build("room")
    for s in (-1, 1):
        q = lambda y0, y1, z0, z1, x: [(s * x, y, z) for y, z in ((y0, z0), (y1, z0), (y1, z1), (y0, z1))][:: -s]
        b.face(q(-Y, Y, 1.12, H, X), "plaster")
        b.face(q(-Y, Y, 0.0, 1.10, X - 0.012), "dado")
        b.box((s * (X - 0.018), 0, 1.11), (0.036, 2 * Y, 0.035), "wood", skip="-+"[s > 0] + "x")
        b.box((s * (X - 0.09), Y, 1.65), (0.18, 0.18, 3.3), "shutter", skip="-z")
    b.face([(X, -Y, 1.12), (-X, -Y, 1.12), (-X, -Y, H), (X, -Y, H)], "plaster")
    b.face([(X, -Y + 0.012, 0), (-X, -Y + 0.012, 0), (-X, -Y + 0.012, 1.10), (X, -Y + 0.012, 1.10)], "dado")
    b.box((0, -Y + 0.018, 1.11), (2 * X, 0.036, 0.035), "wood", skip="-y")
    b.face([(-X, Y, H), (X, Y, H), (X, -Y, H), (-X, -Y, H)], "ceiling")
    b.box((0, Y - 0.02, 3.58), (2 * X, 0.44, 0.44), "shutter", skip="+z")           # the box of the shutter, its last slats
    for i in range(3):
        b.box((0, Y, 3.33 - i * 0.045), (2 * X - 0.2, 0.022, 0.036), "shutter")
    # the door to the kitchen at the back
    b.box((-1.9, -Y + 0.05, 1.05), (1.0, 0.10, 2.1), "wood", skip="-y")
    b.box((-1.9, -Y + 0.105, 1.05), (0.84, 0.02, 1.94), "green", skip="-y")
    fridge_body(b, -0.72, -Y + 0.36)       # big and plain: better in the picture than by its corners
    counter_body(b, 0.95, -Y + 0.75)
    return b.done()


# ---- what stands in it -----------------------------------------------------------
def stool(b, x, y, a, mat, z=0.0):
    r = rot(a)
    at = lambda *p: V((x, y, z)) + r @ V(p)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.tube(at(sx * 0.150, sy * 0.150, 0), at(sx * 0.112, sy * 0.112, 0.43), 0.024, mat, 6, 0.22, r2=0.022)
    b.box(at(0, 0, 0.440), (0.29, 0.29, 0.030), mat, r, cut=0.15)
    b.box(at(0, 0, 0.395), (0.27, 0.27, 0.060), mat, r, "+z", cut=0.15)
    for s in (-1, 1):
        b.box(at(s * 0.135, 0, 0.17), (0.020, 0.215, 0.035), mat, r)
        b.box(at(0, s * 0.135, 0.17), (0.215, 0.020, 0.035), mat, r)


def low_table(b, x, y, a):
    r = rot(a)
    at = lambda *p: V((x, y, 0)) + r @ V(p)
    b.box(at(0, 0, 0.60), (0.62, 0.62, 0.022), "steel", r, cut=0.16)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.tube(at(sx * 0.27, sy * 0.27, 0), at(sx * 0.27, sy * 0.27, 0.59), 0.013, "steel", 6, 0.3)
    for px, py, c in ((-0.10, 0.10, "coffee"), (0.13, -0.08, "coffee"), (0.16, 0.18, "cream")):
        b.tube(at(px, py, 0.611), at(px, py, 0.72), 0.026, c, 10, caps=True, r2=0.033)
        b.tube(at(px + 0.01, py, 0.70), at(px + 0.035, py + 0.01, 0.80), 0.003, "red" if c == "coffee" else "green", 5)
    b.tube(at(-0.18, -0.16, 0.611), at(-0.18, -0.16, 0.625), 0.05, "blue", 12, caps=True)


def cue_rack(b, y, s):
    x = s * (X - 0.05)
    b.box((x, y, 1.62), (0.05, 1.16, 0.09), "wood", cut=0.3)
    b.box((x - s * 0.02, y, 0.46), (0.09, 1.16, 0.06), "wood", cut=0.3)
    for i in range(8):
        q = y - 0.49 + i * 0.14
        if i == 5:
            continue                       # someone is playing with it
        butt = ("coffee", "iron", "wood", "red", "iron", "wood", "coffee", "green")[i]
        b.tube((x - s * 0.045, q, 0.49), (x - s * 0.043, q, 1.20), 0.0145, butt, 7, 0.24, r2=0.0110)
        b.tube((x - s * 0.043, q, 1.20), (x - s * 0.040, q, 1.94), 0.0110, "maple", 7, 0.25, r2=0.0065)


def frame(b, at, w, h, rect, normal, mat="art", edge="wood", deep=0.03, rim=0.025):
    """A printed thing on a wall that looks along `normal`."""
    n = V(normal)
    u = V((0, 0, 1)).cross(n)
    at = V(at)
    r = Matrix((u, n, V((0, 0, 1)))).transposed()
    if edge:
        b.box(at - n * 0.004, (w + 2 * rim, deep, h + 2 * rim), edge, r, "-y", cut=0.4)
    b.sheet(at + n * (deep / 2 + 0.001) - u * w / 2 - V((0, 0, h / 2)), u * w, V((0, 0, h)), mat, rect, 4, 3)


def fridge(b, x, y):
    b.sheet((x + 0.275, y + 0.318, 0.24), (-0.55, 0, 0), (0, 0, 1.28), "shop", (820, 1280, 460, 760), 3, 5)


def fridge_body(b, x, y):
    b.box((x, y, 0.92), (0.66, 0.62, 1.84), "red", skip="-z")
    b.box((x, y + 0.316, 1.68), (0.58, 0.02, 0.22), "cream", skip="-y")
    b.box((x - 0.30, y + 0.33, 0.90), (0.022, 0.03, 0.50), "steel")


def counter_body(b, x, y):
    b.box((x, y, 0.50), (1.70, 0.50, 1.00), "wood", skip="-z")
    b.box((x, y, 1.015), (1.80, 0.58, 0.035), "cream")
    for i in range(4):                     # panels on its front
        b.box((x - 0.63 + i * 0.42, y + 0.255, 0.52), (0.36, 0.02, 0.78), "wood", skip="-y")


def counter(b, x, y):
    b.box((x - 0.5, y, 1.13), (0.34, 0.26, 0.20), "iron", cut=0.2)          # the till, jars, glasses, a tin of chalk
    for i in range(4):
        b.tube((x + 0.05 + i * 0.13, y + 0.02, 1.033), (x + 0.05 + i * 0.13, y + 0.02, 1.20), 0.045, ("coffee", "clay", "cream", "leaf")[i], 10, caps=True)
        b.tube((x + 0.05 + i * 0.13, y + 0.02, 1.20), (x + 0.05 + i * 0.13, y + 0.02, 1.225), 0.047, "red", 10, caps=True)
    for i in range(5):
        b.tube((x + 0.62 + (i % 3) * 0.075, y - 0.08 + (i // 3) * 0.09, 1.033), (x + 0.62 + (i % 3) * 0.075, y - 0.08 + (i // 3) * 0.09, 1.13), 0.028, "steel", 8, caps=True, r2=0.032)


def plant(b, x, y, high, n, z=0.0):
    b.tube((x, y, z), (x, y, z + 0.30), 0.13, "clay", 12, 0.16, True, 0.18)
    for i in range(n):
        a = i * 2.4 + random.uniform(-0.3, 0.3)
        long = high * random.uniform(0.65, 1.0)
        reach = long * random.uniform(0.30, 0.65)
        c, s = math.cos(a), math.sin(a)
        prev = None
        for k in range(7):
            t = k / 6
            w = 0.055 * math.sin(math.pi * min(t * 0.88 + 0.12, 1.0))
            p = V((x + c * reach * t, y + s * reach * t, z + 0.28 + long * (1.5 * t - 0.75 * t * t)))
            side = V((-s, c, 0)) * w
            ring = (p - side, p + V((0, 0, -w * 0.35)), p + side)
            if prev:
                for q in (0, 1):
                    f = [prev[q], prev[q + 1], ring[q + 1], ring[q]]
                    b.face(f, "leaf", smooth=True)
                    b.face([v - V((0, 0, 0.002)) for v in f[::-1]], "leaf", smooth=True)
            prev = ring


def furniture():
    b = Build("furniture")
    for x, y, a, m in ((-2.75, 1.35, 0.2, "red"), (-2.80, 2.05, -0.1, "blue"), (-2.05, 3.75, 0.5, "red"), (2.80, 0.55, 0.1, "red"),
            (2.85, 3.10, -0.2, "blue"), (2.30, 3.95, 0.4, "red"), (-2.85, -0.85, 0.1, "blue"), (2.85, -2.2, 0.15, "blue")):
        stool(b, x, y, a, m)
    for k in range(4):                     # and a pile of them in the corner
        stool(b, 3.02, -4.45, 0.05 * k, "red" if k % 2 else "blue", k * 0.085)
    low_table(b, -2.78, 3.05, 0.08)
    low_table(b, 2.86, 1.35, -0.05)
    cue_rack(b, 0.1, -1)
    frame(b, (X - 0.03, 0.2, 1.90), 1.20, 0.826, (0, 640, 900, 620), (-1, 0, 0))
    frame(b, (X - 0.02, 2.05, 1.85), 0.26, 0.40, (920, 640, 260, 400), (-1, 0, 0), edge=None, deep=0.012)
    frame(b, (-X + 0.02, -2.1, 1.90), 0.56, 0.80, (1520, 560, 420, 600), (1, 0, 0), edge="iron", rim=0.012, deep=0.02)
    frame(b, (-X + 0.02, 2.3, 1.95), 0.56, 0.80, (1520, 1200, 420, 600), (1, 0, 0), edge="iron", rim=0.012, deep=0.02)
    frame(b, (0.0, -Y + 0.02, 2.75), 0.36, 0.36, (1200, 640, 300, 300), (0, 1, 0), edge="iron", rim=0.015)
    counter(b, 0.95, -Y + 0.75)
    for s, y in ((1, 2.0), (-1, -3.0)):    # neon tubes
        b.box((s * (X - 0.03), y, 2.78), (0.06, 1.26, 0.07), "cream", cut=0.3)
        b.tube((s * (X - 0.085), y - 0.59, 2.78), (s * (X - 0.085), y + 0.59, 2.78), 0.016, "tube", 8, caps=True)
    plant(b, -2.95, 4.40, 0.95, 15)
    plant(b, 2.95, 4.50, 0.80, 13)
    for x, y, a in ((-1.55, 4.45, 0.3), (-1.43, 4.50, 0.12), (1.35, 4.35, -0.5), (1.49, 4.42, -0.2)):   # slippers left at the door
        r = rot(a)
        b.box(V((x, y, 0.012)) + r @ V((0, 0, 0)), (0.085, 0.24, 0.020), "blue" if x < 0 else "coffee", r)
        b.box(V((x, y, 0.040)) + r @ V((0, 0.045, 0)), (0.090, 0.045, 0.012), "iron", r)
    return b.done()


def rig():
    """The three shades over the table. Hidden when seen from above."""
    b = Build("rig")
    for y in SHADES:
        for r0, r1, z0, z1 in ((0.23, 0.155, 0.0, 0.10), (0.155, 0.045, 0.10, 0.165), (0.045, 0.030, 0.165, 0.23)):
            b.tube((0, y, LAMP + z0), (0, y, LAMP + z1), r0, "green", 28, r2=r1)
            n = 28
            for i in range(n):             # white enamel inside
                a0, a1 = TAU * i / n, TAU * (i + 1) / n
                p = lambda a, r, z: (math.cos(a) * (r - 0.003), y + math.sin(a) * (r - 0.003), LAMP + z)
                b.face([p(a0, r0, z0), p(a0, r1, z1), p(a1, r1, z1), p(a1, r0, z0)], "cream", smooth=True)
        b.tube((0, y, LAMP + 0.23), (0, y, H), 0.006, "cord", 6, 0.5)
    return b.done()


def bulbs():
    b = Build("panels")
    for y in SHADES:
        b.face([(math.cos(-TAU * i / 24) * 0.148, y + math.sin(-TAU * i / 24) * 0.148, LAMP + 0.055) for i in range(24)], "panel")
    return b.done()


FANS = ((0.0, -2.05, 2.95), (0.0, 2.75, 2.95))


def fans():
    """With the beams of the ceiling: all of it goes when the camera rises among it."""
    rods, out = Build("rods"), []
    for y in (-2.5, 0.1, 2.7):
        rods.box((0, y, H - 0.10), (2 * X, 0.20, 0.20), "ceiling", skip="+z", cut=0.45)
    for i, (x, y, z) in enumerate(FANS):
        rods.tube((x, y, z + 0.05), (x, y, H), 0.012, "cream", 8, 0.4)
        rods.tube((x, y, H - 0.06), (x, y, H), 0.07, "cream", 12, caps=True)
        b = Build("fan%d" % i)
        b.tube((x, y, z - 0.05), (x, y, z + 0.07), 0.095, "cream", 16, caps=True, r2=0.075)
        for k in range(3):
            r = rot(0.4 + k * TAU / 3)
            b.box(V((x, y, z)) + r @ V((0.14, 0, 0)), (0.16, 0.035, 0.012), "steel", r)
            b.box(V((x, y, z)) + r @ V((0.42, 0, 0)), (0.50, 0.125, 0.008), "cream", r @ rot(0.20, "X"), cut=0.13)
        out.append(b.done())
    return rods.done(), out


# ---- the street --------------------------------------------------------------------
def road():
    b = Build("road")
    z = -0.14
    b.face([(-13, Y + 1.7, z), (13, Y + 1.7, z), (13, ACROSS - 1.0, z), (-13, ACROSS - 1.0, z)], "road")
    b.face([(-13, Y + 0.10, -0.02), (13, Y + 0.10, -0.02), (13, Y + 1.7, -0.02), (-13, Y + 1.7, -0.02)], "kerb")
    b.face([(-13, Y + 1.7, z), (-13, Y + 1.7, -0.02), (13, Y + 1.7, -0.02), (13, Y + 1.7, z)][::-1], "kerb")
    b.face([(-13, ACROSS - 1.0, 0), (13, ACROSS - 1.0, 0), (13, ACROSS, 0), (-13, ACROSS, 0)], "kerb")
    b.face([(-13, ACROSS - 1.0, z), (13, ACROSS - 1.0, z), (13, ACROSS - 1.0, 0), (-13, ACROSS - 1.0, 0)], "kerb")
    return b.done()


def fronts():
    """The houses, and apart from them what is printed or lit on them."""
    b, lit = Build("fronts"), Build("signs")
    x, i = -12.6, 0
    while x < 12.4:
        w = (3.3, 3.7, 3.4, 3.1, 3.6, 3.2, 3.5, 3.3)[i % 8]
        paint, c = "front%d" % (i % 7), x + w / 2
        top = 6.4 + (i * 1.7) % 2.3
        yy = ACROSS
        b.box((c, yy + 0.5, top / 2), (w - 0.05, 1.0, top), paint, skip="-z+y")
        shut = i % 3 != 1
        if shut:
            for k in range(22):
                b.box((c, yy - 0.02, 0.10 + k * 0.115), (w - 0.6, 0.04, 0.098), "shutter", skip="+y")
        else:                              # the one that is open
            lit.sheet((c - (w - 0.7) / 2, yy - 0.03, 0.10), (w - 0.7, 0, 0), (0, 0, 2.45), "shop", (100, 1280, 700, 760), 5, 5)
        b.box((c, yy - 0.55, 2.98), (w - 0.1, 1.1, 0.05), ("green", "red", "blue")[i % 3], rot(0.16, "X"), cut=0.6)       # awning
        for f in range(1, 3):
            z = 0.25 + f * 3.0
            if z > top - 1.5:
                break
            b.box((c, yy - 0.35, z - 0.05), (w - 0.15, 0.70, 0.10), paint, skip="+y")
            for k in range(17):
                b.box((x + 0.18 + k * (w - 0.36) / 16, yy - 0.67, z + 0.42), (0.018, 0.018, 0.84), "iron", skip="-z+z")
            b.box((c, yy - 0.67, z + 0.86), (w - 0.25, 0.03, 0.03), "iron")
            for e in (-1, 1):
                q = c + e * w * 0.23
                b.box((q, yy - 0.01, z + 1.05), (0.78, 0.04, 1.75), random.choice(("window", "dark", "dark", "window2", "window")), skip="+y")
                b.box((q, yy - 0.04, z + 1.05), (0.03, 0.03, 1.75), "cream")
                for g in (-1, 1):
                    b.box((q + g * 0.52, yy - 0.06, z + 1.05), (0.26, 0.04, 1.80), "green", skip="+y")
        if i % 2:
            b.box((c + 0.9, yy - 0.25, 3.9), (0.75, 0.32, 0.52), "cream")            # an air conditioner
        x += w
        i += 1
    for cx, w, h, z, rect in ((-3.0, 2.5, 0.83, 3.62, (200, 0, 900, 300)), (0.85, 2.0, 0.65, 3.55, (1120, 0, 800, 260)), (4.6, 2.1, 0.68, 3.60, (1120, 280, 800, 260))):
        frame(lit, (cx, ACROSS - 0.98, z), w, h, rect, (0, -1, 0), "sign", "iron", 0.16)
    frame(lit, (0.75, -Y + 0.05, 2.05), 1.35, 0.633, (200, 320, 640, 300), (0, 1, 0), "sign", "iron", 0.08)      # and the two indoors
    fridge(lit, -0.72, -Y + 0.36)
    return b.done(), lit.done()


def wires():
    b = Build("wires")
    y = ACROSS - 1.35
    for x in (-8.4, 3.0, 11.8):
        b.tube((x, y, 0), (x, y, 7.4), 0.13, "kerb", 10, 0.6, r2=0.10)
        b.box((x, y, 6.2), (0.10, 0.10, 0.10), "iron")
        b.box((x + 0.18, y - 0.14, 5.0), (0.34, 0.22, 0.46), "steel", cut=0.3)
        b.tube((x, y, 6.6), (x, y - 1.2, 6.9), 0.03, "steel", 6)
        b.box((x, y - 1.25, 6.88), (0.18, 0.46, 0.08), "steel")
    line = lambda p, q, sag, r: [b.tube(*(p.lerp(q, t) - V((0, 0, sag * 4 * t * (1 - t))) for t in (k / 12, (k + 1) / 12)), r, "cord", 4) for k in range(12)]
    for a, c in ((-8.4, 3.0), (3.0, 11.8)):
        for i in range(17):
            line(V((a, y + random.uniform(-0.12, 0.12), random.uniform(5.0, 6.2))), V((c, y + random.uniform(-0.12, 0.12), random.uniform(5.0, 6.2))), random.uniform(0.25, 1.15), random.choice((0.008, 0.012, 0.018)))
    for x in (-6.0, -2.4, 1.2, 5.6):
        line(V((x, y, 5.3)), V((x + random.uniform(-1, 1), ACROSS, random.uniform(4.2, 5.6))), 0.25, 0.009)
    for x, r in ((-8.35, 0.30), (3.05, 0.34)):             # and the rest of it, rolled up on the pole
        for k in range(5):
            for i in range(14):
                p = lambda t: V((x + 0.05 * k - 0.1, y - 0.16 - 0.02 * k, 4.45)) + V((math.cos(t) * r, 0.02 * k, math.sin(t) * r * 0.9))
                b.tube(p(TAU * i / 14), p(TAU * (i + 1) / 14), 0.010, "cord", 4)
    return b.done()


def bikes():
    b = Build("bikes")
    Bike(b, 1.75, Y + 0.95, -0.02, math.radians(158), "wine")
    helmet(Bike(b, -2.15, Y + 1.05, -0.02, math.radians(20), "teal"), "cream")
    return b.done()


def light(kind, at, watts, color, size=0.1, size_y=None, to=None):
    li = bpy.data.lights.new(kind, kind)
    li.energy, li.color = watts, color
    if kind == "AREA":
        li.shape, li.size, li.size_y = "RECTANGLE", size, size_y or size
    else:
        li.shadow_soft_size = size
    ob = bpy.data.objects.new(kind, li)
    ob.location = at
    if to:
        ob.rotation_euler = (V(to) - V(at)).to_track_quat("-Z", "Y").to_euler()
    ob.visible_camera = False
    scene.collection.objects.link(ob)


def lights():
    """What the lit things alone would not do. (The tubes and signs shine by themselves too.)"""
    for y in SHADES:                       # the bulbs, just under their shades
        light("POINT", (0, y, LAMP - 0.05), 93, WARM, 0.06)
    for s, y in ((1, 2.0), (-1, -3.0)):
        light("AREA", (s * (X - 0.12), y, 2.78), 14 if s > 0 else 8, (0.72, 0.90, 1.0), 0.06, 1.15, (0, y, 1.6))
    for x in (-8.4, 3.0, 11.8):
        light("POINT", (x, ACROSS - 2.6, 5.6), 420, (1.0, 0.62, 0.28), 0.15)
    light("POINT", (-3.0, ACROSS - 1.7, 3.5), 110, (1.0, 0.20, 0.08), 0.4)
    light("POINT", (0.85, ACROSS - 1.7, 3.5), 60, (0.15, 0.65, 1.0), 0.4)
    light("POINT", (4.6, ACROSS - 1.7, 3.5), 80, (1.0, 0.62, 0.12), 0.4)
    light("POINT", (0.75, -Y + 0.7, 2.05), 5, (0.12, 0.95, 0.55), 0.3)
    light("AREA", (-0.72, -Y + 0.80, 0.95), 7, (0.80, 0.92, 1.0), 0.5, 1.2, (-0.72, 0, 0.6))


def table():
    """Stands in for the game's table: only its shadow counts."""
    b = Build("table")
    b.box((0, 0, 0.66), (1.48, 2.74, 0.10), "table")
    ob = b.done()
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "..", "table", "table_arch.glb"))
    for o in set(scene.objects) - before:
        o.location.z += 0.72
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(MAT["table"])
        o.parent = ob
    cloth = Build("cloth")
    cloth.face([(-0.66, -1.3, 0.725), (0.66, -1.3, 0.725), (0.66, 1.3, 0.725), (-0.66, 1.3, 0.725)], "leaf")
    cloth.done().parent = ob
    return ob


FLOOR, ROOM, FURNITURE, RIG, BULBS = floor(), room(), furniture(), rig(), bulbs()
RODS, SPIN = fans()
ROAD, (HOUSES, SIGNS), WIRES, BIKES = road(), fronts(), wires(), bikes()
TABLE = table()
lights()
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.08, 0.16, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.25

CAMERAS = {
    "bike1": ((2.5, 3.9, 1.15), (1.72, 5.85, 0.50), 34),
    "bike2": ((-1.6, 4.1, 0.95), (-2.15, 5.95, 0.50), 36),
    "draft": ((-1.35, -4.25, 1.62), (0.22, 1.6, 1.02), 24),
    "wide": ((-1.55, -4.55, 1.62), (0.22, 1.6, 1.05), 24),
    "back": ((1.7, 4.3, 1.62), (-0.35, -2.0, 1.05), 24),
    "bikes": ((-0.4, 2.6, 1.35), (0.3, 6.4, 0.55), 26),
    "street": ((0, 3.2, 1.6), (0, 14, 2.6), 26),
}
args = sys.argv[sys.argv.index("--") + 1:]
print("tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"})


def develop():
    """How the picture is developed; film.res does the same in the game."""
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.8


def shiny():
    """The real thing, with what each surface mirrors, to compare the game with."""
    for name, m in MAT.items():
        nt = m.node_tree
        d = nt.nodes.get("Diffuse BSDF")
        if d is None or name not in ROUGH or name == "art":
            continue
        p = nt.nodes.new("ShaderNodeBsdfPrincipled")
        p.inputs["Roughness"].default_value = ROUGH[name]
        p.inputs["Base Color"].default_value = d.inputs[0].default_value
        for l in d.inputs[0].links:
            nt.links.new(l.from_socket, p.inputs["Base Color"])
        nt.links.new(p.outputs[0], nt.nodes["Material Output"].inputs[0])
        if name == "tile":
            pos, by, tex = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeMapping"), nt.nodes.new("ShaderNodeTexImage")
            by.inputs["Scale"].default_value = (2.5, 2.5, 2.5)
            tex.image = bpy.data.images.load(os.path.join(OUT, "tile.webp"))
            nt.links.new(pos.outputs["Position"], by.inputs[0])
            nt.links.new(by.outputs[0], tex.inputs[0])
            nt.links.new(tex.outputs[0], p.inputs["Base Color"])
        if name in ("tile", "road"):
            pos, n, k = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeMapRange")
            n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = 2.2, 8
            nt.links.new(pos.outputs["Position"], n.inputs["Vector"])
            for i, v in enumerate((0.40, 0.62, ROUGH[name] * 0.35, ROUGH[name] * 1.3)):
                k.inputs[i + 1].default_value = v
            nt.links.new(n.outputs[0], k.inputs[0])
            nt.links.new(k.outputs[0], p.inputs["Roughness"])


def film(folder):
    """lut.png: a cube of light, log2 from -12 to 5, developed. seen.npy: the hall from its
    middle, six faces of light as in hall_mirrors.gd, without the table and its lamps."""
    n = 48
    axis = 2.0 ** (np.arange(n) / (n - 1) * 17 - 12) - 2.0 ** -12
    px = np.ones((n * n, n, 4), np.float32)
    b, g, r = np.meshgrid(axis, axis, axis, indexing="ij")
    px[..., :3] = np.stack([r, g, b], -1).reshape(n * n, n, 3)
    im = bpy.data.images.new("lut", n, n * n, float_buffer=True)
    im.colorspace_settings.name = "Linear Rec.709"
    im.pixels.foreach_set(px.ravel())
    develop()
    scene.render.image_settings.file_format, scene.render.image_settings.color_depth = "PNG", "16"
    im.save_render(os.path.join(folder, "lut.png"), scene=scene)
    for ob in (RIG, BULBS, TABLE, *TABLE.children):
        ob.visible_camera = False
    scene.render.image_settings.file_format, scene.render.image_settings.color_depth = "OPEN_EXR", "32"
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.cycles.samples, scene.cycles.use_denoising = 400, True
    cd = bpy.data.cameras.new("seen")
    cd.angle, cd.clip_start = math.pi / 2, 0.02
    cam = bpy.data.objects.new("seen", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    faces = []
    for to, up in (((1, 0, 0), (0, 0, 1)), ((-1, 0, 0), (0, 0, 1)), ((0, 0, 1), (0, 1, 0)), ((0, 0, -1), (0, -1, 0)), ((0, -1, 0), (0, 0, 1)), ((0, 1, 0), (0, 0, 1))):
        to, up = V(to), V(up)
        cam.matrix_world = Matrix.Translation((0, 0, 1.30)) @ Matrix((to.cross(up), up, -to)).transposed().to_4x4()
        scene.render.filepath = os.path.join(folder, "face.exr")
        bpy.ops.render.render(write_still=True)
        f = bpy.data.images.load(scene.render.filepath, check_existing=False)
        px = np.empty(256 * 256 * 4, np.float32)
        f.pixels.foreach_get(px)
        faces.append(px.reshape(256, 256, 4)[::-1, ::-1, :3])
        bpy.data.images.remove(f)
    np.save(os.path.join(folder, "seen.npy"), np.stack(faces))


if args[0] == "film":
    film(os.path.abspath(args[1]))
if args[0] == "look":
    develop()
    shiny()
    for w in args[2:] or ["wide"]:
        look(os.path.abspath(args[1]).replace(".png", "_%s.png" % w), *CAMERAS[w])


def shine_back(ob):
    """How rough each corner is goes along in the alpha of its light: 1 for dull."""
    me = ob.data
    col = me.color_attributes["Light"].data
    for p in me.polygons:
        r = ROUGH.get(me.materials[p.material_index].name, 1.0)
        for i in p.loop_indices:
            c = col[i].color
            col[i].color = (c[0], c[1], c[2], r)


if args[0] == "bake":
    k = float(os.environ.get("BAKE_K", "1"))
    big = 2048 if k >= 1 else 1024
    for ob in (ROOM, ROAD, HOUSES):
        unfold(ob)
    todo = os.environ.get("PICTURES", "floor room road fronts").split()      # (fewer, or "none": the others are still good)
    for ob, size, samples in ((FLOOR, big, 400), (ROOM, big, 400), (ROAD, 1024, 400), (HOUSES, big, 250)):
        if ob.name in todo:
            bake_picture(ob, size, int(samples * k), OUT)
    for ob in (FURNITURE, RIG, RODS, *SPIN, SIGNS, WIRES, BIKES):
        bake_corners(ob, int(600 * k), paints(), GLOW, SHINE)
        shine_back(ob)
    for o in [*TABLE.children, TABLE]:
        bpy.data.objects.remove(o)
    export(os.path.join(OUT, "street.glb"))
