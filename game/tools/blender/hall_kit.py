# Copyright (c) 2026 Bida Sim fork authors.
#
# hall_kit.py — what the baked halls (studio.py, theatre.py, hanoi.py, emerald.py, club.py) are made with: an empty scene
# for Cycles, plain materials, a collector of boxes and tubes, spots, an armchair, and the
# bakes. Metres; z up, the long side of the table along y, the floor at 0.
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

TAU = math.tau
MAT = {}                           # name: material; each hall fills it
WHITE_UV = (0.02, 0.05)            # a white spot of the atlas, for what is not printed
HALF_RANGE = 2.0                   # vertex light is stored as sqrt(light / this)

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


def art_material(name, glow, picture):
    """The printed atlas; a screen shines by itself, a banner only a little."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(picture, check_existing=True)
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


def tip_up(b, at, r, first, cloth="seat"):
    """An empty tip-up chair: x away from the table. `first` of its row: with both standards."""
    # the back: leaning, its upper corners rounded off
    shape = [(-0.235, 0.36), (0.235, 0.36), (0.240, 0.76), (0.205, 0.835), (0.13, 0.862), (-0.13, 0.862), (-0.205, 0.835), (-0.240, 0.76)]
    lean = lambda z: 0.52 + (z - 0.36) * 0.20
    front = [at(lean(z), -y, z) for y, z in shape]
    rear = [at(lean(z) + 0.055, -y, z) for y, z in shape]
    b.face(front, cloth)
    b.face(rear[::-1], "shell")
    for a in range(1, 8):
        c = (a + 1) % 8
        b.face([front[c], front[a], rear[a], rear[c]], cloth)
    # the pan, folded up against it
    low, high = [(0.40, 0.30), (0.445, 0.665)], [(0.485, 0.29), (0.510, 0.66)]
    (x0, z0), (x1, z1) = low
    (x2, z2), (x3, z3) = high
    y = 0.225
    b.face([at(x0, y, z0), at(x0, -y, z0), at(x1, -y, z1), at(x1, y, z1)][::-1], "shell")
    b.face([at(x1, y, z1), at(x1, -y, z1), at(x3, -y, z3), at(x3, y, z3)][::-1], cloth)
    for e in (-1, 1):
        q = [at(x0, e * y, z0), at(x1, e * y, z1), at(x3, e * y, z3), at(x2, e * y, z2)]
        b.face(q if e < 0 else q[::-1], cloth)
    # the standard between two chairs, with its arm
    for e in (-1, 1) if first else (1,):
        b.box(at(0.50, e * 0.28, 0.29), (0.10, 0.030, 0.56), "shell", r, "-z")
        b.box(at(0.43, e * 0.28, 0.585), (0.27, 0.050, 0.035), "shell", r)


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


def look(path, at, to, lens):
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


def develop():
    """How the picture is developed; film.res does the same in the game."""
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.8


def film(folder, away):
    """lut.png: a cube of light, log2 from -12 to 5, developed. seen.npy: the hall from its
    middle, six faces of light as in hall_mirrors.gd; `away`: the table, and lamps that hang low."""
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
    for ob in away:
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
        to, up = Vector(to), Vector(up)
        cam.matrix_world = Matrix.Translation((0, 0, 1.30)) @ Matrix((to.cross(up), up, -to)).transposed().to_4x4()
        scene.render.filepath = os.path.join(folder, "face.exr")
        bpy.ops.render.render(write_still=True)
        f = bpy.data.images.load(scene.render.filepath, check_existing=False)
        px = np.empty(256 * 256 * 4, np.float32)
        f.pixels.foreach_get(px)
        faces.append(px.reshape(256, 256, 4)[::-1, ::-1, :3])
        bpy.data.images.remove(f)
    np.save(os.path.join(folder, "seen.npy"), np.stack(faces))


# ---- baking ---------------------------------------------------------------------
def only(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def bake_picture(ob, size, samples, folder):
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
    np.save(os.path.join(os.environ.get("BAKE_TMP", folder), ob.name + ".npy"), px.reshape(size, size, 4)[::-1, :, :3].astype(np.float16))
    for m in ob.data.materials:
        m.node_tree.nodes.remove(m.node_tree.nodes.active)


def even(me, v, names):
    """Takes the grain out of the light on large printed sheets: each corner takes the mean of
    those next to it, a few times over."""
    ids, near, own = {}, [], {}
    for p in me.polygons:
        if me.materials[p.material_index].name not in names:
            continue
        side = tuple(round(c * 4) for c in p.normal)
        mine = []
        for i in p.loop_indices:
            key = (tuple(round(c * 500) for c in me.vertices[me.loops[i].vertex_index].co), side)
            mine.append(own.setdefault(i, ids.setdefault(key, len(ids))))
        near += [(a, b) for a in mine for b in mine if a != b]
    if not ids:
        return
    loops, node = np.array(list(own)), np.array(list(own.values()))
    a, b = np.array(near).T
    mean = lambda to, x: np.stack([np.bincount(to, x[:, c], len(ids)) for c in range(3)], -1) / np.maximum(np.bincount(to, minlength=len(ids)), 1)[:, None]
    light = mean(node, v[loops, :3])
    for _ in range(5):
        light = 0.4 * light + 0.6 * mean(a, light[b])
    v[loops, :3] = light[node]


def bake_corners(ob, samples, paint, glow, shine, smooth=()):
    """Light alone at every corner of every face, then times the paint. `glow`: printed
    things that also shine a little; `shine`: what simply shines, in this light; `smooth`: see even()."""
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
    even(me, v, smooth)
    uv = me.uv_layers[0].data
    for p in me.polygons:
        name = me.materials[p.material_index].name
        for i in p.loop_indices:
            if name in glow:
                v[i, :3] = v[i, :3] + glow[name]
            elif name in shine:
                v[i, :3] = shine[name]
                uv[i].uv = WHITE_UV
            else:
                v[i, :3] *= paint[name]
                uv[i].uv = WHITE_UV
    v[:, :3] = np.sqrt(np.clip(v[:, :3] / HALF_RANGE, 0, 1))
    v[:, 3] = 1
    col.data.foreach_set("color", v.ravel())


def shine_back(ob, rough):
    """How rough each corner is goes along in the alpha of its light: 1 for dull."""
    me = ob.data
    col = me.color_attributes["Light"].data
    for p in me.polygons:
        r = rough.get(me.materials[p.material_index].name, 1.0)
        for i in p.loop_indices:
            c = col[i].color
            col[i].color = (c[0], c[1], c[2], r)


def paints(own=None):
    """The paint of every plain material; `own`: for the noisy ones, or to lift some."""
    out = {k: tuple(m.node_tree.nodes["Diffuse BSDF"].inputs[0].default_value)[:3] for k, m in MAT.items() if "Diffuse BSDF" in m.node_tree.nodes}
    out.update(own or {})
    return out


def unfold(ob):
    """UVs packed into the square."""
    only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0015, area_weight=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")


def export(path):
    for ob in (o for o in scene.objects if o.type == "MESH"):
        ob.data.materials.clear()          # one surface each; the game dresses them
        ob.data.materials.append(bpy.data.materials.new(ob.name + "_m"))
        for p in ob.data.polygons:
            p.material_index = 0
        ob.hide_render = False
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_lights=False,
        export_cameras=False, export_animations=False, export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
        export_all_vertex_colors=False, export_image_format="NONE")
