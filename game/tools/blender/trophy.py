# Copyright (c) 2026 Bida Sim fork authors.
#
# trophy.py — the cup on the "Giải đấu" tile of the menu: turned, two handles, a black plinth.
#   blender -b --python tools/blender/trophy.py -- out.png      (then to assets/menu/cup.webp)
import math
import sys

import bpy
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
TAU = math.tau


def metal(name, color, rough, metallic=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    return m


GOLD, SATIN = metal("gold", (0.95, 0.62, 0.20), 0.10), metal("satin", (0.90, 0.60, 0.24), 0.34)
BLACK = metal("black", (0.012, 0.013, 0.014), 0.12, 0.0)
CLOTH = metal("cloth", (0.012, 0.045, 0.085), 0.95, 0.0)


def turned(name, line, mat, n=160):
    """`line`: radius, height; from the bottom up."""
    me = bpy.data.meshes.new(name)
    v = [(r * math.cos(TAU * i / n), r * math.sin(TAU * i / n), z) for r, z in line for i in range(n)]
    f = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(line) - 1) for i in range(n)]
    me.from_pydata(v, [], f)
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(mat)
    scene.collection.objects.link(ob)
    e = ob.modifiers.new("edge", "EDGE_SPLIT")
    e.split_angle = math.radians(38)
    return ob


def smooth(points, per=14):
    out = []
    for i in range(len(points) - 1):
        a, b, c, d = (Vector(points[max(0, min(len(points) - 1, i + k))]) for k in (-1, 0, 1, 2))
        for j in range(per):
            t = j / per
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return [tuple(p) for p in out] + [tuple(points[-1])]


turned("plinth", [(0, 0), (0.150, 0), (0.150, 0.012), (0.144, 0.018), (0.132, 0.022), (0.128, 0.100), (0.136, 0.106), (0.136, 0.116), (0, 0.116)], BLACK)
turned("band", [(0.1335, 0.045), (0.1335, 0.082)], SATIN)
turned("foot", smooth([(0.108, 0.116), (0.106, 0.130), (0.070, 0.150), (0.034, 0.180), (0.022, 0.215)]), GOLD)
turned("knop", smooth([(0.022, 0.213), (0.040, 0.226), (0.046, 0.240), (0.040, 0.254), (0.022, 0.266)], 20), SATIN)
turned("bowl", smooth([(0.022, 0.264), (0.032, 0.282), (0.082, 0.318), (0.122, 0.384), (0.134, 0.460), (0.130, 0.520), (0.141, 0.560), (0.150, 0.572)])
    + smooth([(0.146, 0.576), (0.132, 0.560), (0.120, 0.515), (0.122, 0.455), (0.100, 0.380), (0.0, 0.320)]), GOLD)
turned("ring", smooth([(0.1335, 0.488), (0.1385, 0.494), (0.1385, 0.502), (0.1335, 0.508)], 6), SATIN)

for e in (-1, 1):                                     # the handles
    cu = bpy.data.curves.new("handle", "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.resolution_u = "3D", 0.0085, 8, 24
    pts = [(0.118, 0.372), (0.176, 0.366), (0.222, 0.420), (0.226, 0.500), (0.192, 0.548), (0.158, 0.530), (0.134, 0.512)]
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for p, (x, z) in zip(sp.points, pts):
        p.co = (e * x, 0, z, 1)
    sp.use_endpoint_u, sp.order_u = True, 4
    cu.materials.append(GOLD)
    scene.collection.objects.link(bpy.data.objects.new("handle", cu))

me = bpy.data.meshes.new("cloth")
me.from_pydata([(-6, -3, 0), (6, -3, 0), (6, 4, 0), (-6, 4, 0)], [], [(0, 1, 2, 3)])
me.materials.append(CLOTH)
scene.collection.objects.link(bpy.data.objects.new("cloth", me))


def panel(at, to, w, h, watts, color):
    li = bpy.data.lights.new("p", "AREA")
    li.shape, li.size, li.size_y, li.energy, li.color = "RECTANGLE", w, h, watts, color
    ob = bpy.data.objects.new("p", li)
    ob.location = at
    ob.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(ob)


mid = (0, 0, 0.36)
panel((-1.3, -0.9, 1.1), mid, 0.35, 1.6, 26, (1.0, 0.95, 0.88))
panel((1.5, -0.4, 0.7), mid, 0.25, 1.5, 20, (1.0, 0.90, 0.74))
panel((0.2, 0.2, 1.9), mid, 1.2, 0.5, 18, (1.0, 0.96, 0.90))
panel((-0.9, 1.3, 0.8), mid, 0.3, 1.4, 14, (0.40, 0.85, 1.0))
panel((0.9, 1.4, 0.9), mid, 0.3, 1.2, 14, (1.0, 0.85, 0.6))
w = bpy.data.worlds.new("w")
scene.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.050, 0.046, 0.044, 1)

cd = bpy.data.cameras.new("c")
cd.lens = 58
cd.dof.use_dof, cd.dof.focus_distance, cd.dof.aperture_fstop = True, 1.90, 2.0
cam = bpy.data.objects.new("c", cd)
cam.location = (0.42, -1.86, 0.52)
cam.rotation_euler = (Vector((-0.170, 0, 0.300)) - cam.location).to_track_quat("-Z", "Y").to_euler()   # the cup right of the middle: words stand on the left
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "OPTIX"
prefs.get_devices()
for d in prefs.devices:
    d.use = d.type == "OPTIX"
scene.cycles.device = "GPU"
scene.cycles.samples = 256
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1200, 750
scene.render.filepath = sys.argv[-1]
bpy.ops.render.render(write_still=True)
