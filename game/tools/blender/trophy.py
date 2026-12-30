# Copyright (c) 2026 Bida Sim fork authors.
#
# trophy.py — the trophies of the five cups (cup.gd): a black stone foot with a plate, a column
# of worked metal and a ball held up by it, each on nothing; and the last of them on a cloth,
# for the "Giải đấu" tile of the menu.
#   python tools/blender/trophy_marks.py marks
#   blender -b --python tools/blender/trophy.py -- marks folder [which ...]
#   -> 0.png .. 4.png (to assets/cups/*.webp), tile.png (to assets/menu/cup.webp)
import math
import sys

import bpy
from mathutils import Matrix, Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
TAU = math.tau
MARKS, OUT, *WHICH = sys.argv[sys.argv.index("--") + 1:]


# ---- what they are made of ---------------------------------------------------------
def material(name, color, rough, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    return m, m.node_tree, p


def cast(name, bright, deep, rough, bumps=0.0):
    """Polished metal, dark in its hollows as it is after years of rubbing."""
    m, t, p = material(name, bright, rough, 1.0)
    geo, ramp = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.44, 0.515
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (*deep, 1), (*bright, 1)
    t.links.new(geo.outputs["Pointiness"], ramp.inputs[0])
    t.links.new(ramp.outputs[0], p.inputs["Base Color"])
    if bumps:
        noise, bump = t.nodes.new("ShaderNodeTexNoise"), t.nodes.new("ShaderNodeBump")
        noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = 190.0, 3.0
        bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = bumps, 0.0012
        t.links.new(noise.outputs[0], bump.inputs["Height"])
        t.links.new(bump.outputs[0], p.inputs["Normal"])
    return m


GOLD = cast("gold", (1.00, 0.70, 0.22), (0.30, 0.13, 0.02), 0.13)
HAMMERED = cast("hammered", (0.98, 0.66, 0.21), (0.28, 0.12, 0.02), 0.24, 0.5)
SILVER = cast("silver", (0.93, 0.94, 0.96), (0.16, 0.17, 0.20), 0.11)
BRONZE = cast("bronze", (0.86, 0.43, 0.20), (0.16, 0.055, 0.02), 0.19)


def stone():
    m, t, p = material("stone", (0.008, 0.008, 0.010), 0.07)
    noise, ramp = t.nodes.new("ShaderNodeTexNoise"), t.nodes.new("ShaderNodeValToRGB")
    noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = 260.0, 4.0
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.60, 0.74
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (0.006, 0.006, 0.008, 1), (0.10, 0.10, 0.115, 1)
    t.links.new(noise.outputs[0], ramp.inputs[0])
    t.links.new(ramp.outputs[0], p.inputs["Base Color"])
    return m


STONE = stone()


def picture(t, path, wide, high):
    """An image thrown on the thing from its front (along y), its middle on the thing's own."""
    co, mp, im = (t.nodes.new("ShaderNode" + n) for n in ("TexCoord", "Mapping", "TexImage"))
    im.image = bpy.data.images.load(path)
    im.extension = "CLIP"
    turn = t.nodes.new("ShaderNodeSeparateXYZ"), t.nodes.new("ShaderNodeCombineXYZ")
    t.links.new(co.outputs["Object"], turn[0].inputs[0])
    t.links.new(turn[0].outputs["X"], turn[1].inputs["X"])
    t.links.new(turn[0].outputs["Z"], turn[1].inputs["Y"])
    mp.inputs["Scale"].default_value = (1 / wide, 1 / high, 1)
    mp.inputs["Location"].default_value = (0.5, 0.5, 0)
    t.links.new(turn[1].outputs[0], mp.inputs[0])
    t.links.new(mp.outputs[0], im.inputs[0])
    front, far = t.nodes.new("ShaderNodeMath"), turn[0].outputs["Y"]      # not on the back as well
    front.operation = "LESS_THAN"
    front.inputs[1].default_value = 0.0
    t.links.new(far, front.inputs[0])
    return im, front


def mixed(t, a, b, share, on_front=None):
    mix = t.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    for slot, v in ((6, a), (7, b)):
        if isinstance(v, tuple):
            mix.inputs[slot].default_value = (*v, 1)
        else:
            t.links.new(v, mix.inputs[slot])
    if on_front:
        both = t.nodes.new("ShaderNodeMath")
        both.operation = "MULTIPLY"
        t.links.new(share, both.inputs[0])
        t.links.new(on_front.outputs[0], both.inputs[1])
        share = both.outputs[0]
    t.links.new(share, mix.inputs[0])
    return mix.outputs[2]


# ---- shapes ------------------------------------------------------------------------
def solid(name, v, f, mat, smooth=True, sharp=40):
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    me.validate()
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    if smooth and sharp:
        e = ob.modifiers.new("edge", "EDGE_SPLIT")
        e.split_angle = math.radians(sharp)
    return ob


def turned(line, mat, n=160):
    """`line`: radius, height; from the bottom up."""
    return solid("turned", [(r * math.cos(TAU * i / n), r * math.sin(TAU * i / n), z) for r, z in line for i in range(n)],
        [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(line) - 1) for i in range(n)], mat)


def curve(points, per=14):
    out = []
    for i in range(len(points) - 1):
        a, b, c, d = (Vector(points[max(0, min(len(points) - 1, i + k))]) for k in (-1, 0, 1, 2))
        for j in range(per):
            t = j / per
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return [tuple(p) for p in out] + [tuple(points[-1])]


def along(points):
    """A smooth function of 0..1 through evenly spaced values."""
    line = curve([(p, 0.0) for p in points], 24)
    def at(t):
        x = min(max(t, 0.0), 1.0) * (len(line) - 1)
        i = min(int(x), len(line) - 2)
        return line[i][0] + (line[i + 1][0] - line[i][0]) * (x - i)
    return at


def blade(turn0, turn, radius, width, z0, z1, mat, thick=0.006, ridge=0.35, veins=0, deep=0.0, lean=0.0, rows=90, cols=28):
    """A strip of metal going up round the axis. By its share of the height: `turn` how far
    round it is, `radius` of its middle, `width` half across. `ridge`: how much its middle
    stands out; `veins` grooves along it, `deep`; `lean`: one edge further out than the other."""
    v = []
    for side in (1, -1):
        for i in range(rows + 1):
            t = i / rows
            r, w, a = radius(t), max(width(t), 0.0004), turn0 + turn(t)
            for j in range(cols + 1):
                u = 2 * j / cols - 1
                q = a + u * w / max(r, w * 0.75, 0.012)
                h = ridge * w * (1 - u * u) + lean * w * u
                if side > 0 and veins:
                    h -= deep * (0.5 - 0.5 * math.cos(math.pi * veins * (u + 1))) * min(1.0, w / 0.012)
                edge = 1 - abs(u) ** 6
                s = r + h + side * thick * 0.5 * (0.25 + 0.75 * edge)
                v.append((s * math.cos(q), s * math.sin(q), z0 + (z1 - z0) * t))
    n, m = cols + 1, (rows + 1) * (cols + 1)
    f = [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(rows) for j in range(cols)]
    f += [(m + i * n + j, m + (i + 1) * n + j, m + (i + 1) * n + j + 1, m + i * n + j + 1) for i in range(rows) for j in range(cols)]
    f += [(i * n + e, (i + 1) * n + e, m + (i + 1) * n + e, m + i * n + e) for i in range(rows) for e in (0, cols)]
    f += [(e * n + j, e * n + j + 1, m + e * n + j + 1, m + e * n + j) for e in (0, rows) for j in range(cols)]
    return solid("blade", v, f, mat, sharp=0)


def rod(points, thick, mat, ends=None):
    cu = bpy.data.curves.new("rod", "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.resolution_u = "3D", thick, 6, 20
    sp = cu.splines.new("NURBS")
    sp.points.add(len(points) - 1)
    for i, (p, at) in enumerate(zip(sp.points, points)):
        p.co = (*at, 1)
        p.radius = ends if ends is not None and i in (0, len(points) - 1) else 1.0
    sp.use_endpoint_u, sp.order_u, cu.use_fill_caps = True, min(4, len(points)), True
    cu.materials.append(mat)
    ob = bpy.data.objects.new("rod", cu)
    scene.collection.objects.link(ob)
    return ob


def sphere(at, r, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=128, ring_count=64, radius=r, location=at)
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(mat)
    return bpy.context.object


def ring(r, z, thick, mat, high=None):
    h = high or thick
    turned([(r + thick * math.cos(TAU * i / 20), z + h * math.sin(TAU * i / 20)) for i in range(21)], mat)


def block(low, high, h, z, mat, bevel=0.004):
    """A square step, narrower at the top; gives back its top."""
    a, b = low / 2, high / 2
    ob = solid("block", [(x * a, y * a, z) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))] + [(x * b, y * b, z + h) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
        [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat, False)
    e = ob.modifiers.new("bevel", "BEVEL")
    e.width, e.segments = bevel, 4
    return z + h


def plate(i, low, high, h, z, wide, tall, metal=(0.98, 0.70, 0.26)):
    """The name of the cup, let into the front of its foot."""
    m, t, p = material("plate", metal, 0.26, 1.0)
    im, front = picture(t, "%s/plate_%d.png" % (MARKS, i), wide, tall)
    t.links.new(mixed(t, metal, (0.030, 0.014, 0.006), im.outputs["Color"]), p.inputs["Base Color"])
    x, y, d = wide / 2, tall / 2, 0.0016
    ob = solid("plate", [(-x, d, -y), (x, d, -y), (x, d, y), (-x, d, y), (-x, -d, -y), (x, -d, -y), (x, -d, y), (-x, -d, y)],
        [(0, 1, 2, 3), (7, 6, 5, 4), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)], m, False)
    ob.location = (0, -(low + high) / 4 - 0.0010, z + h * 0.5)
    ob.rotation_euler.x = -math.atan2((low - high) / 2, h)


def glass_ball(at, r, n):
    """Frosted, the number cut deeper."""
    m, t, p = material("frost", (0.90, 0.95, 0.98), 0.34)
    p.inputs["Transmission Weight"].default_value = 0.55
    p.inputs["IOR"].default_value = 1.45
    p.inputs["Coat Weight"].default_value, p.inputs["Coat Roughness"].default_value = 0.6, 0.08
    im, front = picture(t, "%s/etched_%d.png" % (MARKS, n), r * 1.75, r * 1.75)
    t.links.new(mixed(t, (0.88, 0.93, 0.96), (0.20, 0.26, 0.31), im.outputs["Color"], front), p.inputs["Base Color"])
    ob = sphere(at, r, m)
    ob.rotation_euler = (math.radians(-6), 0, 0)


def pool_ball(at, r, n):
    """The 8 or the 9 as they lie on the table."""
    m, t, p = material("ball", (0.01, 0.01, 0.012), 0.05)
    p.inputs["Coat Weight"].default_value = 1.0
    im, front = picture(t, "%s/ball_%d.png" % (MARKS, n), r * 1.55, r * 1.55)
    base = (0.010, 0.010, 0.012)
    if n == 9:
        co, sep, up, ab = (t.nodes.new("ShaderNode" + k) for k in ("TexCoord", "SeparateXYZ", "Math", "Math"))
        t.links.new(co.outputs["Object"], sep.inputs[0])
        ab.operation, up.operation = "ABSOLUTE", "LESS_THAN"
        t.links.new(sep.outputs["Z"], ab.inputs[0])
        t.links.new(ab.outputs[0], up.inputs[0])
        up.inputs[1].default_value = r * 0.60
        base = mixed(t, base, (0.92, 0.42, 0.012), up.outputs[0])
    t.links.new(mixed(t, base, im.outputs["Color"], im.outputs["Alpha"], front), p.inputs["Base Color"])
    ob = sphere(at, r, m)
    ob.rotation_euler = (math.radians(-8), math.radians(-7), 0)


def leaflet(at, out, up, long, mat):
    """One leaf of a laurel: from `at` along `out`, its face towards `up`."""
    out, up = Vector(out).normalized(), Vector(up).normalized()
    side = out.cross(up).normalized()
    v, rows, cols = [], 14, 8
    for i in range(rows + 1):
        t = i / rows
        w = long * 0.23 * math.sin(math.pi * t ** 0.8) ** 0.8 + 0.0002
        for j in range(cols + 1):
            u = 2 * j / cols - 1
            v.append(tuple(Vector(at) + out * long * t + side * w * u + up * (long * 0.16 * math.sin(math.pi * t) + w * 0.5 * abs(u) - 0.25 * w)))
    f = [(i * (cols + 1) + j, i * (cols + 1) + j + 1, (i + 1) * (cols + 1) + j + 1, (i + 1) * (cols + 1) + j) for i in range(rows) for j in range(cols)]
    ob = solid("leaf", v, f, mat, sharp=0)
    s = ob.modifiers.new("thick", "SOLIDIFY")
    s.thickness = 0.0022


def laurel(e, z, mat, r=0.150, high=0.245):
    """Half a wreath, on the side `e`, in the plane of the front."""
    spots = [(e * (0.030 + r * math.sin(math.pi * q * 0.86) ** 0.9), -0.004, z + high * q) for q in [i / 11 for i in range(12)]]
    rod(spots, 0.0032, mat, 0.5)
    for i in range(1, 12):
        a, b = Vector(spots[i - 1]), Vector(spots[i])
        way = (b - a).normalized()
        flat = Vector((way.z, 0, -way.x))
        for s in (-1, 1):
            leaflet(b, way * 0.80 + flat * s * 0.62 + Vector((0, -0.10, 0)), (0, -1, 0.12), 0.046 - 0.0012 * i, mat)
    leaflet(spots[-1], Vector(spots[-1]) - Vector(spots[-2]), (0, -1, 0.12), 0.036, mat)


# ---- the five ----------------------------------------------------------------------
def club():
    """Bronze: a sheaf of leaves, row over row, and a glass ball in the last of them."""
    z = block(0.150, 0.124, 0.085, 0.0, STONE)
    plate(0, 0.150, 0.124, 0.085, 0.0, 0.098, 0.050, (0.90, 0.52, 0.28))
    ring(0.046, z + 0.004, 0.006, BRONZE)
    shape = along([0.040, 0.033, 0.029, 0.031, 0.040, 0.052])
    high = 0.270
    turned([(shape(i / 30) - 0.002, z + high * i / 30) for i in range(31)], BRONZE)
    rows, n = 8, 8
    for k in range(rows):
        t0 = k / rows * 0.90
        long = 0.066 + 0.010 * k / rows
        for i in range(n):
            r0 = shape
            blade(TAU * (i + 0.5 * (k % 2)) / n + 0.2, lambda t: 0.0, lambda t, t0=t0: shape(t0 + t * long / high) + 0.001 + 0.0085 * t ** 2.2,
                lambda t, t0=t0: 0.0145 * (shape(t0) / 0.034) * math.sin(math.pi * (0.16 + 0.84 * t)) ** 0.75, z + 0.004 + t0 * high, z + 0.004 + t0 * high + long, BRONZE,
                0.0030, 0.42, 1, 0.0026, rows=26, cols=16)
    glass_ball((0, 0, z + high + 0.056), 0.066, 8)


def district():
    """Silver bands wound round a golden core; their ends hold the ball."""
    z = block(0.150, 0.126, 0.095, 0.0, STONE)
    plate(1, 0.150, 0.126, 0.095, 0.0, 0.102, 0.052, (0.90, 0.91, 0.94))
    turned(curve([(0.058, z), (0.057, z + 0.008), (0.044, z + 0.016), (0.036, z + 0.030)]), SILVER)
    high = 0.400
    core = along([0.026, 0.017, 0.013, 0.014, 0.020, 0.030])
    turned([(core(i / 40), z + 0.02 + (high - 0.085) * i / 40) for i in range(41)], GOLD)
    shape = along([0.036, 0.034, 0.031, 0.034, 0.045, 0.062, 0.076])
    for i in range(4):
        blade(TAU * i / 4 + 0.03, lambda t: 3.9 * t ** 0.92, shape, lambda t: (0.0215 + 0.008 * t) * min(1.0, (1.0 - t) * 4.2 + 0.0) ** 0.8 * min(1.0, 0.45 + t * 5.0),
            z + 0.012, z + high, SILVER, 0.0048, 0.26, 0, 0.0, 0.16)
    ring(0.0335, z + high * 0.37, 0.0045, GOLD, 0.0065)
    glass_ball((0, 0, z + high - 0.002), 0.066, 9)


def city():
    """Golden wings, feather by feather, closing round the black 8."""
    z = block(0.166, 0.134, 0.100, 0.0, STONE)
    plate(2, 0.166, 0.134, 0.100, 0.0, 0.110, 0.056)
    turned(curve([(0.060, z), (0.060, z + 0.010), (0.042, z + 0.022), (0.030, z + 0.045), (0.026, z + 0.08)]), GOLD)
    top = z + 0.400
    for i in range(3):
        a = TAU * i / 3 - 2.02                           # open to the front, where the number is
        for k, (far, wide, up, late) in enumerate(((0.000, 0.052, 0.110, 0.0), (0.010, 0.036, 0.062, 0.34), (0.018, 0.024, 0.016, 0.62))):      # one over another
            blade(a - 0.26 * k, lambda t, k=k: 1.75 * t ** 1.15, along([0.022 + far * 0.4, 0.024 + far * 0.6, 0.027 + far * 0.8, 0.042 + far, 0.068 + far, 0.079 + far, 0.070 + far]),
                lambda t, wide=wide: wide * (0.34 + 0.66 * t) * min(1.0, (1.0 - t) * 2.3) ** 0.72 * min(1.0, 0.35 + t * 4.0), z + 0.014 + 0.02 * k, top + up, GOLD if k != 1 else HAMMERED,
                0.0042, 0.30, 4 - k, 0.0030, 0.30, 110, 40)
    ring(0.031, z + 0.075, 0.0055, GOLD, 0.009)
    pool_ball((0, 0, top + 0.004), 0.071, 8)


def national():
    """A sheaf of golden stalks twisted by a strong hand, breaking into flames under the ball."""
    z = block(0.196, 0.178, 0.052, 0.0, STONE)
    z0 = z
    ring_z = z
    block(0.160, 0.160, 0.006, ring_z, GOLD, 0.0015)
    z = block(0.150, 0.124, 0.078, z + 0.006, STONE)
    plate(3, 0.150, 0.124, 0.078, z0 + 0.006, 0.100, 0.050)
    high = 0.440
    shape = along([0.050, 0.040, 0.032, 0.029, 0.033, 0.046, 0.064, 0.078])
    turned([(shape(i / 40 * 0.80) - 0.006, z + high * 0.80 * i / 40) for i in range(41)], HAMMERED)
    for i in range(13):
        tall = (0.985, 0.90, 1.03)[i % 3]
        blade(TAU * i / 13, lambda t: 2.5 * t ** 1.05, lambda t, i=i: shape(t) + (0.0025 if i % 2 else 0.0) + 0.010 * max(0.0, t - 0.86) / 0.14,
            lambda t: 0.0100 * (shape(t) / 0.034) ** 0.85 * min(1.0, (1.0 - t) * 5.0) ** 0.85, z, z + high * tall, GOLD, 0.0060, 0.62, 1, 0.0016, rows=100, cols=16)
    ring(0.0355, z + high * 0.42, 0.0050, SILVER, 0.0075)
    ring(0.0365, z + high * 0.42 - 0.013, 0.0030, GOLD)
    ring(0.0365, z + high * 0.42 + 0.013, 0.0030, GOLD)
    ring(0.054, z + 0.005, 0.0060, GOLD)
    glass_ball((0, 0, z + high + 0.030), 0.076, 9)


def champion():
    """The great one: silver and gold wound against each other, a laurel, a crown, the 9."""
    z = block(0.236, 0.218, 0.050, 0.0, STONE)
    block(0.200, 0.200, 0.007, z, GOLD, 0.0015)
    z = block(0.190, 0.160, 0.086, z + 0.007, STONE)
    plate(4, 0.190, 0.160, 0.086, 0.057, 0.132, 0.058)
    block(0.146, 0.146, 0.006, z, GOLD, 0.0015)
    z += 0.006
    turned(curve([(0.066, z), (0.066, z + 0.010), (0.050, z + 0.018), (0.046, z + 0.030), (0.034, z + 0.044), (0.030, z + 0.062)]), GOLD)
    high = 0.430
    core = along([0.030, 0.023, 0.021, 0.023, 0.031, 0.046, 0.058])
    turned([(core(i / 60), z + 0.05 + (high - 0.05) * i / 60) for i in range(61)], SILVER)
    shape = along([0.038, 0.031, 0.029, 0.031, 0.040, 0.054, 0.064])
    for i in range(5):
        blade(TAU * i / 5, lambda t: 3.1 * t, shape, lambda t: 0.0135 * (0.7 + 0.8 * t) * min(1.0, 0.4 + 6 * t), z + 0.040, z + high, GOLD, 0.0052, 0.40, 1, 0.0018, rows=110, cols=18)
    for e in (-1, 1):
        laurel(e, z + 0.095, GOLD)
    sphere((0, -0.036, z + 0.112), 0.0125, SILVER)
    c = z + high                                         # the crown
    turned(curve([(0.058, c - 0.010), (0.070, c - 0.004), (0.072, c + 0.006), (0.068, c + 0.014)], 8), GOLD)
    ring(0.0705, c + 0.020, 0.0040, SILVER)
    for i in range(9):
        a = TAU * (i + 0.5) / 9 - TAU / 4
        blade(a, lambda t: 0.0, lambda t: 0.0685 + 0.016 * t ** 1.4, lambda t: 0.0235 * (1.0 - t) ** 0.85 + 0.0012, c + 0.012, c + 0.082, GOLD, 0.0036, 0.10, 0, rows=30, cols=16)
        sphere((0.0870 * math.cos(a), 0.0870 * math.sin(a), c + 0.086), 0.0062, SILVER)
        b = a + TAU / 18
        sphere((0.0735 * math.cos(b), 0.0735 * math.sin(b), c + 0.006), 0.0058, SILVER)
    pool_ball((0, 0, c + 0.098), 0.073, 9)


# ---- light and picture ---------------------------------------------------------------
def panel(at, to, w, h, watts, color):
    li = bpy.data.lights.new("p", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", w, h, watts, color
    ob = bpy.data.objects.new("p", li)
    ob.location = at
    ob.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(ob)


def light():
    mid = (0, 0, 0.36)
    panel((-1.5, -1.3, 0.9), mid, 0.45, 1.9, 34, (1.0, 0.96, 0.90))
    panel((1.7, -0.9, 0.8), mid, 0.30, 1.8, 30, (1.0, 0.93, 0.82))
    panel((0.30, -2.6, 1.3), mid, 1.5, 1.0, 34, (1.0, 0.98, 0.95))
    panel((0.0, 0.1, 2.1), mid, 1.3, 0.9, 26, (1.0, 0.97, 0.92))
    panel((-1.1, 1.4, 0.8), mid, 0.35, 1.6, 26, (0.55, 0.86, 1.0))
    panel((1.1, 1.5, 0.8), mid, 0.35, 1.6, 22, (1.0, 0.86, 0.62))
    w = bpy.data.worlds.new("w")                         # a room: bright above, dark at the height of the eye
    scene.world = w
    w.use_nodes = True
    t = w.node_tree
    co, sep, ramp = (t.nodes.new("ShaderNode" + k) for k in ("TexCoord", "SeparateXYZ", "ValToRGB"))
    t.links.new(co.outputs["Generated"], sep.inputs[0])
    t.links.new(sep.outputs["Z"], ramp.inputs[0])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.10, 0.085, 0.075, 1)
    e[1].position, e[1].color = 0.85, (0.62, 0.62, 0.64, 1)
    e.new(0.34).color = (0.30, 0.29, 0.29, 1)
    t.links.new(ramp.outputs[0], t.nodes["Background"].inputs[0])
    t.nodes["Background"].inputs[1].default_value = 0.85


def camera(at, to, lens, far, stop):
    cd = bpy.data.cameras.new("c")
    cd.lens = lens
    cd.dof.use_dof, cd.dof.focus_distance, cd.dof.aperture_fstop = True, far, stop
    cam = bpy.data.objects.new("c", cd)
    cam.location = at
    cam.rotation_euler = (Vector(to) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam


scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "OPTIX"
prefs.get_devices()
for d in prefs.devices:
    d.use = d.type == "OPTIX"
scene.cycles.device = "GPU"
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "Standard"

MAKE = (club, district, city, national, champion)
SCALE = (1.38, 1.16, 1.12, 1.06, 1.0)                    # the small ones not as small as they are
for which in WHICH or ["0", "1", "2", "3", "4", "tile"]:
    for ob in list(scene.collection.objects):
        bpy.data.objects.remove(ob)
    tile = which == "tile"
    i = 4 if tile else int(which)
    MAKE[i]()
    for ob in scene.collection.objects:                  # a little from the side
        ob.matrix_world = Matrix.Scale(SCALE[i], 4) @ Matrix.Rotation(math.radians(-13), 4, "Z") @ ob.matrix_basis
    light()
    if tile:
        cloth, _, _ = material("cloth", (0.012, 0.045, 0.085), 0.95)
        solid("cloth", [(-6, -3, 0), (6, -3, 0), (6, 4, 0), (-6, 4, 0)], [(0, 1, 2, 3)], cloth, False)
        scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.25
        camera((0.42, -2.30, 0.62), (-0.215, 0, 0.375), 58, 2.33, 2.0)      # right of the middle: words stand on the left
        scene.render.resolution_x, scene.render.resolution_y = 1200, 750
    else:
        camera((0.0, -3.05, 0.62), (0, 0, 0.392), 128, 3.0, 11.0)
        scene.render.resolution_x, scene.render.resolution_y = 768, 1152
    scene.render.film_transparent = not tile
    scene.render.image_settings.color_mode = "RGB" if tile else "RGBA"
    scene.cycles.samples = 256 if tile else 160
    scene.render.filepath = "%s/%s.png" % (OUT, which)
    bpy.ops.render.render(write_still=True)
