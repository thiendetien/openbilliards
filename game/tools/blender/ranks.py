# Copyright (c) 2027 Bida Sim fork authors.
#
# ranks.py — the badges of the ten tiers of ranked play (scripts/rank.gd): a ball on a plate of the tier's
# metal, with more round it the higher it is: cues, then blades, then a crown.
#   blender -b -P tools/blender/ranks.py -- <folder> [first last]     → 0.png … 9.png, 512 x 512
import bpy, math, sys
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT, FIRST, LAST = args[0], int(args[1]) if len(args) > 1 else 0, int(args[2]) if len(args) > 2 else 9
# metal (colour, roughness), enamel of the plate, ball, blades on each side, cues, points of the crown
TIERS = [
    ((0.17, 0.165, 0.16), 0.46, (0.020, 0.020, 0.022), (0.10, 0.10, 0.11), 0, False, 0),       # Sắt
    ((0.50, 0.22, 0.095), 0.34, (0.050, 0.018, 0.008), (0.42, 0.13, 0.035), 0, False, 0),      # Đồng
    ((0.72, 0.74, 0.77), 0.22, (0.040, 0.050, 0.065), (0.62, 0.66, 0.72), 0, True, 0),         # Bạc
    ((0.95, 0.62, 0.17), 0.20, (0.090, 0.035, 0.004), (0.90, 0.46, 0.02), 1, True, 0),         # Vàng
    ((0.66, 0.80, 0.80), 0.16, (0.004, 0.075, 0.085), (0.03, 0.42, 0.46), 2, True, 0),         # Bạch kim
    ((0.80, 0.76, 0.56), 0.18, (0.002, 0.070, 0.022), (0.005, 0.36, 0.10), 3, True, 0),        # Lục bảo
    ((0.74, 0.84, 0.96), 0.12, (0.006, 0.040, 0.170), (0.05, 0.26, 0.90), 4, True, 0),         # Kim cương
    ((0.84, 0.72, 0.92), 0.14, (0.055, 0.006, 0.110), (0.30, 0.03, 0.56), 4, True, 3),         # Cao thủ
    ((0.95, 0.66, 0.34), 0.14, (0.130, 0.004, 0.006), (0.66, 0.012, 0.016), 5, True, 5),       # Đại cao thủ
    ((1.00, 0.74, 0.28), 0.10, (0.004, 0.018, 0.090), (0.93, 0.90, 0.80), 6, True, 7),         # Thách đấu
]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
root = scene.collection


def material(name, color, metal, rough, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.04
    return m


def solid(points, z, thick, mat, bevel, at=None):
    """A flat shape in x and y, `thick` deep from `z` upwards, its edges rounded."""
    mesh = bpy.data.meshes.new("solid")
    n = len(points)
    mesh.from_pydata([(x, y, z) for x, y in points] + [(x, y, z + thick) for x, y in points], [],
                     [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)])
    o = bpy.data.objects.new("solid", mesh)
    root.objects.link(o)
    if at is not None:
        o.matrix_world = at
    b = o.modifiers.new("bevel", "BEVEL")
    b.width, b.segments, b.limit_method = bevel, 4, "ANGLE"
    b.angle_limit = math.radians(25)
    mesh.materials.append(mat)
    for p in mesh.polygons:
        p.use_smooth = True
    w = o.modifiers.new("normals", "WEIGHTED_NORMAL")
    w.keep_sharp = True
    return o


def rod(a, b, ra, rb, mat):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=40, radius1=ra, radius2=rb, depth=(b - a).length)
    o = bpy.context.object
    o.matrix_world = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
    for p in o.data.polygons:
        p.use_smooth = len(p.vertices) == 4
    o.data.materials.append(mat)


def shield(s):
    """The plate: flat on top with a peak, drawn in to a point at the foot."""
    half = [(0, 1.06), (0.40, 0.92), (0.86, 0.92), (0.93, 0.30), (0.78, -0.36), (0.42, -0.86), (0, -1.18)]
    return [(x * s, y * s) for x, y in half] + [(-x * s, y * s) for x, y in half[-2:0:-1]]


def build(t):
    color, rough, enamel, ball, blades, cues, crown = TIERS[t]
    metal = material("metal", color, 1.0, rough)
    dark = material("dark", tuple(c * 0.42 for c in color), 1.0, rough + 0.10)
    plate = material("plate", enamel, 0.25, 0.34, 0.35)
    skin = material("ball", ball, 0.0, 0.12, 1.0)
    white = material("white", (0.90, 0.86, 0.76), 0.0, 0.16, 1.0)
    wood = material("wood", (0.60, 0.38, 0.17), 0.0, 0.28, 1.0)

    solid(shield(1.0), 0.0, 0.20, metal, 0.085)
    solid(shield(0.845), 0.19, 0.035, dark, 0.012)
    solid(shield(0.79), 0.20, 0.05, plate, 0.02)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=0.47, location=(0, -0.02, 0.36))
    o = bpy.context.object
    bpy.ops.object.shade_smooth()
    o.data.materials.append(skin)
    o.data.materials.append(white)
    face = Vector((-0.10, 0.12, 1.0)).normalized()
    for p in o.data.polygons:          # (the white round a number is painted on)
        p.material_index = 0
    spot = white.copy()
    b = skin.node_tree
    geo, dot = b.nodes.new("ShaderNodeTexCoord"), b.nodes.new("ShaderNodeVectorMath")
    norm, ramp, mix = b.nodes.new("ShaderNodeVectorMath"), b.nodes.new("ShaderNodeMapRange"), b.nodes.new("ShaderNodeMix")
    norm.operation, dot.operation, mix.data_type = "NORMALIZE", "DOT_PRODUCT", "RGBA"
    dot.inputs[1].default_value = face
    ramp.inputs["From Min"].default_value, ramp.inputs["From Max"].default_value = 0.893, 0.897
    b.links.new(geo.outputs["Object"], norm.inputs[0])
    b.links.new(norm.outputs[0], dot.inputs[0])
    b.links.new(dot.outputs["Value"], ramp.inputs["Value"])
    b.links.new(ramp.outputs[0], mix.inputs["Factor"])
    mix.inputs[6].default_value = (*ball, 1)
    mix.inputs[7].default_value = (0.90, 0.86, 0.76, 1) if t != 9 else (0.90, 0.50, 0.05, 1)
    b.links.new(mix.outputs[2], b.nodes["Principled BSDF"].inputs["Base Color"])
    bpy.data.materials.remove(spot)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.505, minor_radius=0.040, major_segments=96, minor_segments=20, location=(0, -0.02, 0.27))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(metal)

    if cues:
        for s in (-1, 1):
            low, high = Vector((-1.18 * s, -1.20, -0.13 - 0.05 * s)), Vector((1.18 * s, 1.26, -0.13 - 0.05 * s))
            at = lambda u: low.lerp(high, u)
            rod(at(0.0), at(0.40), 0.066, 0.052, dark)
            rod(at(0.40), at(0.44), 0.058, 0.056, metal)
            rod(at(0.44), at(0.955), 0.050, 0.034, wood)
            rod(at(0.955), at(0.985), 0.035, 0.034, white)
            rod(at(0.985), at(1.0), 0.034, 0.030, plate)
            rod(at(-0.02), at(0.012), 0.072, 0.072, metal)

    for s in (-1, 1):                  # like feathers, from the middle of each side upwards
        for i in range(blades):
            long = 0.98 - 0.085 * i
            turn = math.radians(38 - 21 * i)
            leaf = [(0, -0.10), (0.34 * long, -0.155), (0.76 * long, -0.085), (long, 0.09), (0.66 * long, 0.085), (0.28 * long, 0.085), (0, 0.07)]
            m = Matrix.Translation((s * (0.66 - 0.035 * i), 0.20 - 0.185 * i, -0.02 - 0.045 * i)) @ Matrix.Rotation(s * turn, 4, "Z") @ Matrix.Rotation(-s * 0.16, 4, "Y")
            pts = [(s * x, y) for x, y in leaf]
            solid(pts if s > 0 else pts[::-1], 0.0, 0.085, metal if i % 2 == 0 else dark, 0.026, m)

    for i in range(crown):
        u = (i - (crown - 1) / 2) / max(1, (crown - 1) / 2)
        high = 0.46 - 0.14 * abs(u)
        wide = 0.62 / crown + 0.02
        m = Matrix.Translation((0.50 * u, 0.93 - 0.05 * u * u, -0.06)) @ Matrix.Rotation(-0.38 * u, 4, "Z")
        solid([(-wide, 0), (wide, 0), (0, high)], 0.0, 0.14, metal, 0.018, m)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.058, location=m @ Vector((0, high + 0.02, 0.07)))
        bpy.ops.object.shade_smooth()
        bpy.context.object.data.materials.append(skin if t == 9 else plate)


def light(at, size, power, color=(1, 1, 1)):
    d = bpy.data.lights.new("l", "AREA")
    d.size, d.energy, d.color = size, power, color
    o = bpy.data.objects.new("l", d)
    root.objects.link(o)
    o.matrix_world = Matrix.Translation(at) @ (Vector(at) * 1.0).to_track_quat("Z", "Y").to_matrix().to_4x4()


cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
root.objects.link(cam)
cam.data.type, cam.data.ortho_scale = "ORTHO", 3.16
cam.location = (0, 0.06, 8)
scene.camera = cam
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
n = world.node_tree
# what the metal shows: brighter towards the front and above, darker below
co, mix, ramp = n.nodes.new("ShaderNodeTexCoord"), n.nodes.new("ShaderNodeVectorMath"), n.nodes.new("ShaderNodeValToRGB")
mix.operation = "DOT_PRODUCT"
mix.inputs[1].default_value = Vector((-0.30, 0.62, 0.72)).normalized()
n.links.new(co.outputs["Generated"], mix.inputs[0])
n.links.new(mix.outputs["Value"], ramp.inputs[0])
n.links.new(ramp.outputs[0], n.nodes["Background"].inputs[0])
e = ramp.color_ramp.elements
e[0].position, e[0].color = 0.0, (0.02, 0.022, 0.028, 1)
e[1].position, e[1].color = 1.0, (1.5, 1.5, 1.5, 1)
for at, v in ((0.45, 0.10), (0.68, 0.40), (0.80, 0.30), (0.92, 1.05)):
    x = e.new(at)
    x.color = (v, v, v * 1.04, 1)

scene.render.engine = "CYCLES"
p = bpy.context.preferences.addons["cycles"].preferences
for kind in ("OPTIX", "CUDA"):
    try:
        p.compute_device_type = kind
        p.get_devices()
        for d in p.devices:
            d.use = d.type == kind
        scene.cycles.device = "GPU"
        break
    except TypeError:
        pass
scene.cycles.samples = 160
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = 512
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = 0.25
for t in range(FIRST, LAST + 1):
    for o in list(root.objects):
        if o.type in ("MESH", "LIGHT"):
            bpy.data.objects.remove(o)
    build(t)
    light((-3.2, 4.2, 5.0), 2.2, 420)
    light((4.6, 0.6, 3.0), 1.6, 130, (0.80, 0.88, 1.0))
    light((0.0, -4.6, 2.2), 2.6, 70, (1.0, 0.86, 0.70))
    scene.render.filepath = "%s/%d.png" % (OUT, t)
    bpy.ops.render.render(write_still=True)
