# Copyright (c) 2026 Bida Sim fork authors.
#
# studio.py — builds the studio hall and bakes its light with Cycles, so the game
# only has to show it. Metres; z up, the long side of the table along y, floor at 0
# (the kernel's axes, only lower). Run from game/:
#   blender -b --python tools/blender/studio.py -- look out.png [camera]   one picture
#   blender -b --python tools/blender/studio.py -- bake                    assets/studio/
#   blender -b --python tools/blender/studio.py -- film <folder>           what shines mirrors: film.py, film.gd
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

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "studio"))
FX, FY = 4.7, 5.5                  # half size of the stage
GAP = 0.9                          # stage to stands
ROWS, RISE, DEPTH = 9, 0.34, 0.78
GRID = 5.3                         # height of the truss
LAMP = 1.82                        # underside of the lamp: bed 0.77 + 1.05 (ArenaLamp)
random.seed(4)
ART = os.path.join(OUT, "art.webp")
hall_kit.HALF_RANGE = 4.0          # as in film_hall.gdshader
PRINT, SCREEN, LED, STEP = 0.12, 0.18, 1.6, 2.0      # how much these shine by themselves
METAL = {"steel": (0.95, 0.96, 1.0)}      # more than it scatters: what it mirrors
ROUGH = {"steel": 0.30, "chair": 0.60, "dark": 0.50}


MAT.update({
    "mat_a": material("mat_a", (0.094, 0.096, 0.102), 0.22, 2.3),
    "mat_b": material("mat_b", (0.078, 0.080, 0.086), 0.22, 2.7),
    "mat_c": material("mat_c", (0.110, 0.112, 0.118), 0.22, 2.1),
    "black": material("black", (0.018, 0.019, 0.023), 0.4, 3.0),
    "step": material("step", (0.045, 0.052, 0.085), 0.5, 2.0),
    "nosing": material("nosing", (0.16, 0.17, 0.20), 0.3, 5.0),
    "seat": material("seat", (0.085, 0.092, 0.130)),
    "shell": material("shell", (0.030, 0.031, 0.036)),
    "red": material("red", (0.27, 0.021, 0.022), 0.35, 1.5),
    "drape": material("drape", (0.17, 0.18, 0.22), 0.35, 1.5),
    "led": material("led", (0.20, 0.42, 1.0), emit=LED),
    "step_led": material("step_led", (1.0, 0.74, 0.44), emit=STEP),
    "steel": material("steel", (0.42, 0.43, 0.46)),
    "dark": material("dark", (0.030, 0.031, 0.036)),
    "chair": material("chair", (0.204, 0.218, 0.247), 0.35, 9.0),
    "table": material("table", (0.03, 0.03, 0.03)),
    "panel": material("panel", (1.0, 0.965, 0.92), emit=8.0),
    "lens": material("lens", (1.0, 0.80, 0.46), emit=14.0),
    "art": art_material("art", PRINT, ART),
    "screen": art_material("screen", SCREEN, ART),
})


# ---- the hall -------------------------------------------------------------------
def floor():
    """The stage: rubber tiles, no two alike, with dark joints."""
    b = Build("floor")
    b.box((0, 0, -0.30), (FX * 2, FY * 2, 0.58), "black", skip="+z")
    b.face([(-FX, -FY, -0.008), (FX, -FY, -0.008), (FX, FY, -0.008), (-FX, FY, -0.008)], "black")
    n, m = 10, 12
    for i in range(n):
        for j in range(m):
            w, d = FX * 2 / n, FY * 2 / m
            z = random.uniform(-0.0015, 0.0015)
            kind = random.choice(["mat_a", "mat_a", "mat_a", "mat_b", "mat_c"])
            x, y = -FX + (i + 0.5) * w, -FY + (j + 0.5) * d
            g = 0.0030
            pts = [(x - w / 2 + g, y - d / 2 + g, z), (x + w / 2 - g, y - d / 2 + g, z), (x + w / 2 - g, y + d / 2 - g, z), (x - w / 2 + g, y + d / 2 - g, z)]
            b.face(pts, kind)
    return b.done()


SIDES = {                      # stands: turn of the side, distance of the first step, half width
    "right": (0, FX + GAP, 4.2),
    "back": (90, FY + GAP, 3.5),
    "left": (180, FX + GAP, 4.2),
    "front": (270, FY + GAP + 1.2, 5.2),
}


def stands():
    b = Build("stands")
    for turn, start, half in SIDES.values():
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        for k in range(ROWS):
            top = 0.05 + k * RISE
            d = start + k * DEPTH
            b.box(r @ Vector((d + DEPTH / 2 + 0.02, 0, top / 2 - 0.3)), (DEPTH, half * 2, top + 0.6), "step", r, "-z+x")
            b.box(r @ Vector((d + 0.02, 0, top + 0.012)), (0.05, half * 2, 0.024), "nosing", r, "-z")
            if k:
                for e in (-1, 1):                                                                   # half steps in the aisles
                    b.box(r @ Vector((d - 0.14, e * (half - 0.36), top - RISE * 0.75)), (0.30, 0.6, RISE * 0.5), "step", r, "-z")
                    b.box(r @ Vector((d - 0.275, e * (half - 0.36), top - RISE * 0.5 + 0.008)), (0.04, 0.6, 0.02), "nosing", r)
            for e in (-1, 1):                                                                       # a light in every riser of them
                b.box(r @ Vector((d - 0.004, e * (half - 0.36), top - 0.045)), (0.012, 0.44, 0.016), "step_led", r)
    return b.done()


def seats():
    """Empty tip-up chairs, row on row. Shaded per vertex."""
    b = Build("seats")
    for turn, start, half in SIDES.values():
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        n = int((half * 2 - 1.55) / 0.56)
        for k in range(ROWS):
            top, d = 0.05 + k * RISE, start + k * DEPTH
            for i in range(n):
                s = (i - (n - 1) / 2) * 0.56
                tip_up(b, lambda x, y, z: r @ Vector((d + x, s + y, top + z)), r, i == 0)
    return b.done()


CORNERS = [(1, 1), (-1, 1), (-1, -1), (1, -1)]


def curtains():
    """Velvet across the corners and all round the back. Each piece has its own cell of the bake."""
    pieces = []
    for sx, sy in CORNERS:
        back = (3.7 if sy > 0 else 5.4)
        a, c = Vector((sx * back, sy * (FY + (3.4 if sy > 0 else 4.4)), 0)), Vector((sx * (FX + 3.4), sy * 4.4, 0))
        pieces.append((a, c, 5.6))
    ends = 13.6                            # and these are washed with light from below
    for sx in (1, -1):
        pieces.append((Vector((sx * ends, -ends - 1.2, 0)), Vector((sx * ends, ends, 0)), 7.2))
    for sy in (1, -1):
        pieces.append((Vector((-ends, sy * (ends + (1.2 if sy < 0 else 0)), 0)), Vector((ends, sy * (ends + (1.2 if sy < 0 else 0)), 0)), 7.2))
    b = Build("curtains")
    for n, (a, c, high) in enumerate(pieces):
        long = (c - a).length
        along = (c - a) / long
        out = along.cross(Vector((0, 0, 1)))
        flip = out.dot(a + c) > 0              # its face towards the stage
        steps = int(long / (0.055 if n < 4 else 0.13))
        cell = (n // 4 * 0.5 + 0.004, n % 4 * 0.25 + 0.004)
        phase = n * 1.7
        col = []
        for i in range(steps + 1):
            s = i / steps * long
            deep = 0.085 * math.sin(s * 15.5 + 1.2 * math.sin(s * 1.3 + phase)) + 0.045 * math.sin(s * 6.1 + phase)
            col.append((s, deep))
        up = 7
        for i in range(steps):
            for j in range(up):
                pts, uv = [], []
                for p, q in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    s, deep = col[i + p]
                    z = (j + q) / up
                    pts.append(a + along * s + out * deep * (1.15 - 0.45 * z) + Vector((0, 0, -0.55 + (high + 0.55) * z)))
                    uv.append((cell[0] + 0.492 * (i + p) / steps, cell[1] + 0.242 * z))
                if flip:
                    pts, uv = pts[::-1], uv[::-1]
                b.face(pts, "red" if n < 4 else "drape", uv, True)
    return b.done()


def truss(b, a, c, w=0.30, bay=0.42, r=0.022):
    a, c = Vector(a), Vector(c)
    d = (c - a).normalized()
    x = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
    y = d.cross(x)
    n = max(1, round((c - a).length / bay))
    chord = [(x * p + y * q) * w / 2 for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for o in chord:
        b.tube(a + o, c + o, r, "steel", 6, 0.6)
    for k in range(n):
        p, q = a.lerp(c, k / n), a.lerp(c, (k + 1) / n)
        for i in range(4):
            o1, o2 = chord[i], chord[(i + 1) % 4]
            if (k + i) % 2:
                o1, o2 = o2, o1
            b.tube(p + o1, q + o2, r * 0.45, "steel", 4)


TOWERS = [(sx * (FX + 0.75), sy * (FY + 0.85)) for sx, sy in CORNERS]
CANS = []                      # where, aimed at, watts, colour, angle


def cans():
    warm, amber, blue, white = (1.0, 0.72, 0.42), (1.0, 0.56, 0.26), (0.30, 0.45, 1.0), (1.0, 0.93, 0.84)
    for (x, y), (sx, sy) in zip(TOWERS, CORNERS):
        # from the foot of each tower up along it and onto the velvet behind
        CANS.append(((x + sx * 0.35, y + sy * 0.05, 0.10), (x + sx * 0.75, y + sy * 0.75, 4.6), 190, amber, 44))
        CANS.append(((x - sx * 0.1, y + sy * 0.40, 0.10), (x - sx * 0.55, y + sy * 1.9, 4.6), 150, warm, 40))
        # from the truss down onto it
        CANS.append(((x - sx * 1.1, y - sy * 0.15, GRID - 0.30), (x - sx * 0.9, y + sy * 2.4, 1.6), 260, warm, 34))
        CANS.append(((x - sx * 0.1, y - sy * 1.3, GRID - 0.30), (x + sx * 2.4, y - sy * 1.0, 1.4), 260, warm, 34))
    for s in (-1, 1):
        for q in (-1.25, 1.25):
            CANS.append(((q, s * (FY + 0.85), GRID - 0.30), (q * 1.3, s * (FY + 5.2), 1.2), 340, blue, 60))
            CANS.append(((s * (FX + 0.75), q * 1.35, GRID - 0.30), (s * (FX + 5.0), q * 1.6, 1.2), 340, blue, 60))
        # tight white ones that only draw their beams over the rows
        for q in (-3.3, 3.3):
            CANS.append(((q, s * (FY + 0.85), GRID - 0.30), (q * 0.75, s * (FY + 6.5), 2.2), 60, white, 16))
            CANS.append(((s * (FX + 0.75), q * 1.15, GRID - 0.30), (s * (FX + 6.5), q * 0.8, 2.2), 60, white, 16))


def rigging():
    """Towers, the square of truss on them, lights. Shaded per vertex."""
    b = Build("rigging")
    for x, y in TOWERS:
        truss(b, (x, y, -0.55), (x, y, GRID - 0.15), 0.34)
        b.box((x, y, -0.02), (0.62, 0.62, 0.05), "steel")
    z = GRID
    x, y = TOWERS[0]
    for s in (-1, 1):
        truss(b, (-x, s * y, z), (x, s * y, z))
        truss(b, (s * x, -y, z), (s * x, y, z))
        truss(b, (-x, s * 1.9, z), (x, s * 1.9, z))
    for at, to, *_ in CANS:
        at, d = Vector(at), (Vector(to) - Vector(at)).normalized()
        b.tube(at - d * 0.30, at, 0.075, "dark", 10, caps=True, r2=0.095)
        if at.z > 2:
            b.tube(at - d * 0.12, (at.x, at.y, GRID - 0.12), 0.012, "dark", 4)
    # flags on the two towers behind the head of the table
    for (tx, ty), (sx, sy) in zip(TOWERS, CORNERS):
        rect = (1284, 964, 380, 1080) if sx * sy > 0 else (1668, 964, 380, 1080)
        u = Vector((-sy, sx, 0)).normalized() * (0.92 if sy > 0 else 0.92)
        c = Vector((tx, ty, 0)) + Vector((-sx, -sy, 0)).normalized() * 0.30
        if u.cross(Vector((0, 0, 1))).dot(Vector((-sx, -sy, 0))) < 0:
            u = -u
        b.sheet(c - u / 2 + Vector((0, 0, 1.85)), u, (0, 0, 2.61), "art", rect, 4, 10)
        for h in (1.85, 4.46):
            b.tube(c - u * 0.54 + Vector((0, 0, h)), c + u * 0.54 + Vector((0, 0, h)), 0.018, "steel", 6)
    return b.done()


BANNERS = [(0, 0, 1024, 480), (1024, 0, 1024, 480), (0, 480, 1024, 480), (1024, 480, 1024, 480)]


def furniture():
    """The banner fence on three sides and the armchairs."""
    b = Build("furniture")
    count = 0
    lean = 0.17
    for name in ("left", "back", "right"):
        turn, start, half = SIDES[name]
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        d = (FY if name == "back" else FX) - 0.28
        reach = (FX if name == "back" else FY) - 0.62
        n = 6 if name == "back" else 7
        w = reach * 2 / n
        for i in range(n):
            s = -reach + i * w
            # seen from the table, left to right runs along -s
            low = r @ Vector((d, s + 0.02, 0.06))
            up = r @ Vector((lean, 0, 0.76))
            along = r @ Vector((0, w - 0.04, 0))
            face = along.cross(up)
            if face.dot(r @ Vector((-1, 0, 0))) < 0:
                low, along = low + along, -along
            b.sheet(low, along, up, "art", BANNERS[count % 4], 5, 3)
            count += 1
        for i in range(n + 1):
            s = -reach + i * w
            b.tube(r @ Vector((d + 0.0, s, 0.0)), r @ Vector((d + lean + 0.02, s, 0.88)), 0.017, "steel", 6, 0.3)
            b.tube(r @ Vector((d + 0.42, s, 0.0)), r @ Vector((d + lean + 0.02, s, 0.86)), 0.013, "steel", 5, 0.4)
        b.tube(r @ Vector((d + lean + 0.02, -reach, 0.87)), r @ Vector((d + lean + 0.02, reach, 0.87)), 0.024, "dark", 6, 0.5)
        b.box(r @ Vector((d - 0.055, 0, 0.016)), (0.022, reach * 2, 0.020), "led", r, "-z", cut=1.2)       # a line of light along its foot
        b.box(r @ Vector((d + 0.19, 0, 0.40)), (0.012, reach * 2, 0.62), "dark", r @ Matrix.Rotation(0.2, 3, "Y"), cut=0.8)
    for x, y, a in ((3.55, 4.15, 225), (2.35, 4.65, 255), (-3.55, 4.15, 315), (-2.35, 4.65, 285)):
        chair(b, x, y, math.radians(a))
    for x in (-2.95, 2.95):               # a small table for two glasses of water between them
        y = 4.55
        b.tube((x, y, 0.0), (x, y, 0.018), 0.17, "dark", 20, caps=True)
        b.tube((x, y, 0.018), (x, y, 0.50), 0.020, "steel", 8)
        b.tube((x, y, 0.50), (x, y, 0.525), 0.235, "dark", 28, caps=True)
        for q in (-0.09, 0.08):
            b.tube((x + q, y - 0.05 + q, 0.525), (x + q, y - 0.05 + q, 0.70), 0.030, "steel", 10, caps=True, r2=0.030)
            b.tube((x + q, y - 0.05 + q, 0.70), (x + q, y - 0.05 + q, 0.745), 0.030, "steel", 10, r2=0.013)
            b.tube((x + q, y - 0.05 + q, 0.745), (x + q, y - 0.05 + q, 0.765), 0.015, "led", 8, caps=True)
    return b.done()


def rig():
    """Over the table: the lamp's housing and four screens. Hidden when seen from above."""
    b = Build("rig")
    for s in (-1, 1):
        x = s * 0.545
        b.box((x, 0, LAMP + 0.05), (0.60, 2.96, 0.09), "dark", cut=0.4)
        for i in range(5):                                      # bars between the panels
            b.box((x, -1.42 + i * 0.71, LAMP), (0.56, 0.022, 0.016), "dark")
        for e in (-1, 1):
            b.box((x + e * 0.285, 0, LAMP), (0.022, 2.9, 0.016), "dark")
    for y in (-1.05, 1.05):
        b.box((0, y, LAMP + 0.12), (1.5, 0.07, 0.07), "dark")
        for s in (-1, 1):
            b.tube((s * 0.62, y, LAMP + 0.12), (s * 0.62, y * 1.8, GRID - 0.15), 0.008, "steel", 5, 0.6)
    z = 2.62
    for turn, half, w in ((0, 0.80, 1.92), (90, 1.02, 1.50), (180, 0.80, 1.92), (270, 1.02, 1.50)):
        r = Matrix.Rotation(math.radians(turn), 3, "Z")
        h = w * 9 / 16
        lean = 0.14
        low = r @ Vector((half - lean, 0, z))
        u = r @ Vector((0, 1, 0))
        up = r @ Vector((lean, 0, h))
        b.sheet(low - u * w / 2, u * w, up, "screen", (0, 964, 1280, 720), 2, 2)
        n = u.cross(up).normalized()
        turned = Matrix((u, up.normalized(), n)).transposed()
        b.box(low + up / 2 - n * 0.045, (w + 0.07, up.length + 0.07, 0.08), "dark", turned, cut=0.5)
        for e in (-1, 1):
            b.tube(low + up + u * e * w * 0.35, low + up + u * e * w * 0.35 + Vector((0, 0, GRID - z - h)), 0.014, "steel", 5, 0.6)
    return b.done()


def lights():
    """What shines: the lamp's panels and the lenses. The game gives them their glow."""
    p = Build("panels")
    for s in (-1, 1):
        for i in range(4):
            x, y = s * 0.545, -1.065 + i * 0.71
            p.face([(x - 0.275, y + 0.345, LAMP - 0.004), (x + 0.275, y + 0.345, LAMP - 0.004), (x + 0.275, y - 0.345, LAMP - 0.004), (x - 0.275, y - 0.345, LAMP - 0.004)], "panel")
    q = Build("lenses")
    for at, to, watts, color, angle in CANS:
        at, d = Vector(at), (Vector(to) - Vector(at)).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        c = at + d * 0.004
        q.face([c + (x * math.cos(TAU * i / 12) + y * math.sin(TAU * i / 12)) * 0.082 for i in range(12)], "lens")
        spot(at + d * 0.03, to, watts, color, angle)
    return p.done(), q.done()


def table():
    """Stands in for the game's table, and the ground under the stage: only their shadows count."""
    b = Build("table")
    b.face([(-19, -19, -0.6), (19, -19, -0.6), (19, 19, -0.6), (-19, 19, -0.6)], "black")
    b.box((0, 0, 0.66), (1.48, 2.74, 0.10), "table")        # the slate
    ob = b.done()
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "..", "table", "table_arch.glb"))
    for o in set(scene.objects) - before:
        o.location.z += 0.72                   # the model has its cloth at 0 (TableBuilder.BED_HEIGHT)
        o.data.materials.clear()
        o.data.materials.append(MAT["table"])
        o.parent = ob
    return ob


def fill():
    """The rest of the building: a faint, cool light from all over the ceiling."""
    li = bpy.data.lights.new("fill", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", 13, 14, 26, (0.72, 0.82, 1.0)
    ob = bpy.data.objects.new("fill", li)
    ob.location = (0, 0, 6.4)
    scene.collection.objects.link(ob)


def wash():
    """Blue light from behind the last rows up the drapes, in pools."""
    for s in (-1, 1):
        for q in range(-3, 4):
            spot((s * 12.75, q * 2.1, 3.2), (s * 13.6, q * 2.1, 5.3), 60, (0.16, 0.34, 1.0), 88, 0.2, 1.0)
            spot((q * 2.1, s * 12.75 + (-1.2 if s < 0 else 0), 3.2), (q * 2.1, s * 13.6 + (-1.2 if s < 0 else 0), 5.3), 60, (0.16, 0.34, 1.0), 88, 0.2, 1.0)


cans()
fill()
wash()
SEATS = seats()
FLOOR, STANDS, CURTAINS, RIGGING, FURNITURE, RIG = floor(), stands(), curtains(), rigging(), furniture(), rig()
PANELS, LENSES = lights()
TABLE = table()
LENSES.visible_diffuse = False         # the spots do their work, without the sparkle
for ob in scene.objects:
    if ob.type == "LIGHT" and ob.data.type != "AREA":
        ob.data.energy *= 1.15

world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.12, 0.17, 0.34, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.010

CAMERAS = {
    "wide": ((3.0, -9.4, 2.5), (-0.5, 0.5, 1.25), 24),
    "eye": ((0.4, -2.6, 1.45), (0, 1.5, 0.95), 26),
    "side": ((-3.4, -3.6, 1.35), (0.9, 1.4, 1.0), 22),
}


args = sys.argv[sys.argv.index("--") + 1:]
print("tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"})
if args[0] == "film":
    film(os.path.abspath(args[1]), (TABLE, *TABLE.children, RIG, PANELS))
if args[0] == "look":
    develop()
    for w in args[2:] or ["wide"]:
        look(os.path.abspath(args[1]).replace(".png", "_%s.png" % w), *CAMERAS[w])


# ---- baking ---------------------------------------------------------------------
GLOW = {"art": PRINT, "screen": SCREEN}
SHINE = {"led": (LED * 0.20, LED * 0.42, LED), "step_led": (STEP, STEP * 0.74, STEP * 0.44)}      # these simply shine


def lay_out_floor():
    uv = FLOOR.data.uv_layers[0].data      # straight down
    for p in FLOOR.data.polygons:
        for i in p.loop_indices:
            c = FLOOR.data.vertices[FLOOR.data.loops[i].vertex_index].co
            uv[i].uv = (0.5 + c.x / (FX * 2) * 0.99, 0.5 + c.y / (FY * 2) * 0.99) if p.normal.z > 0.5 else (0.001 + (c.x + c.y) * 1e-4, 0.001 + c.z * 1e-3)


if args[0] == "bake":
    k = float(os.environ.get("BAKE_K", "1"))
    lay_out_floor()
    if "BAKE_FINE" in os.environ:             # for the Ultra level: the floor alone, twice as fine
        bake_picture(FLOOR, 4096, int(420 * k), OUT)
        sys.exit()
    unfold(STANDS)
    size = 2048 if k >= 1 else 1024
    bake_picture(FLOOR, size, int(420 * k), OUT)
    bake_picture(STANDS, size, int(320 * k), OUT)
    bake_picture(CURTAINS, size, int(320 * k), OUT)
    paint = paints({**METAL, "chair": (0.204, 0.218, 0.247), "nosing": (0.32, 0.35, 0.44)})
    for ob in (RIGGING, FURNITURE, RIG, SEATS):
        bake_corners(ob, int(700 * k), paint, GLOW, SHINE, ("art",))
        shine_back(ob, ROUGH)
    for o in [*TABLE.children, TABLE]:
        bpy.data.objects.remove(o)
    export(os.path.join(OUT, "studio.glb"))
