# Copyright (c) 2026 Bida Sim fork authors.
#
# hanoi_scenes.py — the three pictures behind the prints of the Hanoi arena, each a small
# scene of its own: balls in red light, the tower in the lake, red silk. hanoi_art.py puts
# the words on them.
#   python tools/blender/ball_skins.py <folder>           (first: the paint of the balls)
#   blender -b --python tools/blender/hanoi_scenes.py -- <folder> [balls|tower|silk ...]
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

TAU = math.tau
args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(args[0])
random.seed(3)


def start(w, h, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    p = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA"):
        try:
            p.compute_device_type = kind
            p.get_devices()
            if any(d.type == kind for d in p.devices):
                for d in p.devices:
                    d.use = d.type == kind
                s.cycles.device = "GPU"
                break
        except TypeError:
            pass
    s.cycles.samples, s.cycles.use_denoising = samples, True
    s.render.resolution_x, s.render.resolution_y = w, h
    s.view_settings.view_transform = "AgX"
    s.view_settings.look = "AgX - Punchy"
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    return s


def surface(name, color, rough=0.5, metal=0.0, emit=None, coat=0.0, picture=None, bump=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    if picture:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = picture
        nt.links.new(t.outputs[0], b.inputs["Base Color"])
    if bump:                                   # scale, strength, stretch along x
        c, k = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeMapping")
        k.inputs["Scale"].default_value = (bump[2], 1, 1)
        n, q = nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeBump")
        n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = bump[0], 5
        q.inputs["Strength"].default_value = bump[1]
        nt.links.new(c.outputs["Object"], k.inputs[0])
        nt.links.new(k.outputs[0], n.inputs["Vector"])
        nt.links.new(n.outputs[0], q.inputs["Height"])
        nt.links.new(q.outputs[0], b.inputs["Normal"])
    return m


def mesh(name, verts, faces, mat, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def box(at, size, mat):
    x, y, z = (s / 2 for s in size)
    v = [Vector(at) + Vector((i * x, j * y, k * z)) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
    return mesh("box", v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], mat)


def area(at, to, size, watts, color):
    li = bpy.data.lights.new("a", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", size[0], size[1], watts, color
    ob = bpy.data.objects.new("a", li)
    ob.location = at
    ob.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(ob)


def camera(at, to, lens, focus=None, stop=2.0):
    c = bpy.data.cameras.new("c")
    c.lens = lens
    if focus:
        c.dof.use_dof, c.dof.focus_distance, c.dof.aperture_fstop = True, (Vector(focus) - Vector(at)).length, stop
    ob = bpy.data.objects.new("c", c)
    ob.location = at
    ob.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.scene.camera = ob


def shoot(s, name):
    s.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


# ---- balls ---------------------------------------------------------------------
def ball_paint(n):
    return bpy.data.images.load(os.path.join(OUT, "ball_%d.png" % n))       # ball_skins.py


def balls():
    s = start(2048, 928, 256)
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.20, 0.004, 0.010, 1)
    s.world.node_tree.nodes["Background"].inputs[1].default_value = 0.35
    cloth = surface("cloth", (0.36, 0.006, 0.014), 0.9, bump=(900, 0.12, 1))
    mesh("bed", [(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [(0, 1, 2, 3)], cloth)
    cam = Vector((0.0, -5.0, 1.15))
    where = {9: (2.02, 0.0), 8: (0.82, 0.55), 1: (3.35, -0.55), 3: (3.5, 1.7), 2: (1.65, 2.6), 5: (4.9, 3.4), 7: (0.55, 5.4), 4: (3.0, 6.0)}
    for n, (x, y) in where.items():
        bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=0.5, location=(x, y, 0.5))
        ob = bpy.context.object
        bpy.ops.object.shade_smooth()
        ob.data.materials.append(surface("ball%d" % n, (1, 1, 1), 0.06, coat=0.6, picture=ball_paint(n)))
        side = Matrix.Rotation(math.atan2(cam.y - y, cam.x - x) + (0.0 if n in (9, 8, 1) else random.uniform(-0.5, 0.5)), 4, "Z")
        # the picture's u = 0.25 lies on -y of a uv sphere
        ob.matrix_world = Matrix.Translation((x, y, 0.5)) @ side @ Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Rotation(-0.10 if n == 9 else 0.22 * math.sin(n * 2.3), 4, "Y") @ Matrix.Rotation(-0.16, 4, "X")
    area((-1.5, -2.0, 5.0), (2.0, 0.6, 0.3), (2.6, 1.0), 620, (1.0, 0.93, 0.84))
    area((6.5, 3.0, 2.6), (2.0, 0.3, 0.5), (0.6, 3.0), 700, (1.0, 0.42, 0.10))        # gold along the edges
    area((-3.5, 5.5, 2.2), (2.0, 0.5, 0.5), (0.8, 3.0), 460, (1.0, 0.10, 0.16))
    area((0, 8.5, 3.0), (0, 9.0, 0.0), (14, 2.0), 500, (1.0, 0.05, 0.08))
    camera(cam, (0.0, 1.0, 0.62), 33, (1.6, -0.35, 0.6), 0.20)
    shoot(s, "balls")


# ---- the tower in the lake -------------------------------------------------------
def pierced(at, turn, w, h, holes, thick, mat):
    """A wall with arched openings: (middle, half width, height) each."""
    cu = bpy.data.curves.new("wall", "CURVE")
    cu.dimensions, cu.fill_mode, cu.extrude = "2D", "BOTH", thick / 2
    paths = [[(-w / 2, 0), (w / 2, 0), (w / 2, h), (-w / 2, h)]]
    for c, r, t in holes:
        paths.append([(c - r, h * 0.10), (c + r, h * 0.10)] + [(c + r * math.cos(a), h * 0.10 + t - r * 0.9 + r * 0.9 * math.sin(a)) for a in np.linspace(0, math.pi, 17)])
    for p in paths:
        sp = cu.splines.new("POLY")
        sp.points.add(len(p) - 1)
        for q, (x, y) in zip(sp.points, p):
            q.co = (x, y, 0, 1)
        sp.use_cyclic_u = True
    cu.materials.append(mat)
    ob = bpy.data.objects.new("wall", cu)
    ob.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
    bpy.context.scene.collection.objects.link(ob)


def roof(z, a, c, a1, c1, high, mat):
    """Flaring eaves, their corners turned up."""
    v, f, n, m = [], [], 32, 7
    for j in range(m + 1):
        t = j / m
        k = (1 - t) ** 2.2
        for i in range(n):
            q = i / n * 4
            side, u = int(q), (q - int(q)) * 2 - 1
            x, y = [(u, -1), (1, u), (-u, 1), (-1, -u)][side]
            v.append((x * (a1 + (a - a1) * k), y * (c1 + (c - c1) * k), z + high * t + 0.16 * abs(u) ** 5 * k))
    for j in range(m):
        for i in range(n):
            f.append((j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i))
    ob = mesh("roof", v, f, mat, False)
    ob.modifiers.new("t", "SOLIDIFY").thickness = 0.05


def tower():
    s = start(2048, 928, 256)
    nt = s.world.node_tree                         # dusk: red low down, wine red above
    c, x, r = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ"), nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(c.outputs["Generated"], x.inputs[0])
    nt.links.new(x.outputs["Z"], r.inputs[0])
    e = r.color_ramp.elements
    e[0].position, e[0].color = 0.0, (1.0, 0.20, 0.045, 1)
    e[1].position, e[1].color = 0.62, (0.050, 0.002, 0.010, 1)
    for at, col in ((0.07, (0.80, 0.060, 0.040, 1)), (0.24, (0.30, 0.009, 0.024, 1))):
        e.new(at).color = col
    nt.links.new(r.outputs[0], nt.nodes["Background"].inputs[0])
    nt.nodes["Background"].inputs[1].default_value = 1.0
    stone = surface("stone", (0.24, 0.17, 0.13), 0.9, bump=(5, 0.5, 1))
    tile = surface("tile", (0.10, 0.045, 0.035), 0.7, bump=(9, 0.6, 1))
    leaf = surface("leaf", (0.030, 0.026, 0.012), 0.9, bump=(4, 1.0, 1))
    water = surface("water", (0.030, 0.004, 0.006), 0.05, bump=(1.3, 0.10, 0.35))
    mesh("lake", [(-90, -30, 0), (90, -30, 0), (90, 140, 0), (-90, 140, 0)], [(0, 1, 2, 3)], water)
    z = 0.55
    box((0, 0, 0.30), (7.4, 6.2, 0.6), stone)
    for (w, d, h, front, side, hr, ht) in ((5.2, 4.2, 2.35, 3, 2, 0.46, 1.65), (4.0, 3.1, 1.75, 3, 2, 0.34, 1.20), (2.7, 2.2, 1.45, 1, 1, 0.32, 0.95)):
        for t, long, off, n in ((0, w, d / 2, front), (math.pi, w, d / 2, front), (math.pi / 2, d, w / 2, side), (-math.pi / 2, d, w / 2, side)):
            at = Matrix.Rotation(t, 3, "Z") @ Vector((0, -off, z))
            pierced(at, t, long, h, [((i - (n - 1) / 2) * long / n * 0.92, hr, ht) for i in range(n)], 0.24, stone)
        li = bpy.data.lights.new("in", "POINT")
        li.energy, li.color, li.shadow_soft_size = 1500 * w / 5.2, (1.0, 0.52, 0.16), 0.25
        ob = bpy.data.objects.new("in", li)
        ob.location = (0, 0, z + h * 0.45)
        s.collection.objects.link(ob)
        box((0, 0, z + h + 0.02), (w + 0.30, d + 0.30, 0.14), stone)
        roof(z + h + 0.06, w / 2 + 0.52, d / 2 + 0.52, w / 2 - 0.45, d / 2 - 0.40, 0.55, tile)
        z += h + 0.52
    box((0, 0, z + 0.45), (1.25, 1.05, 1.0), stone)
    roof(z + 0.92, 1.05, 0.95, 0.10, 0.08, 0.95, tile)
    mesh("tip", [(-0.09, -0.09, z + 1.8), (0.09, -0.09, z + 1.8), (0.09, 0.09, z + 1.8), (-0.09, 0.09, z + 1.8), (0, 0, z + 2.7)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], tile)
    for i in range(46):                              # the island: bushes round its foot
        a = random.uniform(0, TAU)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=random.uniform(0.35, 0.85), location=(math.cos(a) * random.uniform(4.2, 6.4), math.sin(a) * random.uniform(3.4, 4.6), 0.18))
        bush(bpy.context.object, leaf)
    for i in range(80):                              # trees on the far shore
        x = -70 + i * 1.8
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=5, radius=random.uniform(2.0, 4.6), location=(x + random.uniform(-1, 1), 95 + random.uniform(-4, 4), 0.8))
        bush(bpy.context.object, leaf)
    area((-9, -16, 9), (0, 0, 4.5), (4, 4), 5200, (1.0, 0.44, 0.20))
    area((9, 5, 10), (0, 0, 5), (2, 6), 4200, (1.0, 0.10, 0.12))
    camera((10.4, -27.0, 2.6), (10.4, 0, 4.75), 34)
    shoot(s, "tower")


def bush(ob, mat):
    t = bpy.data.textures.get("b") or bpy.data.textures.new("b", "CLOUDS")
    t.noise_scale, t.noise_depth = 0.32, 4
    m = ob.modifiers.new("d", "DISPLACE")
    m.texture, m.strength, m.texture_coords = t, 0.9, "GLOBAL"
    ob.data.materials.append(mat)


# ---- silk ------------------------------------------------------------------------
def silk():
    s = start(4096, 928, 160)
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.25, 0.006, 0.016, 1)
    s.world.node_tree.nodes["Background"].inputs[1].default_value = 0.3
    n, m = 1100, 260
    x, y = np.meshgrid(np.linspace(-9, 9, n), np.linspace(-2.1, 2.1, m))
    q = x * 0.86 + y * 0.72 + 0.35 * np.sin(x * 0.55 + y * 0.9)
    z = 0.30 * np.sin(q * 1.25 + 0.7 * np.sin(y * 1.1 + x * 0.25)) + 0.13 * np.sin(q * 2.9 + 1.3 * np.sin(x * 0.4 - y)) + 0.05 * np.sin(q * 6.1 + y * 1.7)
    z = np.where(z > 0, z, z * 0.75)
    v = np.stack([x, z * -1, y], -1).reshape(-1, 3)
    f = [(j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i) for j in range(m - 1) for i in range(n - 1)]
    mat = surface("silk", (0.62, 0.012, 0.045), 0.36)
    mat.node_tree.nodes["Principled BSDF"].inputs["Sheen Weight"].default_value = 0.35
    mesh("silk", v, f, mat, True)
    area((-9, -4.5, 4.0), (-2, 0, 0), (1.2, 5), 760, (1.0, 0.62, 0.56))
    area((9, -4.5, 4.0), (2, 0, 0), (1.2, 5), 760, (1.0, 0.50, 0.46))
    area((0, -6, 5.0), (0, 0, 0.2), (3, 1.5), 420, (1.0, 0.80, 0.74))
    camera((0, -12.0, 0), (0, 0, 0), 28.5)
    shoot(s, "silk")


os.makedirs(OUT, exist_ok=True)
for name in args[1:] or ["balls", "tower", "silk"]:
    {"balls": balls, "tower": tower, "silk": silk}[name]()
