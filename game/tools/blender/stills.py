# Copyright (c) 2026 Bida Sim fork authors.
#
# stills.py — the photo studio of the menu: the game's own table, balls and cues in a dim room,
# rendered with Cycles. Everything one sees in the menu that is not words comes from here.
# <work> holds the table and the paint of the balls:
#   godot --headless --path . --script res://tools/table_light.gd -- out <work> arch
#   godot --path . --script res://tools/ball_paint.gd -- <work>
#   blender -b --python tools/blender/stills.py -- <work> <out> [still ...]      (no still: all; "drill" stands for all that begin so)
# <out> is assets/; it gets menu/, seats/, drills/ and still/. Prints where the balls are in the
# pictures of the games (game_menu.gd: BALLS).
import math
import os
import random
import sys

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
WORK, OUT, *WHICH = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(OUT)                   # (Blender takes the root of the disk for the working folder)
sys.argv = sys.argv[:1]
sys.path.insert(0, HERE)
import hall_kit
from hall_kit import MAT, TAU, Build, scene

CUES = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "cues"))
BED = 0.72                       # the cloth is at 0, the floor this far down
R = 0.028575
FOOT = 0.635
GREEN = (0.004, 0.088, 0.048)
WARM, COOL = (1.0, 0.86, 0.68), (0.50, 0.72, 1.0)
K = float(os.environ.get("STILL_K", "1"))     # of the samples and the size, for a quick look
V = lambda x, y, z=0.0: Vector((x, y, z))
_made = {}


# ---- what things are made of -----------------------------------------------------
def surface(name, color, rough=0.5, metal=0.0, coat=0.0, picture=None, grain=None, bump=None, emit=0.0):
    """grain: scale x, y, z and how much lighter and darker; bump: scale x, y, z, strength."""
    key = (name, color, rough, metal, coat, picture, grain, bump, emit)
    if key in _made:
        return _made[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.06
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    if picture:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(picture, check_existing=True)
        nt.links.new(t.outputs[0], b.inputs["Base Color"])

    def noise(scale, detail):
        c, k, n = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeMapping"), nt.nodes.new("ShaderNodeTexNoise")
        k.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        nt.links.new(c.outputs["Object"], k.inputs[0])
        nt.links.new(k.outputs[0], n.inputs["Vector"])
        return n.outputs[0]
    if grain:
        x = nt.nodes.new("ShaderNodeMix")
        x.data_type = "RGBA"
        x.inputs[6].default_value = (*[c * (1 - grain[3]) for c in color], 1)
        x.inputs[7].default_value = (*[min(c * (1 + grain[3]), 1) for c in color], 1)
        nt.links.new(noise(grain[:3], 6), x.inputs[0])
        nt.links.new(x.outputs[2], b.inputs["Base Color"])
    if bump:
        q = nt.nodes.new("ShaderNodeBump")
        q.inputs["Strength"].default_value, q.inputs["Distance"].default_value = bump[3], 0.0004
        nt.links.new(noise(bump[:3], 3), q.inputs["Height"])
        nt.links.new(q.outputs[0], b.inputs["Normal"])
    _made[key] = m
    return m


def cloth(color):
    return surface("cloth", color, 0.95, grain=(420, 420, 420, 0.16), bump=(1500, 900, 900, 0.35))


WALNUT = lambda: surface("walnut", (0.155, 0.055, 0.021), 0.28, coat=0.55, grain=(16, 1.3, 16, 0.55))
BLACK = lambda: surface("black", (0.016, 0.017, 0.019), 0.28, coat=0.35)
BRASS = lambda: surface("brass", (0.90, 0.60, 0.26), 0.24, 1.0)
CHROME = lambda: surface("chrome", (0.62, 0.64, 0.67), 0.24, 1.0)
DARK = lambda: surface("dark", (0.008, 0.008, 0.009), 0.55)


# ---- things ------------------------------------------------------------------------
def link(name, me):
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    return o


def solid(name, v, f, mat, smooth=True, uv=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in v], [], f)
    me.materials.append(mat)
    me.polygons.foreach_set("use_smooth", [smooth] * len(f))
    if uv:
        lay = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            for k, i in zip(p.loop_indices, p.vertices):
                lay.data[k].uv = uv[i]
    return link(name, me)


def block(at, size, mat, turn=0.0, round_=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=(0, 0, turn))
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(mat)
    if round_:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments = round_, 5
        bpy.ops.object.shade_smooth()
    return o


def turned(line, mat, at=(0, 0, 0), n=96):
    """A shape off the lathe: (radius, height) from below."""
    v, f = [], []
    for r, z in line:
        v += [(math.cos(TAU * i / n) * r, math.sin(TAU * i / n) * r, z) for i in range(n)]
    for k in range(len(line) - 1):
        f += [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for i in range(n)]
    o = solid("turned", v, f, mat)
    o.location = at
    o.data.set_sharp_from_angle(angle=math.radians(40))
    return o


def read(name, kind):
    v = np.fromfile(os.path.join(WORK, "%s_%s.bin" % (name, kind)), dtype=np.float32).reshape(-1, 3)
    return np.stack([v[:, 0], -v[:, 2], v[:, 1]], -1)


def table(felt=GREEN, rich=True):
    """The game's table; `rich`: walnut and brass, else black and chrome. Its parts."""
    wood, metal, out = (WALNUT(), BRASS(), []) if rich else (BLACK(), CHROME(), [])
    for name, mat in {"cloth": cloth(felt), "lip": cloth(felt), "cushions": cloth(felt), "walls": DARK(), "BS_Black": wood, "BS_Chrome": metal,
                      "BS_Collar": DARK(), "BS_Pocket": DARK(), "BS_Diamond": surface("pearl", (0.85, 0.83, 0.76), 0.3)}.items():
        if name not in bpy.data.meshes:
            v, n = read(name, "v"), read(name, "n")
            f = np.arange(len(v)).reshape(-1, 3)
            g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
            back = (g * n[f].sum(1)).sum(1) < 0
            f[back] = f[back][:, ::-1]
            me = bpy.data.meshes.new(name)
            me.from_pydata(v.tolist(), [], f.tolist())
            me.polygons.foreach_set("use_smooth", [True] * len(f))
            me.normals_split_custom_set_from_vertices(n.tolist())
            me.materials.append(mat)
            me.use_fake_user = True
        bpy.data.meshes[name].materials[0] = mat
        out.append(link(name, bpy.data.meshes[name]))
    return out


def ball(n, x, y, size=1.0, to=None, tilt=0.0, z=0.0):
    """Its number towards `to` (the camera)."""
    r = R * size
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=r, location=(x, y, z + r))
    o = bpy.context.object
    bpy.ops.object.shade_smooth()
    o.data.materials.append(surface("ball%d" % n, (1, 1, 1), 0.045, coat=0.4, picture=os.path.join(WORK, "ball_%d.png" % n)))
    d = ((to if to is not None else V(x, y - 3, 1.5)) - o.location).normalized()
    across = d.cross(V(0, 0, 1)).normalized() * -1        # u = 0.25 of the paint is on -y
    o.matrix_world = Matrix.Translation(o.location) @ (Matrix((across * -1, d * -1, across.cross(d))).transposed() @ Matrix.Rotation(math.pi + (tilt or 0.45 if n == 0 else tilt), 3, "Y") @ Matrix.Rotation(0.55 if n == 0 else 0.0, 3, "Z")).to_4x4()
    return o


def rack(game, to, size=1.0, foot=FOOT, grow=0.0):
    """The balls as they are racked, the first towards -y. Their places."""
    random.seed(4)
    rows, ids = {"nine": ((1, 2, 3, 2, 1), [1, 2, 3, 4, 9, 5, 6, 7, 8]), "ten": ((1, 2, 3, 4), [1, 2, 3, 4, 10, 5, 6, 7, 8, 9]),
                 "eight": ((1, 2, 3, 4, 5), [1, 9, 2, 10, 8, 3, 11, 4, 12, 5, 6, 13, 7, 14, 15])}[game]
    d, k, out = R * 2.004 * size, 0, []
    for i, c in enumerate(rows):
        for j in range(c):
            p = V((j - (c - 1) / 2) * d, foot + grow + i * d * 0.866)
            ball(ids[k], p.x, p.y, size, to, random.uniform(-0.3, 0.3))
            out.append(p + V(0, 0, R * size))
            k += 1
    return out


def cue(tip, way, rise=0.04, skin="lotus", shaft="maple"):
    """A playing cue, the middle of its tip at `tip`, its butt towards `way` (an angle) and up by `rise`."""
    # from, to along it; radius at both; what it is
    parts = [(0.0, 0.0105, 0.0060, 0.0064, surface("tip", (0.030, 0.085, 0.20), 0.9)), (0.0105, 0.036, 0.0064, 0.0065, surface("ferrule", (0.84, 0.80, 0.70), 0.3, coat=0.3)),
             (0.036, 0.738, 0.0065, 0.0106, "shaft_" + shaft), (0.738, 0.750, 0.0107, 0.0107, BRASS()), (0.750, 1.06, 0.0107, 0.0130, "fore_" + skin),
             (1.06, 1.066, 0.0131, 0.0131, BRASS()), (1.066, 1.35, 0.0129, 0.0146, surface("linen", (0.035, 0.035, 0.038), 0.75, bump=(200, 200, 1400, 0.8))),
             (1.35, 1.356, 0.0147, 0.0147, BRASS()), (1.356, 1.455, 0.0146, 0.0150, "sleeve_" + skin), (1.455, 1.487, 0.0150, 0.0146, surface("rubber", (0.012, 0.012, 0.012), 0.7))]
    n, all_ = 48, []
    for a, b, r0, r1, mat in parts:
        if isinstance(mat, str):
            mat = surface(mat, (1, 1, 1), 0.22, coat=0.7, picture=os.path.join(CUES, mat + ".webp"))
        v, f, uv = [], [], []
        steps = 24 if b - a > 0.05 else 1
        for k in range(steps + 1):
            t = k / steps
            r = r0 + (r1 - r0) * t
            v += [(math.cos(TAU * i / n) * r, math.sin(TAU * i / n) * r, a + (b - a) * t) for i in range(n + 1)]
            uv += [(i / n, 1 - t) for i in range(n + 1)]
        for k in range(steps):
            f += [(k * (n + 1) + i, k * (n + 1) + i + 1, (k + 1) * (n + 1) + i + 1, (k + 1) * (n + 1) + i) for i in range(n)]
        for k in (0, steps):
            f.append(tuple(range(k * (n + 1), k * (n + 1) + n))[:: -1 if k == 0 else 1])
        all_.append(solid("cue", v, f, mat, uv=uv))
    d = V(math.cos(way) * math.cos(rise), math.sin(way) * math.cos(rise), math.sin(rise))
    turn = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    for o in all_:
        o.matrix_world = Matrix.Translation(tip) @ turn
    return all_


def chalk(at, turn=0.0, size=0.023, used=True):
    block(V(*at) + V(0, 0, size / 2), (size, size, size), surface("label", (0.012, 0.055, 0.14), 0.6), turn, 0.0012)
    block(V(*at) + V(0, 0, size + 0.0004), (size * 0.93, size * 0.93, 0.0016), surface("chalk", (0.035, 0.19, 0.42), 0.97, grain=(300, 300, 300, 0.35), bump=(500, 500, 500, 1.0)), turn, 0.0007)
    if used:
        solid("dip", [(math.cos(TAU * i / 32) * size * 0.27 + at[0], math.sin(TAU * i / 32) * size * 0.27 + at[1], at[2] + size + 0.0016) for i in range(32)], [tuple(range(32))], surface("dip", (0.018, 0.10, 0.25), 1.0))


def coin(at, lean=(0.0, 0.0), turn=0.0, r=0.019, thick=0.0034):
    """Brass, a milled edge, a rim, and the diamond of a rail on it."""
    n, v, f = 120, [], []
    line = [(0.0, 0.3), (0.80, 0.3), (0.84, 0.5), (0.97, 0.5), (1.0, 0.44), (1.0, -0.44), (0.97, -0.5), (0.84, -0.5), (0.80, -0.3), (0.0, -0.3)]
    for q, z in line:
        for i in range(n):
            k = q * (1 - (0.012 if i % 2 and q == 1.0 else 0))
            v.append((math.cos(TAU * i / n) * k * r, math.sin(TAU * i / n) * k * r, z * thick))
    for k in range(len(line) - 1):
        f += [(k * n + i, (k + 1) * n + i, (k + 1) * n + (i + 1) % n, k * n + (i + 1) % n) for i in range(n)]
    gold = surface("gold", (0.95, 0.60, 0.16), 0.22, 1.0)
    a = solid("coin", v, f, gold)
    a.data.set_sharp_from_angle(angle=math.radians(30))
    h = 0.5 * thick
    b = solid("mark", [(0, r * 0.52, 0.3 * thick), (r * 0.30, 0, 0.3 * thick), (0, -r * 0.52, 0.3 * thick), (-r * 0.30, 0, 0.3 * thick), (0, 0, h * 1.5)], [(1, 0, 4), (2, 1, 4), (3, 2, 4), (0, 3, 4)], surface("bronze", (0.20, 0.085, 0.015), 0.5, 0.7), False)
    for o in (a, b):
        o.matrix_world = Matrix.Translation(V(*at) + V(0, 0, thick / 2)) @ Matrix.Rotation(lean[0], 4, "X") @ Matrix.Rotation(lean[1], 4, "Y") @ Matrix.Rotation(turn, 4, "Z")


def pile(x, y, n, z=0.0, seed=1):
    random.seed(seed)
    for i in range(n):
        coin((x + random.uniform(-0.0012, 0.0012), y + random.uniform(-0.0012, 0.0012), z + i * 0.0034), turn=random.uniform(0, 6))


def chairs(at=-1.52, apart=0.80, leather=(0.035, 0.110, 0.145), metal=None):
    """Two of the Emerald's armchairs behind the table."""
    src = open(os.path.join(HERE, "emerald.py"), encoding="utf8").read()
    there = {"V": V, "TAU": TAU, "math": math, "Matrix": Matrix, "Vector": Vector}
    exec(src[src.index("def armchair"):src.index("def side_table")], there)
    MAT["leather"], MAT["seam"], MAT["brass"] = surface("leather", leather, 0.42, coat=0.15, bump=(160, 160, 160, 0.3)), surface("seam", (0.02, 0.012, 0.008), 0.6), metal or CHROME()
    b = Build("chairs")
    for s in (-1, 1):
        there["armchair"](b, at, s * apart, -s * 0.16)
    b.done().location.z = -BED


# ---- light, room, camera ---------------------------------------------------------------
def light(kind, at, to, watts, color=WARM, **more):
    li = bpy.data.lights.new("l", kind)
    li.energy, li.color = watts, color
    for k, x in more.items():
        setattr(li, k, x)
    o = link("l", li)
    o.location = at
    o.rotation_euler = (V(*to) - V(*at)).to_track_quat("-Z", "Y").to_euler()
    return o


def lamp(x=0.0, y=0.0, power=1.0, seen=True, z=1.05, gleam=True):
    """The bar of light over a table."""
    if seen:
        block((x, y, z + 0.035), (0.34, 2.1, 0.06), surface("hood", (0.012, 0.013, 0.015), 0.35, coat=0.3), 0, 0.012)
        block((x, y, z + 0.002), (0.27, 2.0, 0.004), surface("glow%.2f" % power, WARM, 0.5, emit=5.0 * power))
    light("AREA", (x, y, z - 0.01), (x, y, 0), 30 * power, shape="RECTANGLE", size=0.28, size_y=2.0, spread=math.radians(130)).visible_glossy = gleam


def room(others=True, felt=GREEN, rich=True):
    """A floor, a far wall and, out of focus, other tables under their lamps."""
    block((0, 0, -BED - 0.05), (40, 40, 0.1), surface("carpet", (0.030, 0.040, 0.052), 0.9, grain=(6, 6, 6, 0.3)))
    for at, size in (((0, 8.0, 1.0), (30, 0.1, 5)), ((-8.0, 0, 1.0), (0.1, 30, 5)), ((8.0, 0, 1.0), (0.1, 30, 5)), ((0, -8.0, 1.0), (30, 0.1, 5))):
        block(at, size, surface("wall", (0.022, 0.034, 0.046), 0.8))
    if others:
        for x, y in ((-3.3, 4.6), (0.3, 5.0), (3.7, 4.4)):
            for o in table(felt, rich):
                o.location = (x, y, 0)
            lamp(x, y, 0.35, False)


def world(k=0.03, color=(0.35, 0.5, 0.65)):
    w = scene.world or bpy.data.worlds.new("w")
    scene.world = w
    w.use_nodes = True
    b = w.node_tree.nodes.get("Background")
    b.inputs[0].default_value, b.inputs[1].default_value = (*color, 1), k


def camera(at, to, fov, focus=None, stop=4.0):
    """`fov`: from top to bottom, in degrees."""
    c = bpy.data.cameras.new("c")
    c.sensor_fit, c.sensor_height, c.angle = "VERTICAL", 24, math.radians(fov)
    c.clip_start = 0.005
    if focus is not None:
        c.dof.use_dof, c.dof.focus_distance, c.dof.aperture_fstop = True, (V(*focus) - V(*at)).length, stop
    o = link("c", c)
    o.location = at
    o.rotation_euler = (V(*to) - V(*at)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = o
    return o


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    world()
    scene.render.film_transparent = False


def shoot(name, w, h, samples=256, quality=90, alpha=False):
    r = scene.render
    r.resolution_x, r.resolution_y = int(w * K), int(h * K)
    scene.cycles.samples, scene.cycles.use_denoising = int(samples * K), True
    scene.view_settings.view_transform, scene.view_settings.look = "Khronos PBR Neutral", "None"
    # the cloth a deep green, not a pale one, where a lamp stands right over it
    scene.view_settings.gamma = 0.80 if name.startswith(("menu/", "seats/")) and name != "menu/ground" else 1.0
    r.film_transparent = alpha
    r.image_settings.file_format, r.image_settings.quality, r.image_settings.color_mode = "WEBP", quality, "RGBA" if alpha else "RGB"
    r.filepath = os.path.join(OUT, name + ".webp")
    bpy.ops.render.render(write_still=True)


def told(name, places):
    """Where the balls are in the picture, in shares of it."""
    bpy.context.view_layer.update()
    p = [world_to_camera_view(scene, scene.camera, q + V(*d) * R) for q in places for d in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1))]
    x, y = [c.x for c in p], [1 - c.y for c in p]
    print('BALLS "%s": Rect2(%.2f, %.2f, %.2f, %.2f),' % (name, min(x), min(y), max(x) - min(x), max(y) - min(y)))


# ---- the pictures -----------------------------------------------------------------------
STILLS = {}


def still(f):
    STILLS[f.__name__] = f
    return f


def usual(others=True, power=1.0, felt=GREEN):
    table(felt)
    room(others, felt)
    lamp(power=power, seen=False)
    light("AREA", (-3.0, -3.0, 2.2), (0, 0, 0), 30, COOL, size=2.0)


@still
def versus():
    usual()
    at = V(0.36, -1.22, 0.26)
    rack("nine", at)
    ball(0, 0, -0.635, to=at)
    cue((0.0, -0.635 - R - 0.022, R), -math.pi / 2 - 0.02, 0.055, "lotus")
    camera(at, (-0.05, -0.10, 0.03), 40, (0, -0.60, 0.03), 9)
    shoot("menu/versus", 1440, 900)


@still
def hotseat():
    usual()
    at = V(0.0, -0.62, 0.42)
    rack("nine", at, foot=0.42)
    for e, skin in ((-1, "royal"), (1, "lotus")):
        cue((e * 0.075, 0.16, 0.0066), -math.pi / 2 + e * 0.16, 0.0045, skin)
    camera(at, (0, 0.34, 0.0), 42, (0, 0.30, 0.02), 9)
    shoot("menu/hotseat", 960, 600)


@still
def free():
    usual()
    at = V(0.42, -0.72, 0.24)
    for n, (x, y) in {2: (0.02, 0.02), 5: (0.26, 0.20), 3: (-0.16, 0.26), 7: (0.38, -0.10), 1: (-0.10, -0.16), 6: (0.10, 0.46)}.items():
        ball(n, x, y, to=at, tilt=(n * 37 % 50 - 25) / 60)
    ball(0, 0.17, -0.34, to=at)
    camera(at, (0.06, 0.02, 0.01), 40, (0.14, -0.20, 0.03), 7)
    shoot("menu/free", 960, 600)


def alone(n, e):
    usual()
    at = V(e * 0.10, -0.34, 0.095)
    ball(n, 0, 0, to=at + V(0, 0, 0.02), tilt=-0.2 * e)
    ball(0, -e * 0.17, 0.17, to=at)
    camera(at, (-e * 0.045, 0.05, 0.030), 34, (0, -0.02, R), 5.6)


@still
def solo():
    alone(9, 1)
    shoot("menu/solo", 960, 600)


@still
def solo_ten():
    alone(10, -1)
    shoot("menu/solo_ten", 960, 600)


def game(name):
    usual()
    at = V(0.25, 0.27, 0.225)
    p = rack(name, at)
    camera(at, (0.0, FOOT + {"nine": 0.08, "ten": 0.065, "eight": 0.09}[name], 0.012), {"nine": 31, "ten": 31, "eight": 35}[name], (0.02, FOOT + 0.02, 0.03), 9)
    told(name, p)
    shoot("menu/" + name, 960, 600)


@still
def nine():
    game("nine")


@still
def ten():
    game("ten")


@still
def eight():
    game("eight")


@still
def den():
    usual()
    at = V(0.05, -0.42, 0.20)
    for n, x, y in ((3, -0.068, 0.0), (6, 0.068, 0.0), (9, 0.0, 0.05)):
        ball(n, x, y, to=at, tilt=-x * 2)
    camera(at, (0, 0.03, 0.022), 32, (0, 0, R), 8)
    told("den", [V(x, y, R) for x, y in ((-0.068, 0.0), (0.068, 0.0), (0.0, 0.05))])
    shoot("menu/den", 960, 600)


@still
def online():
    """Many tables, chairs at each: somewhere there is somebody."""
    block((0, 0, -BED - 0.05), (60, 60, 0.1), surface("carpet", (0.030, 0.040, 0.052), 0.9, grain=(6, 6, 6, 0.3)))
    for i in range(4):
        for j in range(5):
            x, y = -4.6 * i + 0.4, (j - 2) * 3.9 + (i % 2) * 1.2
            lit = (i * 5 + j * 3) % 4 != 1
            for o in table():
                o.location = (x, y, 0)
            if lit:
                lamp(x, y, 0.95, seen=False)
                light("SPOT", (x - 0.9, y, 3.4), (x - 1.5, y, -0.3), 260, WARM, spot_size=math.radians(66), spot_blend=1, shadow_soft_size=0.3)
    chairs(-1.1, 0.80)
    light("AREA", (4, -5, 4), (0, 0, 0), 60, COOL, size=3)
    at = V(5.6, -1.3, 3.5)
    world(0.10)
    camera(at, (-0.9, 0.35, -0.35), 31)
    shoot("menu/online", 1200, 750)


# ---- the tables of the hall one plays strangers in: lobby_hall.gd ------------------------
SEAT = V(7.6, 0, 5.9)


def seat(where, what, state):
    club, lit = where == "club", state != "off"
    table(GREEN, club)
    chairs(leather=(0.16, 0.050, 0.017) if club else (0.035, 0.110, 0.145), metal=BRASS() if club else CHROME())
    block((0, 0, -BED - 0.05), (40, 40, 0.1), surface("rug", (0.15, 0.085, 0.060) if club else (0.060, 0.098, 0.125), 0.9, grain=(7, 7, 7, 0.3)))
    big = 3.7
    if state == "wait" and what == "den":
        for n, x, y in ((3, 0.19, 0.22), (6, 0.19, 0.62), (9, -0.15, 0.42)):
            ball(n, x, y, 6.0, SEAT)
    elif state == "wait":
        big = 3.15 if what == "eight" else 3.7
        rack(what, SEAT, big, FOOT, {"nine": -0.37, "ten": -0.27, "eight": -0.31}[what])
    elif state == "play":
        for n, x, y in {"nine": [(9, 0.25, 0.60), (5, -0.15, 0.15), (7, 0.38, -0.30), (6, -0.18, 1.0), (8, -0.05, -0.95)],
                        "ten": [(10, -0.05, 0.50), (6, 0.35, 0.15), (7, -0.12, -0.02), (9, 0.30, 0.90), (8, -0.15, 1.02)],
                        "eight": [(8, 0.05, 0.30), (3, -0.10, 0.70), (12, 0.35, 0.80), (14, -0.05, -0.20), (6, 0.40, -0.45), (10, 0.10, 1.05)],
                        "den": [(6, 0.30, 0.10), (9, -0.08, 0.60)]}[what]:
            ball(n, x, y, 5.0 if what == "den" else big, SEAT, 0.1)
    if lit:
        ball(0, 0.10 if state == "play" else 0.0, -0.62, big, SEAT)
    k, c = (1.0, WARM) if lit else (0.24, (0.80, 0.90, 1.0))
    light("AREA", (0, 0, 1.5), (0, 0, 0), 38 * k, c, shape="RECTANGLE", size=0.5, size_y=2.0, spread=math.radians(125))
    light("SPOT", (-0.9, 0, 4.2), (-1.5, 0, -0.3), 620 * k, c, spot_size=math.radians(74), spot_blend=1, shadow_soft_size=0.3)
    light("SPOT", (1.5, 0, 4.6), (0.4, 0, -0.6), 420 * k, c, spot_size=math.radians(86), spot_blend=1, shadow_soft_size=0.4)
    light("AREA", (4, -5, 4), (0, 0, 0), 22 if lit else 16, (0.55, 0.75, 1.0), size=3)
    world(0.035)
    camera(SEAT, (-0.34, 0, -0.20), 13.7)
    shoot("seats/%s_%s" % (where, what if state == "off" else what + "_" + state), 640, 380, 160)


for _w in ("plain", "club"):
    STILLS["seat_%s_empty" % _w] = lambda w=_w: seat(w, "empty", "off")
    for _g in ("nine", "ten", "eight", "den"):
        for _s in ("wait", "play"):
            STILLS["seat_%s_%s_%s" % (_w, _g, _s)] = lambda w=_w, g=_g, s=_s: seat(w, g, s)


# ---- the drills: practice.gd -----------------------------------------------------------
def path(points, color, wide=0.014):
    """A line on the cloth, as on a coach's drawing."""
    m = surface("path", color, 0.9, emit=0.5)
    for a, b in zip(points, points[1:]):
        n = max(1, round((b - a).length / 0.055))
        for i in range(n):
            p = a.lerp(b, (i + 0.5) / n)
            block((p.x, p.y, 0.0012), ((b - a).length / n * 0.55, wide, 0.0012), m, math.atan2((b - a).y, (b - a).x))


def hoop(at, r):
    n, m = 72, surface("hoop", (1.0, 0.60, 0.06), 0.9, emit=0.9)
    v = [(at.x + math.cos(TAU * i / n) * q, at.y + math.sin(TAU * i / n) * q, 0.0015) for q in (r, r - 0.016) for i in range(n)]
    solid("hoop", v, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m, False)


def drill(name):
    table()
    room(False)
    lamp(seen=False, power=1.25, gleam=False)
    light("AREA", (0.6, 2.6, 2.4), (0, 0.4, 0), 14, WARM, size=0.7)
    light("AREA", (4, -2, 2.5), (0, 0, 0), 26, COOL, size=2.0).visible_glossy = False
    big, corner, way = 2.3, V(0.66, 1.295), V(0.454, 0.891)
    at, to, fov = V(2.05, -0.55, 1.75), V(0.06, 0.44, -0.03), 30
    blue = (0.10, 0.52, 0.85)
    if name in ("straight", "stop", "follow", "draw"):
        b = corner - way * {"straight": 0.75, "follow": 0.80}.get(name, 0.65)
        ghost = b - way * R * 2 * big
        c = ghost - way * {"straight": 0.75, "stop": 0.55, "draw": 0.50, "follow": 0.55}[name]
        path([b, corner], (0.9, 0.88, 0.80))
        path([c, ghost], blue)
        ball(1, b.x, b.y, big, at)
        ball(0, c.x, c.y, big, at)
        if name == "stop":
            hoop(ghost, 0.10 * 1.2)
        if name == "follow":
            hoop(ghost + way * 0.34, 0.15)
        if name == "draw":
            hoop(ghost - way * 0.24, 0.15)
    if name == "cut":
        b = V(0, 0.6)
        line = (corner - b).normalized()
        for s in (1, -1):
            li = V(line.x * s, line.y)
            g = b - li * R * 2 * big
            a = math.radians(35) * s
            c = g - V(li.x * math.cos(a) - li.y * math.sin(a), li.x * math.sin(a) + li.y * math.cos(a)) * 0.75
            path([b, V(corner.x * s, corner.y)], (0.9, 0.88, 0.80))
            path([c, g], blue)
            if s == 1:
                ball(0, c.x, c.y, big, at)
        ball(1, 0, 0.6, big, at)
    if name == "row":
        for i in range(9):
            ball(i + 1, 0, -0.52 + i * 0.20, 2.0, at, (i * 37 % 50 - 25) / 70)
        ball(0, 0.36, -0.30, big, at)
    if name == "ell":
        for i, p in enumerate(((-0.3, -0.1), (-0.3, 0.15), (-0.3, 0.4), (-0.3, 0.65), (-0.05, 0.65), (0.2, 0.65), (0.42, 0.65))):
            ball(i + 1, *p, big, at, (i * 37 % 50 - 25) / 70)
        ball(0, 0.10, 0.12, big, at)
    if name == "ghost":                        # the other player: a ball of glass
        rack("nine", at, 1.7, FOOT, -0.16)
        ball(0, 0.02, -0.34, big, at)
        g = ball(0, 0.34, -0.14, big * 1.25, at)
        m = bpy.data.materials.new("glass")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value, b.inputs["Transmission Weight"].default_value = (0.55, 0.85, 1.0, 1), 1.0
        b.inputs["Roughness"].default_value, b.inputs["IOR"].default_value = 0.03, 1.3
        b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = (0.25, 0.6, 1.0, 1), 0.10
        g.data.materials[0] = m
    camera(at, to, fov)
    shoot("drills/" + name, 720, 450, 200)


for _d in ("straight", "stop", "follow", "draw", "cut", "row", "ell", "ghost"):
    STILLS["drill_" + _d] = lambda d=_d: drill(d)


# ---- what lies beside the words of a page: game_menu.gd _inner -------------------------------
def counter(wood=None):
    """A bar top in the dark."""
    block((0, 0, -0.03), (6, 6, 0.06), wood or surface("bar", (0.060, 0.024, 0.011), 0.30, coat=0.6, grain=(1.6, 15, 15, 0.5)), 0, 0.004)
    world(0.03)
    light("AREA", (-0.55, 0.45, 0.75), (0, 0, 0), 17, WARM, size=0.45)
    light("AREA", (0.9, 0.5, 0.45), (0, 0, 0.03), 7.0, COOL, size=0.35)
    light("AREA", (0.1, -0.9, 0.9), (0, 0, 0), 7.0, WARM, size=0.6)


TALL = (820, 1000)


@still
def page_stats():
    """A cup's worth of balls, and the coins they brought in."""
    counter()
    at = V(0.10, -0.62, 0.30)
    for n, x, y in ((1, -0.07, -0.04), (3, 0.0, 0.0), (5, 0.07, 0.03), (2, -0.036, 0.06), (6, 0.035, 0.085)):
        ball(n, x, y, to=at, tilt=(n * 37 % 50 - 25) / 80)
    for n, x, y, z in ((4, -0.030, 0.012, 0.044), (7, 0.034, 0.040, 0.044), (9, 0.002, 0.030, 0.088)):
        ball(n, x, y, to=at, z=z)
    pile(0.115, -0.055, 9, seed=2)
    pile(0.160, -0.025, 5, seed=3)
    coin((0.085, -0.105, 0), turn=0.4)
    camera(at, (0.03, 0.0, 0.062), 27, (0.0, -0.01, 0.06), 9)
    shoot("still/stats", *TALL)


@still
def page_settings():
    """The tools of a player: chalk, a cue, a glove's place."""
    counter()
    at = V(0.06, -0.52, 0.27)
    chalk((-0.045, 0.0, 0), 0.35, 0.030)
    chalk((0.012, 0.055, 0), -0.5, 0.030, False)
    chalk((-0.016, 0.018, 0.0316), 0.1, 0.030)
    cue((-0.085, -0.075, 0.0068), 0.42, 0.005, "royal")
    ball(8, 0.085, 0.085, to=at)
    camera(at, (0.015, 0.012, 0.022), 27, (-0.03, 0.0, 0.03), 8)
    shoot("still/settings", *TALL)


@still
def page_account():
    """One's own cue in its case, and the card that goes with it."""
    counter(surface("velvet", (0.030, 0.012, 0.014), 0.9))
    at = V(0.05, -0.60, 0.42)
    block((0, 0.02, 0.014), (0.30, 0.92, 0.028), surface("case", (0.018, 0.020, 0.024), 0.45, coat=0.2, bump=(260, 260, 260, 0.6)), -0.42, 0.012)
    block((0, 0.02, 0.029), (0.262, 0.882, 0.003), surface("plush", (0.13, 0.010, 0.018), 0.95, grain=(300, 300, 300, 0.3)), -0.42, 0.001)
    d = V(math.sin(0.42), math.cos(0.42))
    s = V(d.y, -d.x)
    for k, skin in ((-0.055, "lotus"), (0.055, "lotus")):
        p = V(0, 0.02, 0.044) + s * k - d * (0.52 if k < 0 else 1.18)
        cue(p, math.atan2(d.y, d.x), 0.0, skin)
    camera(at, (0.0, 0.0, 0.03), 31, (0, -0.02, 0.05), 9)
    shoot("still/account", *TALL)


@still
def page_goals():
    """Coins, more and more of them."""
    counter()
    at = V(0.02, -0.50, 0.25)
    for i, n in enumerate((4, 9, 15)):
        pile(-0.070 + i * 0.058, 0.01 + i * 0.012, n, seed=i + 5)
    coin((-0.055, -0.055, 0), turn=0.3)
    coin((-0.005, -0.060, 0), turn=1.1)
    coin((0.062, -0.040, 0.0146), (1.30, 0.0), 0.0)
    ball(9, 0.096, 0.065, to=at)
    camera(at, (0.012, 0.0, 0.026), 27, (0.0, -0.01, 0.03), 9)
    shoot("still/goals", *TALL)


@still
def page_about():
    """The rules of the house: a book, glasses' worth of light, the 8."""
    counter()
    at = V(0.05, -0.58, 0.34)
    for i, (c, t, w) in enumerate((((0.020, 0.050, 0.075), 0.12, 0.0), ((0.13, 0.012, 0.018), -0.10, 0.004), ((0.012, 0.055, 0.035), 0.20, 0.0))):
        z = 0.016 + i * 0.034
        block((w, 0.03, z), (0.150, 0.205, 0.030), surface("cover%d" % i, c, 0.5, bump=(300, 300, 300, 0.4)), t, 0.003)
        block((w + 0.003, 0.03, z), (0.148, 0.199, 0.023), surface("paper", (0.70, 0.64, 0.50), 0.9, grain=(3, 3, 900, 0.2)), t)
    ball(8, 0.0, 0.03, to=at, z=0.101)
    chalk((0.115, -0.055, 0), 0.5, 0.030)
    camera(at, (0.01, 0.01, 0.060), 27, (0, -0.02, 0.08), 9)
    shoot("still/about", *TALL)


@still
def page_wait():
    """A table laid for two, one chair still empty: the page of a room that waits."""
    table(GREEN, True)
    chairs(leather=(0.16, 0.050, 0.017), metal=BRASS())
    block((0, 0, -BED - 0.05), (40, 40, 0.1), surface("rug", (0.15, 0.085, 0.060), 0.9, grain=(7, 7, 7, 0.3)))
    at = V(3.3, -1.6, 1.75)
    rack("nine", at)
    ball(0, 0, -0.635, to=at)
    cue((0.30, -0.50, 0.0066), -1.9 + math.pi, 0.0045, "lotus")
    lamp(seen=False)
    light("SPOT", (-0.9, 0, 3.6), (-1.5, 0, -0.3), 420, WARM, spot_size=math.radians(70), spot_blend=1, shadow_soft_size=0.3)
    light("AREA", (3, -4, 3), (0, 0, 0), 22, COOL, size=2.5)
    camera(at, (-0.30, 0.0, -0.16), 38)
    shoot("still/wait", 1440, 900)


@still
def page_win():
    """Behind what one has won: the 9 on a heap of coins."""
    counter()
    at = V(0.0, -0.52, 0.20)
    random.seed(8)
    for i in range(46):
        a, q = random.uniform(0, TAU), random.uniform(0.0, 0.17) ** 1.0
        coin((math.cos(a) * q * 1.25, math.sin(a) * q * 0.7 + 0.02, max(0.0, 0.016 - q * 0.10) + random.uniform(0, 0.003)), (random.uniform(-0.3, 0.3) * (1 - q * 4), random.uniform(-0.25, 0.25) * (1 - q * 4)), random.uniform(0, 6))
    ball(9, 0, 0.015, to=at, z=0.016)
    camera(at, (0, 0.01, 0.040), 22, (0, -0.01, 0.045), 9)
    shoot("still/win", 1120, 560)


@still
def coin_one():
    """The coin beside every price, on nothing."""
    world(0.35, (0.9, 0.85, 0.75))
    coin((0, 0, 0), turn=0.0, r=0.5, thick=0.10)
    light("AREA", (-1.2, 1.2, 2.2), (0, 0, 0), 120, (1, 1, 1), size=1.2)
    light("AREA", (1.6, -1.0, 1.8), (0, 0, 0), 40, WARM, size=0.8)
    camera((0, -0.35, 4.0), (0, 0, 0.05), 15.2)
    shoot("still/coin", 128, 128, 128, 92, True)


@still
def ground():
    """Behind every page: a panelled wall in the dark, a lamp somewhere above."""
    wall, n = surface("panel", (0.030, 0.050, 0.066), 0.55, grain=(1, 1, 1, 0.2)), 9
    block((0, 0.1, 0), (14, 0.1, 9), wall)
    for i in range(-n, n + 1):
        for z, h in ((1.15, 2.4), (-1.55, 2.4)):
            block((i * 1.05, 0.045, z), (0.93, 0.05, h), surface("frame", (0.034, 0.056, 0.074), 0.42, coat=0.2), 0, 0.022)
            block((i * 1.05, 0.020, z), (0.77, 0.04, h - 0.16), surface("field", (0.024, 0.042, 0.057), 0.5, coat=0.1), 0, 0.016)
    block((0, 0.0, -0.20), (14, 0.09, 0.07), surface("strip", (0.10, 0.075, 0.045), 0.35, 0.6), 0, 0.012)
    for x in (-2.1, 2.1):
        light("SPOT", (x, -0.62, 2.6), (x, 0.1, -0.4), 105, (0.62, 0.82, 1.0), spot_size=math.radians(70), spot_blend=1, shadow_soft_size=0.15)
    light("AREA", (0, -5, 1), (0, 0, 0), 62, COOL, size=5)
    world(0.10)
    camera((0, -6.5, 0.15), (0, 0, 0.15), 34)
    shoot("menu/ground", 1600, 1200, 200, 82)


chosen = [n for n in STILLS if not WHICH or any(n == w or n.startswith(w + "_") for w in WHICH)]
for name in chosen:
    clear()
    STILLS[name]()
