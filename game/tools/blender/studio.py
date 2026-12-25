# Copyright (c) 2026 Bida Sim fork authors.
#
# studio.py — builds the studio hall and bakes its light with Cycles, so the game
# only has to show it. Metres; z up, the long side of the table along y, floor at 0
# (the kernel's axes, only lower). Run from game/:
#   blender -b --python tools/blender/studio.py -- look out.png [camera]   one picture
#   blender -b --python tools/blender/studio.py -- bake                    assets/studio/
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "studio"))
TAU = math.tau
FX, FY = 4.7, 5.5                  # half size of the stage
GAP = 0.9                          # stage to stands
ROWS, RISE, DEPTH = 9, 0.34, 0.78
GRID = 5.3                         # height of the truss
LAMP = 1.82                        # underside of the lamp: bed 0.77 + 1.05 (ArenaLamp)
random.seed(4)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# ---- materials ----------------------------------------------------------------
def material(name, color, noise=0.0, scale=6.0, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if emit is not None:
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value = (*color, 1)
        e.inputs[1].default_value = emit
        nt.links.new(e.outputs[0], out.inputs[0])
        return m
    d = nt.nodes.new("ShaderNodeBsdfDiffuse")
    d.inputs[0].default_value = (*color, 1)
    nt.links.new(d.outputs[0], out.inputs[0])
    if noise:
        pos = nt.nodes.new("ShaderNodeNewGeometry")
        total = None
        for s, w in ((scale, 0.6), (scale * 9, 0.4)):
            n = nt.nodes.new("ShaderNodeTexNoise")
            n.inputs["Scale"].default_value = s
            n.inputs["Detail"].default_value = 6
            nt.links.new(pos.outputs["Position"], n.inputs["Vector"])
            k = nt.nodes.new("ShaderNodeMath")
            k.operation = "MULTIPLY_ADD"
            k.inputs[1].default_value = w * 2.4 * noise
            k.inputs[2].default_value = 0.0
            nt.links.new(n.outputs[0], k.inputs[0])
            if total:
                nt.links.new(total.outputs[0], k.inputs[2])
            else:
                k.inputs[2].default_value = 1.0 - 1.2 * noise
            total = k
        mix = nt.nodes.new("ShaderNodeVectorMath")
        mix.operation = "SCALE"
        mix.inputs[0].default_value = color
        nt.links.new(total.outputs[0], mix.inputs["Scale"])
        nt.links.new(mix.outputs[0], d.inputs[0])
    return m


def art_material(name, glow):
    """The printed atlas; a screen shines by itself, a banner only a little."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(OUT, "art.webp"), check_existing=True)
    e = nt.nodes.new("ShaderNodeEmission")
    e.inputs[1].default_value = glow
    d = nt.nodes.new("ShaderNodeBsdfDiffuse")
    a = nt.nodes.new("ShaderNodeAddShader")
    nt.links.new(tex.outputs[0], e.inputs[0])
    nt.links.new(tex.outputs[0], d.inputs[0])
    nt.links.new(e.outputs[0], a.inputs[0])
    nt.links.new(d.outputs[0], a.inputs[1])
    nt.links.new(a.outputs[0], out.inputs[0])
    return m


MAT = {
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
    "led": material("led", (0.20, 0.42, 1.0), emit=7.0),
    "step_led": material("step_led", (1.0, 0.74, 0.44), emit=5.0),
    "steel": material("steel", (0.42, 0.43, 0.46)),
    "dark": material("dark", (0.030, 0.031, 0.036)),
    "chair": material("chair", (0.120, 0.128, 0.145), 0.35, 9.0),
    "table": material("table", (0.03, 0.03, 0.03)),
    "panel": material("panel", (1.0, 0.965, 0.92), emit=11.0),
    "lens": material("lens", (1.0, 0.80, 0.46), emit=14.0),
    "art": art_material("art", 0.35),
    "screen": art_material("screen", 0.9),
}


# ---- meshes -------------------------------------------------------------------
class Build:
    """Collects boxes, tubes and sheets into one object."""

    def __init__(self, name):
        self.name, self.v, self.f, self.m, self.uv, self.smooth, self.mats = name, [], [], [], [], [], []

    def _mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def face(self, pts, mat, uv=None, smooth=False):
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(i, i + len(pts))))
        self.m.append(self._mat(mat))
        self.uv.append(uv or [(0, 0)] * len(pts))
        self.smooth.append(smooth)

    def box(self, at, size, mat, turn=None, skip="", cut=0.0):
        """`cut`: longest edge of a piece, so that light baked per vertex has room."""
        t = turn or Matrix.Identity(3)
        at, h = Vector(at), Vector(size) * 0.5
        for ax in range(3):
            u, w = (ax + 1) % 3, (ax + 2) % 3
            for s in (-1, 1):
                if ("-" if s < 0 else "+") + "xyz"[ax] in skip:
                    continue
                nu = max(1, math.ceil(size[u] / cut)) if cut else 1
                nw = max(1, math.ceil(size[w] / cut)) if cut else 1
                for i in range(nu):
                    for j in range(nw):
                        pts = []
                        for a, b in ((0, 0), (1, 0), (1, 1), (0, 1)) if s > 0 else ((0, 0), (0, 1), (1, 1), (1, 0)):
                            p = Vector((0, 0, 0))
                            p[ax] = h[ax] * s
                            p[u] = h[u] * (2 * (i + a) / nu - 1)
                            p[w] = h[w] * (2 * (j + b) / nw - 1)
                            pts.append(at + t @ p)
                        self.face(pts, mat)

    def tube(self, a, b, r, mat, sides=6, cut=0.0, caps=False, r2=None):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        n = max(1, math.ceil((b - a).length / cut)) if cut else 1
        r2 = r if r2 is None else r2
        ring = lambda k, i: a.lerp(b, k / n) + (x * math.cos(TAU * i / sides) + y * math.sin(TAU * i / sides)) * (r + (r2 - r) * k / n)
        for k in range(n):
            for i in range(sides):
                self.face([ring(k, i), ring(k, i + 1), ring(k + 1, i + 1), ring(k + 1, i)], mat, smooth=True)
        if caps:
            self.face([ring(0, -i) for i in range(sides)], mat)
            self.face([ring(n, i) for i in range(sides)], mat)

    def sheet(self, at, u, v, mat, rect, nu=1, nv=1):
        """A printed sheet: `at` its lower left corner, `rect` x, y, w, h in the atlas."""
        at, u, v = Vector(at), Vector(u), Vector(v)
        x, y, w, h = [c / 2048 for c in rect]
        for i in range(nu):
            for j in range(nv):
                c = [(i / nu, j / nv), ((i + 1) / nu, j / nv), ((i + 1) / nu, (j + 1) / nv), (i / nu, (j + 1) / nv)]
                self.face([at + u * p + v * q for p, q in c], mat, [(x + w * p, 1 - y - h * (1 - q)) for p, q in c])

    def done(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.v, [], self.f)
        for m in self.mats:
            me.materials.append(MAT[m])
        me.polygons.foreach_set("material_index", self.m)
        me.polygons.foreach_set("use_smooth", self.smooth)
        uv = me.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", [c for f in self.uv for p in f for c in p])
        me.validate()
        import bmesh
        bm = bmesh.new()                   # smooth pieces share their corners
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if any(f.smooth for f in v.link_faces)], dist=0.0004)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(self.name, me)
        scene.collection.objects.link(ob)
        return ob


def spot(at, to, watts, color, angle, soft=0.12, blend=0.6):
    li = bpy.data.lights.new("spot", "SPOT")
    li.energy, li.color, li.spot_size, li.spot_blend, li.shadow_soft_size = watts, color, math.radians(angle), blend, soft
    ob = bpy.data.objects.new("spot", li)
    ob.location = at
    ob.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(ob)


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
                at = lambda x, y, z: r @ Vector((d + x, s + y, top + z))
                # the back: leaning, its upper corners rounded off
                shape = [(-0.235, 0.36), (0.235, 0.36), (0.240, 0.76), (0.205, 0.835), (0.13, 0.862), (-0.13, 0.862), (-0.205, 0.835), (-0.240, 0.76)]
                lean = lambda z: 0.52 + (z - 0.36) * 0.20
                front = [at(lean(z), -y, z) for y, z in shape]
                rear = [at(lean(z) + 0.055, -y, z) for y, z in shape]
                b.face(front, "seat")
                b.face(rear[::-1], "shell")
                for a in range(1, 8):
                    c = (a + 1) % 8
                    b.face([front[c], front[a], rear[a], rear[c]], "seat")
                # the pan, folded up against it
                low, high = [(0.40, 0.30), (0.445, 0.665)], [(0.485, 0.29), (0.510, 0.66)]
                (x0, z0), (x1, z1) = low
                (x2, z2), (x3, z3) = high
                y = 0.225
                b.face([at(x0, y, z0), at(x0, -y, z0), at(x1, -y, z1), at(x1, y, z1)][::-1], "shell")
                b.face([at(x1, y, z1), at(x1, -y, z1), at(x3, -y, z3), at(x3, y, z3)][::-1], "seat")
                for e in (-1, 1):
                    q = [at(x0, e * y, z0), at(x1, e * y, z1), at(x3, e * y, z3), at(x2, e * y, z2)]
                    b.face(q if e < 0 else q[::-1], "seat")
                # the standard between two chairs, with its arm
                for e in (-1, 1) if i == 0 else (1,):
                    b.box(at(0.50, e * 0.28, 0.29), (0.10, 0.030, 0.56), "shell", r, "-z")
                    b.box(at(0.43, e * 0.28, 0.585), (0.27, 0.050, 0.035), "shell", r)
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
CANS = []                      # where, aimed at, watts, colour, angle, length of its beam


def cans():
    warm, amber, blue, white = (1.0, 0.72, 0.42), (1.0, 0.56, 0.26), (0.30, 0.45, 1.0), (1.0, 0.93, 0.84)
    for (x, y), (sx, sy) in zip(TOWERS, CORNERS):
        # from the foot of each tower up along it and onto the velvet behind
        CANS.append(((x + sx * 0.35, y + sy * 0.05, 0.10), (x + sx * 0.75, y + sy * 0.75, 4.6), 190, amber, 44, 2.6))
        CANS.append(((x - sx * 0.1, y + sy * 0.40, 0.10), (x - sx * 0.55, y + sy * 1.9, 4.6), 150, warm, 40, 2.6))
        # from the truss down onto it
        CANS.append(((x - sx * 1.1, y - sy * 0.15, GRID - 0.30), (x - sx * 0.9, y + sy * 2.4, 1.6), 260, warm, 34, 3.2))
        CANS.append(((x - sx * 0.1, y - sy * 1.3, GRID - 0.30), (x + sx * 2.4, y - sy * 1.0, 1.4), 260, warm, 34, 3.2))
    for s in (-1, 1):
        for q in (-1.25, 1.25):
            CANS.append(((q, s * (FY + 0.85), GRID - 0.30), (q * 1.3, s * (FY + 5.2), 1.2), 340, blue, 60, 4.2))
            CANS.append(((s * (FX + 0.75), q * 1.35, GRID - 0.30), (s * (FX + 5.0), q * 1.6, 1.2), 340, blue, 60, 4.2))
        # tight white ones that only draw their beams over the rows
        for q in (-3.3, 3.3):
            CANS.append(((q, s * (FY + 0.85), GRID - 0.30), (q * 0.75, s * (FY + 6.5), 2.2), 60, white, 16, 5.6))
            CANS.append(((s * (FX + 0.75), q * 1.15, GRID - 0.30), (s * (FX + 6.5), q * 0.8, 2.2), 60, white, 16, 5.6))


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
    for at, to, _, _, _, _ in CANS:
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


def chair(b, x, y, a):
    """A tub armchair looking along `a`."""
    r = Matrix.Rotation(a, 3, "Z")
    at = lambda p: Vector((x, y, 0)) + r @ Vector(p)
    n = 22
    # the shell: round the back and forward on both sides, higher behind
    shape = [(0.30, 0.04), (0.30, 0.30), (0.305, 0.90), (0.325, 0.97), (0.36, 1.0), (0.395, 0.97), (0.415, 0.88), (0.40, 0.30), (0.375, 0.04)]
    rings = []
    for i in range(n + 1):
        t = -1 + 2 * i / n
        th = math.pi + t * 1.95
        high = 0.76 - 0.20 * max(0.0, abs(t) - 0.25) ** 1.2 * 1.3
        ring = []
        for q, h in shape:
            px, py = math.cos(th) * q, math.sin(th) * q
            if abs(t) > 0.72:                       # the arms run straight on
                e = 1 if t > 0 else -1
                th0 = math.pi + e * 0.72 * 1.95
                run = (abs(t) - 0.72) * 1.05
                px, py = math.cos(th0) * q + run, math.sin(th0) * q
            ring.append(at((px, py * 1.06, 0.08 + (high - 0.08) * h)))
        rings.append(ring)
    m = len(shape)
    for i in range(n):
        for k in range(m):
            b.face([rings[i][k], rings[i][(k + 1) % m], rings[i + 1][(k + 1) % m], rings[i + 1][k]], "chair", smooth=True)
    b.face(rings[0][::-1], "chair")
    b.face(rings[-1], "chair")
    # the cushion
    k = 24
    outline = lambda q, z: [at((q * 0.32 * (abs(math.cos(TAU * i / k)) ** 0.7) * math.copysign(1, math.cos(TAU * i / k)) + 0.04,
                                q * 0.31 * (abs(math.sin(TAU * i / k)) ** 0.7) * math.copysign(1, math.sin(TAU * i / k)), z)) for i in range(k)]
    prev = outline(1.0, 0.08)
    for q, z in ((1.0, 0.36), (0.98, 0.40), (0.90, 0.43), (0.5, 0.445)):
        cur = outline(q, z)
        for i in range(k):
            b.face([prev[i], prev[(i + 1) % k], cur[(i + 1) % k], cur[i]], "chair", smooth=True)
        prev = cur
    b.face(prev, "chair", smooth=True)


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
    p = p.done()
    q = Build("lenses")
    beams = Build("beams")
    for at, to, watts, color, angle, long in CANS:
        at, d = Vector(at), (Vector(to) - Vector(at)).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        c = at + d * 0.004
        q.face([c + (x * math.cos(TAU * i / 12) + y * math.sin(TAU * i / 12)) * 0.082 for i in range(12)], "lens")
        spot(at + d * 0.03, to, watts, color, angle)
        # light in the haze: an open cone, uv.y along it, its colour chosen by uv.x
        far = math.tan(math.radians(angle * 0.30)) * long + 0.08
        k = 14
        hue = 0.25 if color[2] < 0.7 else 0.75
        for i in range(k):
            a0, a1 = TAU * i / k, TAU * (i + 1) / k
            ring = lambda a, t: at + d * (0.02 + long * t) + (x * math.cos(a) + y * math.sin(a)) * (0.08 + (far - 0.08) * t)
            beams.face([ring(a0, 0), ring(a1, 0), ring(a1, 1), ring(a0, 1)], "lens", [(hue, 1), (hue, 1), (hue, 0), (hue, 0)], True)
    return p, q.done(), beams.done()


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
    li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", 13, 14, 170, (0.72, 0.82, 1.0)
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
PANELS, LENSES, BEAMS = lights()
TABLE = table()
BEAMS.hide_render = True
LENSES.visible_diffuse = False         # the spots do their work, without the sparkle

world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.12, 0.17, 0.34, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.035

scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "OPTIX"
prefs.get_devices()
for d in prefs.devices:
    d.use = d.type == "OPTIX"
scene.cycles.device = "GPU"
scene.cycles.max_bounces = 6
scene.cycles.diffuse_bounces = 5
scene.cycles.sample_clamp_indirect = 4.0
scene.view_settings.view_transform = "Standard"

CAMERAS = {
    "wide": ((3.0, -9.4, 2.5), (-0.5, 0.5, 1.25), 24),
    "eye": ((0.4, -2.6, 1.45), (0, 1.5, 0.95), 26),
    "side": ((-3.4, -3.6, 1.35), (0.9, 1.4, 1.0), 22),
}


def look(path, which):
    at, to, lens = CAMERAS[which]
    cd = bpy.data.cameras.new("c")
    cd.lens = lens
    c = bpy.data.objects.new("c", cd)
    c.location = at
    c.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(c)
    scene.camera = c
    scene.cycles.samples = 96
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


args = sys.argv[sys.argv.index("--") + 1:]
print("tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"})
if args[0] == "look":
    for w in args[2:] or ["wide"]:
        look(os.path.abspath(args[1]).replace(".png", "_%s.png" % w), w)


# ---- baking ---------------------------------------------------------------------
WHITE_UV = (0.02, 0.05)            # a white spot of the atlas, for what is not printed
HALF_RANGE = 2.0                   # vertex light is stored as sqrt(light / this)
GLOW = {"art": 0.22, "screen": 0.9}
SHINE = {"led": (0.34, 0.66, 1.50), "step_led": (1.5, 1.05, 0.6)}      # these simply shine


def only(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def bake_picture(ob, size, samples):
    """Light and paint together into one picture, on the UVs the object has."""
    im = bpy.data.images.new(ob.name, size, size, float_buffer=True, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    for m in ob.data.materials:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = im
        m.node_tree.nodes.active = n
    only(ob)
    scene.cycles.samples = samples
    scene.render.bake.margin = 6
    bpy.ops.object.bake(type="COMBINED", pass_filter={"DIRECT", "INDIRECT", "DIFFUSE", "EMIT"})
    px = np.empty(size * size * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    print("baked", ob.name, "p50 p99 max", [round(float(np.percentile(px.reshape(-1, 4)[:, :3], q)), 3) for q in (50, 99, 100)])
    np.save(os.path.join(os.environ.get("BAKE_TMP", OUT), ob.name + ".npy"), px.reshape(size, size, 4)[::-1, :, :3].astype(np.float16))
    for m in ob.data.materials:
        m.node_tree.nodes.remove(m.node_tree.nodes.active)


def bake_corners(ob, samples):
    """Light alone at every corner of every face, then times the paint."""
    me = ob.data
    col = me.color_attributes.new("Light", "FLOAT_COLOR", "CORNER")
    me.color_attributes.active_color = col
    only(ob)
    scene.cycles.samples = samples
    scene.render.bake.target = "VERTEX_COLORS"
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, target="VERTEX_COLORS")
    v = np.empty(len(me.loops) * 4, dtype=np.float32)
    col = me.color_attributes["Light"]
    col.data.foreach_get("color", v)
    v = v.reshape(-1, 4)
    uv = me.uv_layers[0].data
    for p in me.polygons:
        name = me.materials[p.material_index].name
        for i in p.loop_indices:
            if name in GLOW:
                v[i, :3] = v[i, :3] + GLOW[name]
            elif name in SHINE:
                v[i, :3] = SHINE[name]
                uv[i].uv = WHITE_UV
            else:
                v[i, :3] *= PAINT[name]
                uv[i].uv = WHITE_UV
    v[:, :3] = np.sqrt(np.clip(v[:, :3] / HALF_RANGE, 0, 1))
    v[:, 3] = 1
    col.data.foreach_set("color", v.ravel())


PAINT = {k: tuple(m.node_tree.nodes["Diffuse BSDF"].inputs[0].default_value)[:3] for k, m in MAT.items() if "Diffuse BSDF" in m.node_tree.nodes}
NOISY = {"chair": (0.120, 0.128, 0.145), "nosing": (0.32, 0.35, 0.44)}
PAINT.update(NOISY)


def lay_out(ob):
    """UVs for the floor (straight down) and the stands (packed)."""
    uv = ob.data.uv_layers[0].data
    if ob is FLOOR:
        for p in ob.data.polygons:
            for i in p.loop_indices:
                c = ob.data.vertices[ob.data.loops[i].vertex_index].co
                uv[i].uv = (0.5 + c.x / (FX * 2) * 0.99, 0.5 + c.y / (FY * 2) * 0.99) if p.normal.z > 0.5 else (0.001 + (c.x + c.y) * 1e-4, 0.001 + c.z * 1e-3)
        return
    only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0015, area_weight=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")


if args[0] == "bake":
    k = float(os.environ.get("BAKE_K", "1"))
    lay_out(FLOOR)
    lay_out(STANDS)
    size = 2048 if k >= 1 else 1024
    bake_picture(FLOOR, size, int(420 * k))
    bake_picture(STANDS, size, int(320 * k))
    bake_picture(CURTAINS, size, int(320 * k))
    for ob in (RIGGING, FURNITURE, RIG, SEATS):
        bake_corners(ob, int(700 * k))
    for o in [*TABLE.children, TABLE]:
        bpy.data.objects.remove(o)
    for ob in (o for o in scene.objects if o.type == "MESH"):
        ob.data.materials.clear()          # one surface each; the game dresses them
        ob.data.materials.append(bpy.data.materials.new(ob.name + "_m"))
        for p in ob.data.polygons:
            p.material_index = 0
        ob.hide_render = False
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "studio.glb"), export_format="GLB", export_yup=True, export_lights=False,
        export_cameras=False, export_animations=False, export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
        export_all_vertex_colors=False, export_image_format="NONE")
