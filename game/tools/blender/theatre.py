# Copyright (c) 2026 Bida Sim fork authors.
#
# theatre.py — builds the red theatre and bakes its light, the way studio.py does the
# studio: eight sides, wine carpet, walnut panels under a brass rail, rows of red velvet
# seats left in the dark, drapes with warm light on them. Run from game/:
#   blender -b --python tools/blender/theatre.py -- look out.png [camera ...]   pictures
#   blender -b --python tools/blender/theatre.py -- bake                        assets/theatre/
#   blender -b --python tools/blender/theatre.py -- film <folder>               what shines mirrors: film.py, film.gd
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
from hall_kit import MAT, TAU, Build, art_material, bake_corners, bake_picture, chair, develop, export, film, look, material, paints, scene, shine_back, spot, tip_up, unfold

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "theatre"))
ART = os.path.join(OUT, "art.webp")
RING = (4.4, 5.4, 2.2)             # inner foot of the panels: half size x, y, cut of the corners
FLOOR = (5.2, 6.2)                 # half size of the carpet's picture
FRONT, ROWS, RISE, DEPTH = 0.85, 7, 0.36, 0.80      # stands: from the panels, rows
FIRST = 0.22                       # height of the first row
BACK = FRONT + ROWS * DEPTH + 0.3  # the drapes
HIGH = 7.0
LAMP = 1.82
random.seed(4)
rng = np.random.default_rng(4)
WARM, AMBER = (1.0, 0.70, 0.40), (1.0, 0.52, 0.22)
hall_kit.HALF_RANGE = 4.0          # as in film_hall.gdshader
PRINT, SCREEN = 0.006, 0.35        # how much these shine by themselves
METAL = {"brass": (0.95, 0.58, 0.23), "steel": (0.70, 0.64, 0.58)}      # more than they scatter: what they mirror
ROUGH = {"walnut": 0.35, "brass": 0.30, "chair": 0.78, "steel": 0.30, "dark": 0.50}


def octagon(x, y, o):
    a, b = np.abs(x), np.abs(y)
    return np.maximum(np.maximum(a - o[0], b - o[1]), (a + b - o[0] - o[1] + o[2]) * 0.70711)


def carpet():
    """Wine red, a lozenge woven in, a darker border between two gold lines. As a picture."""
    n = 2048
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x, y = ((x + 0.5) / n * 2 - 1) * FLOOR[0], ((y + 0.5) / n * 2 - 1) * FLOOR[1]
    d = octagon(x, y, RING)                           # < 0 inside
    base = np.empty((n, n, 3), np.float32)
    base[:] = (0.092, 0.0125, 0.0150)
    u, v = x / 0.30, y / 0.46
    a, b = np.abs((u + v) % 1 - 0.5), np.abs((u - v) % 1 - 0.5)
    base *= (1 - 0.30 * (np.minimum(a, b) < 0.035) + 0.45 * (np.maximum(a, b) < 0.085))[..., None]
    border = (d > -1.02) & (d < -0.42)
    base[border] = (0.040, 0.0062, 0.0085)
    # a row of gold lozenges along the border
    along = np.where(np.abs(x) - RING[0] > np.abs(y) - RING[1], y, x)
    slant = (np.abs(x) + np.abs(y) - RING[0] - RING[1] + RING[2]) * 0.70711 >= np.maximum(np.abs(x) - RING[0], np.abs(y) - RING[1])
    along = np.where(slant, (np.abs(x) - np.abs(y)) * 0.70711, along)
    q = np.abs((along / 0.52 + 0.5) % 1 - 0.5) * 0.52 / 0.055 + np.abs(d + 0.72) / 0.115
    base[border & (q < 1)] = (0.26, 0.135, 0.040)
    for at in (-1.05, -0.39):
        base[np.abs(d - at) < 0.016] = (0.27, 0.145, 0.045)
    base *= 1.25 * rng.uniform(0.86, 1.14, (n, n, 1))
    px = np.ones((n, n, 4), np.float32)
    px[..., :3] = base
    im = bpy.data.images.new("carpet", n, n, float_buffer=True)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(px.ravel())
    im.pack()
    m = material("carpet", (0.1, 0.01, 0.01))
    nt = m.node_tree
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = im
    nt.links.new(t.outputs[0], nt.nodes["Diffuse BSDF"].inputs[0])
    return m


MAT.update({
    "carpet": carpet(),
    "step": material("step", (0.075, 0.010, 0.013), 0.45, 2.5),
    "nosing": material("nosing", (0.24, 0.13, 0.045)),
    "walnut": material("walnut", (0.200, 0.086, 0.038), 0.45, 5.0),
    "brass": material("brass", (0.46, 0.27, 0.095)),
    "seat": material("seat", (0.247, 0.0234, 0.0286)),
    "shell": material("shell", (0.040, 0.017, 0.010)),
    "drape": material("drape", (0.210, 0.017, 0.018), 0.35, 1.5),
    "dark": material("dark", (0.022, 0.017, 0.015)),
    "steel": material("steel", (0.30, 0.28, 0.26)),
    "chair": material("chair", (0.270, 0.101, 0.043), 0.35, 9.0),
    "table": material("table", (0.03, 0.03, 0.03)),
    "led": material("led", WARM, emit=8.0),
    "step_led": material("step_led", AMBER, emit=3.5),
    "globe": material("globe", (1.0, 0.74, 0.44), emit=56.0),
    "panel": material("panel", (1.0, 0.965, 0.92), emit=8.0),
    "lens": material("lens", (1.0, 0.76, 0.44), emit=14.0),
    "art": art_material("art", PRINT, ART),
    "screen": art_material("screen", SCREEN, ART),
})


class Side:
    """One of the eight sides: s along it, d outwards from the foot of the panels."""

    def __init__(self, i):
        self.i, a = i, i * math.pi / 4
        self.n = Vector((math.cos(a), math.sin(a), 0))
        self.u = Vector((-self.n.y, self.n.x, 0))
        if i % 2:
            self.mid = Vector((math.copysign(RING[0] - RING[2] / 2, self.n.x), math.copysign(RING[1] - RING[2] / 2, self.n.y), 0))
            self._half = RING[2] / 2 * math.sqrt(2)
        else:
            self.mid = self.n * (RING[0] if abs(self.n.x) > 0.5 else RING[1])
            self._half = (RING[1] if abs(self.n.x) > 0.5 else RING[0]) - RING[2]
        self.turn = Matrix((self.n, self.u, Vector((0, 0, 1)))).transposed()

    def half(self, d):
        return self._half + d * math.tan(math.pi / 8)

    def at(self, d, s, z):
        return self.mid + self.n * d + self.u * s + Vector((0, 0, z))

    def quad(self, b, d0, z0, d1, z1, mat, cut=0.0, uv=None):
        """A strip all along the side, from one line to another, seen from the table or above."""
        n = max(1, math.ceil(2 * self.half(d1) / cut)) if cut else 1
        for k in range(n):
            p, q = 1 - 2 * k / n, 1 - 2 * (k + 1) / n
            h0, h1 = self.half(d0), self.half(d1)
            b.face([self.at(d0, p * h0, z0), self.at(d0, q * h0, z0), self.at(d1, q * h1, z1), self.at(d1, p * h1, z1)], mat, uv)


ALL = [Side(i) for i in range(8)]
HEAD = 6                           # behind the player: a way in through the panels


def floor():
    b = Build("floor")
    (x, y) = FLOOR
    b.face([(-x, -y, 0), (x, -y, 0), (x, y, 0), (-x, y, 0)], "carpet", [(0, 0), (1, 0), (1, 1), (0, 1)])
    return b.done()


PANELS_ART = [(0, 0, 1024, 560), (1024, 0, 1024, 560), (0, 560, 1024, 560), (1024, 0, 1024, 560)]


def panels():
    """Walnut panels, a light under their cap, a brass rail above, a lamp at every corner."""
    b = Build("panels")
    for f in ALL:
        n = {0: 5, 4: 5, 2: 3, 6: 3}.get(f.i, 3)
        w = 2 * f.half(0) / n
        for k in range(n):
            s = f.half(0) - k * w                      # seen from the table left to right runs along -u
            gate = f.i == HEAD and k == 1
            if not gate:
                b.sheet(f.at(0.0, s - 0.01, 0.10), f.u * (0.02 - w), (0, 0, 0.60), "art", PANELS_ART[[1, 0, 2, 0, 1][k] if n == 5 else [1, 0, 1][k]], 8, 4)
                b.box(f.at(-0.012, s - w / 2, 0.05), (0.05, w, 0.10), "walnut", f.turn, "-z", 0.3)
                b.box(f.at(0.045, s - w / 2, 0.755), (0.19, w, 0.05), "walnut", f.turn, cut=0.3)
                b.box(f.at(0.045, s - w / 2, 0.785), (0.20, w, 0.012), "brass", f.turn, cut=0.3)
                b.box(f.at(-0.030, s - w / 2, 0.722), (0.014, w - 0.16, 0.010), "led", f.turn)
                b.box(f.at(0.12, s - w / 2, 0.36), (0.02, w, 0.72), "dark", f.turn, "-z", 0.5)
                b.tube(f.at(0.05, s, 0.97), f.at(0.05, s - w, 0.97), 0.018, "brass", 8, 0.25)
            b.tube(f.at(0.05, s, 0.79), f.at(0.05, s, 0.97), 0.012, "brass", 6)
            for e in (k, k + 1) if f.i == HEAD and gate else ():
                b.box(f.at(0.04, f.half(0) - e * w, 0.40), (0.20, 0.10, 0.80), "walnut", f.turn, "-z", 0.2)
        # the post where two sides meet, with its lamp
        r = Matrix.Rotation((f.i + 0.5) * math.pi / 4, 3, "Z")
        c = f.at(0.045, f.half(0.045), 0)
        b.box(c + Vector((0, 0, 0.43)), (0.24, 0.24, 0.86), "walnut", r, "-z", 0.15)
        b.box(c + Vector((0, 0, 0.87)), (0.28, 0.28, 0.025), "brass", r)
        b.tube(c + Vector((0, 0, 0.88)), c + Vector((0, 0, 1.03)), 0.030, "brass", 10, r2=0.014)
        ball(b, c + Vector((0, 0, 1.10)), 0.085, "globe")
    for x, y, a in ((3.05, 3.80, 225), (2.0, 4.55, 255), (-3.05, 3.80, 315), (-2.0, 4.55, 285)):
        chair(b, x, y, math.radians(a))
    for e in (-1, 1):                                  # between them a small table with a lamp on it
        c = Vector((e * 2.62, 4.32, 0))
        up = lambda z: c + Vector((0, 0, z))
        b.tube(up(0), up(0.02), 0.16, "brass", 20, caps=True)
        b.tube(up(0.02), up(0.50), 0.018, "brass", 8)
        b.tube(up(0.50), up(0.525), 0.22, "walnut", 24, caps=True)
        b.tube(up(0.525), up(0.66), 0.014, "brass", 8)
        b.tube(up(0.64), up(0.79), 0.115, "globe", 18, r2=0.070)
    return b.done()


def ball(b, c, r, mat, n=12, m=7):
    q = lambda i, j: c + Vector((math.sin(math.pi * j / m) * math.cos(TAU * i / n), math.sin(math.pi * j / m) * math.sin(TAU * i / n), math.cos(math.pi * j / m))) * r
    for i in range(n):
        for j in range(m):
            pts = [q(i, j), q(i, j + 1), q(i + 1, j + 1), q(i + 1, j)]
            b.face(pts[1:] if j == 0 else pts[:3] if j == m - 1 else pts, mat, smooth=True)


def stands():
    b = Build("stands")
    for f in ALL:
        f.quad(b, 0.12, 0.0, FRONT, 0.0, "step")                          # the walk behind the panels
        for k in range(ROWS):
            top, d = FIRST + k * RISE, FRONT + k * DEPTH
            f.quad(b, d, 0.0 if k == 0 else top - RISE, d, top, "step")
            f.quad(b, d, top, d + DEPTH, top, "step")
            f.quad(b, d - 0.006, top - 0.022, d - 0.006, top + 0.004, "nosing")
            for e in (-1, 1):                                             # half steps where the sides meet
                s = e * (f.half(d) - 0.30)
                if k:
                    b.box(f.at(d - 0.14, s, top - RISE * 0.75), (0.28, 0.5, RISE * 0.5), "step", f.turn, "-z")
        d, z = FRONT + ROWS * DEPTH, FIRST + (ROWS - 1) * RISE
        f.quad(b, d, z, d, z + 1.05, "walnut")                            # a panelled wall behind the last row
        f.quad(b, d - 0.01, z + 1.0, d - 0.01, z + 1.05, "nosing")
        f.quad(b, d, z + 1.05, BACK + 0.4, z + 1.05, "dark")
    return b.done()


def seats():
    b = Build("seats")
    for f in ALL:
        for k in range(ROWS):
            top, d = FIRST + k * RISE, FRONT + k * DEPTH
            room = f.half(d + 0.35) - 0.62
            n = int(room * 2 / 0.56)
            for i in range(n):
                s = (i - (n - 1) / 2) * 0.56
                if f.i == HEAD and abs(s) < 0.6 and k < 1:
                    continue
                tip_up(b, lambda x, y, z: f.at(d + x, s + y, top + z), f.turn, i == 0)
    return b.done()


def curtains():
    """Heavy velvet all round, a piece to a side, each with its own cell of the bake."""
    b = Build("curtains")
    low = FIRST + (ROWS - 1) * RISE + 0.7
    for f in ALL:
        half = f.half(BACK)
        steps = int(half * 2 / 0.085)
        cell = (f.i // 4 * 0.5 + 0.004, f.i % 4 * 0.25 + 0.004)
        phase = f.i * 1.7
        col = []
        for i in range(steps + 1):
            s = i / steps * half * 2
            col.append((half - s, 0.095 * math.sin(s * 11.5 + 1.2 * math.sin(s * 1.1 + phase)) + 0.05 * math.sin(s * 4.7 + phase)))
        up = 6
        for i in range(steps):
            for j in range(up):
                pts, uv = [], []
                for p, q in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    s, deep = col[i + p]
                    z = (j + q) / up
                    pts.append(f.at(BACK - deep * (1.15 - 0.45 * z), s, low + (HIGH - low) * z))
                    uv.append((cell[0] + 0.492 * (i + p) / steps, cell[1] + 0.242 * z))
                b.face(pts, "drape", uv, True)
    return b.done()


CANS = []                          # where, aimed at, watts, colour, angle


def cans():
    for f in ALL:
        for s in {0: (-0.55, 0.55), 2: ()}.get(f.i % 4, (0.0,)):            # up the velvet in pools, none behind a screen
            x = s * f.half(BACK)
            spot(f.at(BACK - 0.55, x, 3.35), f.at(BACK + 0.10, x, 5.4), 85, AMBER, 74, 0.10, 1.0)
        for e in (-1, 1):
            spot(f.at(BACK - 0.55, e * (f.half(BACK) - 0.7), 3.35), f.at(BACK + 0.10, e * (f.half(BACK) - 0.7), 5.4), 60, WARM, 60, 0.10, 1.0)
    for i in range(8):                                                     # from the hoop down on the rows, and on the walk
        a = (i + 0.5) * TAU / 8
        d = Vector((math.cos(a), math.sin(a), 0))
        CANS.append((d * 2.5 + Vector((0, 0, 4.45)), d * 7.6 + Vector((0, 0, 0.9)), 90, WARM, 46))


def rigging():
    """A hoop of brass with small lamps, hung high over the table; the two screens; the
    lights in the steps (here, as only what is shaded per vertex can really shine)."""
    b = Build("rigging")
    for f in ALL:
        for k in range(ROWS):
            d = FRONT + k * DEPTH
            for e in (-1, 1):
                b.box(f.at(d - 0.004, e * (f.half(d) - 0.30), FIRST + k * RISE - 0.050), (0.012, 0.36, 0.014), "step_led", f.turn)
    n = 48
    ring = lambda r, z, i: Vector((math.cos(TAU * i / n) * r, math.sin(TAU * i / n) * r, z))
    for r, z, q in ((2.5, 4.62, 0.035), (2.5, 4.90, 0.020), (1.55, 5.02, 0.030)):
        for i in range(n):
            b.tube(ring(r, z, i), ring(r, z, i + 1), q, "brass", 6)
    for i in range(24):
        b.tube(ring(2.5, 4.62, i * 2 + 1), ring(2.5, 4.90, i * 2 + 1), 0.010, "brass", 4)
        b.tube(ring(2.5, 4.66, i * 2), ring(2.5, 4.72, i * 2), 0.022, "brass", 6)
        ball(b, ring(2.5, 4.775, i * 2), 0.055, "globe", 8, 5)
        if i % 2 == 0:
            b.tube(ring(1.55, 5.05, i * 2), ring(1.55, 5.10, i * 2), 0.020, "brass", 6)
            ball(b, ring(1.55, 5.155, i * 2), 0.050, "globe", 8, 5)
        if i % 3 == 0:
            b.tube(ring(2.5, 4.90, i * 2), ring(1.55, 5.02, i * 2), 0.012, "brass", 4)
            b.tube(ring(1.55, 5.02, i * 2), Vector((0, 0, 7.6)), 0.007, "brass", 4)
    for at, to, *_ in CANS:
        d = (Vector(to) - Vector(at)).normalized()
        b.tube(Vector(at) - d * 0.26, Vector(at), 0.065, "dark", 10, caps=True, r2=0.080)
    for i in (2, 6):
        f = ALL[i]
        w, h, z = 3.3, 3.3 * 9 / 16, 3.75
        c = f.at(FRONT + ROWS * DEPTH - 0.35, 0, z)
        up = Vector((0, 0, h)) - f.n * 0.22
        b.sheet(c + f.u * w / 2, f.u * -w, up, "screen", (0, 1120, 1280, 720), 3, 2)
        turned = Matrix((f.u, up.normalized(), f.u.cross(up.normalized()))).transposed()
        v, t = up.normalized(), 0.07                                       # a frame of four bars, a dark back
        for e in (-1, 1):
            b.box(c + up / 2 + f.u * e * (w + t) / 2 + f.n * 0.02, (t, up.length + 2 * t, 0.09), "brass", turned, cut=0.4)
            b.box(c + up / 2 + v * e * (up.length + t) / 2 + f.n * 0.02, (w, t, 0.09), "brass", turned, cut=0.4)
        b.box(c + up / 2 + f.n * 0.07, (w, up.length, 0.02), "dark", turned)
        for e in (-1, 1):
            b.tube(c + up + f.u * e * w * 0.35, c + f.u * e * w * 0.35 + Vector((0, 0, 7.4 - z)), 0.014, "steel", 5, 0.6)
    return b.done()


def lights():
    """What shines: the lenses, their beams. The table's lamp only lights the bake."""
    q, lamp = Build("lenses"), Build("lamp")
    for sx, sy, w, d in ((0.715, 0, 0.15, 2.82), (-0.715, 0, 0.15, 2.82), (0, 1.335, 1.28, 0.15), (0, -1.335, 1.28, 0.15)):
        lamp.face([(sx - w / 2, sy + d / 2, LAMP), (sx + w / 2, sy + d / 2, LAMP), (sx + w / 2, sy - d / 2, LAMP), (sx - w / 2, sy - d / 2, LAMP)], "panel")
    for at, to, watts, color, angle in CANS:
        at, d = Vector(at), (Vector(to) - Vector(at)).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        c = at + d * 0.004
        q.face([c + (x * math.cos(TAU * i / 12) + y * math.sin(TAU * i / 12)) * 0.070 for i in range(12)], "lens")
        spot(at + d * 0.03, to, watts, color, angle, 0.10, 0.9)
    return q.done(), lamp.done()


def table():
    """Stands in for the game's table: only its shadow counts."""
    b = Build("table")
    b.face([(-19, -19, -0.05), (19, -19, -0.05), (19, 19, -0.05), (-19, 19, -0.05)], "dark")
    b.box((0, 0, 0.66), (1.48, 2.74, 0.10), "table")
    ob = b.done()
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "..", "table", "table_column.glb"))
    for o in set(scene.objects) - before:
        o.location.z += 0.72
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(MAT["table"])
        o.parent = ob
    return ob


def fill():
    """The rest of the house: faint and warm, from all over the ceiling. It keeps the
    shadow of the table from going black."""
    li = bpy.data.lights.new("fill", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", 11, 12, 34, (1.0, 0.80, 0.62)
    ob = bpy.data.objects.new("fill", li)
    ob.location = (0, 0, 6.6)
    scene.collection.objects.link(ob)


cans()
fill()
SEATS, CARPET, STANDS, CURTAINS, PANELS, RIGGING = seats(), floor(), stands(), curtains(), panels(), rigging()
LENSES, LAMP_OB = lights()
TABLE = table()
LENSES.visible_diffuse = False
for ob in scene.objects:
    if ob.type == "LIGHT" and ob.data.type != "AREA":
        ob.data.energy *= 2.0 if ob.location.z < 3.6 else 3.4

world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.40, 0.20, 0.13, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.008

CAMERAS = {
    "wide": ((3.0, -5.2, 2.6), (-0.5, 1.0, 1.35), 20),
    "eye": ((0.3, -2.6, 1.40), (0, 1.5, 0.95), 26),
    "side": ((-3.4, -3.2, 1.35), (0.9, 1.4, 1.0), 22),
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
        bake_picture(CARPET, 4096, int(420 * k), OUT)
        sys.exit()
    unfold(STANDS)
    size = 2048 if k >= 1 else 1024
    bake_picture(CARPET, size, int(420 * k), OUT)
    bake_picture(STANDS, size, int(320 * k), OUT)
    bake_picture(CURTAINS, size, int(320 * k), OUT)
    paint = paints({**METAL, "nosing": (0.24, 0.13, 0.045)})
    for ob in (RIGGING, PANELS, SEATS):
        bake_corners(ob, int(700 * k), paint, {"art": PRINT, "screen": SCREEN}, {"led": (2.6, 1.8, 1.0), "step_led": (1.6, 0.83, 0.35), "globe": (3.4, 2.5, 1.5)}, ("art",))
        shine_back(ob, ROUGH)
    for o in [*TABLE.children, TABLE, LAMP_OB]:
        bpy.data.objects.remove(o)
    export(os.path.join(OUT, "theatre.glb"))
