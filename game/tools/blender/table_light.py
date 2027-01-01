# Copyright (c) 2026 Bida Sim fork authors.
#
# table_light.py — works out with Cycles how the lamp over a table lights it: the bed, the
# cushions and the shell round them. See tools/table_light.gd for how to run it.
#
# The colour of the cloth is the player's, so the light is split: what comes from the lamp
# and the hall, and what a cloth throws back on everything, per unit of its brightness.
# One bake does both: the cloth is given another brightness in each of the three channels.
#   light_*.webp   red: lamp and hall, green: from the cloth (both sqrt), blue: how open it lies
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from hall_kit import MAT, Build, material, only, scene

DIR, MODEL, *LAMPS = sys.argv[sys.argv.index("--") + 1:]
LAMPS = LAMPS[0] if LAMPS else "panels"           # what hangs over it: panels | shades | banks | frame
BAKE = MODEL if LAMPS == "panels" else "%s_%s" % (MODEL, LAMPS)
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "table"))
K = float(os.environ.get("BAKE_K", "1"))
FINE = "BAKE_FINE" in os.environ    # for the Ultra level: twice as fine, the cloth of every table too
BED = 0.72                         # the cloth is at 0 here, the floor this far down
LAMP = 1.10                        # underside of the lamp above the cloth
STEPS = (0.05, 0.40, 0.80)         # brightness of the cloth in red, green, blue
GROUPS = {"cloth": ("cloth", "lip", "cushions"), "shell": ("walls", "BS_Black", "BS_Chrome", "BS_Collar", "BS_Pocket", "BS_Diamond", "BS_Side")}
GROUPS = {g: tuple(n for n in names if os.path.exists(os.path.join(DIR, n + "_v.bin"))) for g, names in GROUPS.items()}
PAINT = {"BS_Chrome": 0.45, "BS_Diamond": 0.8, "BS_Collar": 0.035}
if MODEL == "wedge":               # painted grey
    PAINT.update({"BS_Side": 0.07, "BS_Black": 0.09, "BS_Chrome": 0.08})

MAT.update({
    "cloth": material("cloth", STEPS),
    "floor": material("floor", (0.10,) * 3),
    "dark": material("dark", (0.03,) * 3),
    "wall": material("wall", (0.05,) * 3),
    "panel": material("panel", (1.0,) * 3, emit=3.6),
    "white": material("white", (0.45,) * 3),
})
for n in GROUPS["shell"]:
    MAT[n] = material(n, (PAINT.get(n, 0.025),) * 3)


def surroundings():
    b = Build("around")
    b.face([(-9, -9, -BED), (9, -9, -BED), (9, 9, -BED), (-9, 9, -BED)], "floor")
    for s in (-1, 1):
        if LAMPS == "panels":        # two rows of panels, as in studio.py
            b.box((s * 0.545, 0, LAMP + 0.05), (0.60, 2.96, 0.09), "dark")
            for i in range(4):
                x, y = s * 0.545, -1.065 + i * 0.71
                b.face([(x - 0.275, y + 0.345, LAMP - 0.004), (x + 0.275, y + 0.345, LAMP - 0.004), (x + 0.275, y - 0.345, LAMP - 0.004), (x - 0.275, y - 0.345, LAMP - 0.004)], "panel")
        b.face([(s * 5.0, -5.8 * s, -BED), (s * 5.0, 5.8 * s, -BED), (s * 5.0, 5.8 * s, 0.25), (s * 5.0, -5.8 * s, 0.25)], "wall")
    if LAMPS == "frame":           # one bright frame about the size of the table: arena_lamp.gd
        MAT["panel"].node_tree.nodes["Emission"].inputs[1].default_value = 10.2
        for sx, sy, w, d in ((0.715, 0, 0.146, 2.82), (-0.715, 0, 0.146, 2.82), (0, 1.335, 1.28, 0.146), (0, -1.335, 1.28, 0.146)):
            b.box((sx, sy, 1.05 + 0.03), (w + 0.024, d + 0.024, 0.05), "dark")
            b.face([(sx - w / 2, sy + d / 2, 1.05), (sx + w / 2, sy + d / 2, 1.05), (sx + w / 2, sy - d / 2, 1.05), (sx - w / 2, sy - d / 2, 1.05)], "panel")
    if LAMPS == "banks":           # two long ones high up, turned to the table, as in hanoi.py
        for s in (-1, 1):
            li = bpy.data.lights.new("bank", "AREA")
            li.shape, li.size, li.size_y, li.energy, li.spread = "RECTANGLE", 0.85, 5.0, 26, math.radians(78)
            ob = bpy.data.objects.new("bank", li)
            ob.location, ob.rotation_euler = (s * 1.2, 0, 3.80 - BED), (0, s * 0.22, 0)
            bpy.context.scene.collection.objects.link(ob)
    if LAMPS == "shades":          # two round ones, the bulb just under each, as in street.py
        for y in (-0.62, 0.62):
            z = 1.08
            for r0, r1, z0, z1 in ((0.23, 0.155, 0.0, 0.10), (0.155, 0.045, 0.10, 0.165)):
                b.tube((0, y, z + z0), (0, y, z + z1), r0, "white", 28, r2=r1)
            li = bpy.data.lights.new("bulb", "POINT")
            li.energy, li.shadow_soft_size = 39, 0.06
            ob = bpy.data.objects.new("bulb", li)
            ob.location = (0, y, z - 0.05)
            bpy.context.scene.collection.objects.link(ob)
    b.done()


def read(name, kind):
    v = np.fromfile(os.path.join(DIR, "%s_%s.bin" % (name, kind)), dtype=np.float32).reshape(-1, 3, 3)
    return np.stack([v[..., 0], -v[..., 2], v[..., 1]], axis=-1)       # y up -> z up


def load(group):
    """One object of the parts, welded; remembers which face each triangle became."""
    pts, faces, mats, src, seen = [], [], [], [], {}
    for part, name in enumerate(GROUPS[group]):
        v, n = read(name, "v"), read(name, "n")
        for t in range(len(v)):
            ids = []
            for p in v[t]:
                key = (part, *np.round(p * 1e5).astype(int))
                if key not in seen:
                    seen[key] = len(pts)
                    pts.append(tuple(float(c) for c in p))
                ids.append(seen[key])
            face_n = np.cross(v[t][1] - v[t][0], v[t][2] - v[t][0])
            if len(set(ids)) < 3 or np.linalg.norm(face_n) < 1e-11:
                continue
            order = (0, 1, 2) if face_n @ n[t].sum(0) > 0 else (0, 2, 1)
            faces.append([ids[i] for i in order])
            mats.append(part)
            src.append((name, t, order))
    me = bpy.data.meshes.new(group)
    me.from_pydata(pts, [], faces)
    for name in GROUPS[group]:
        me.materials.append(MAT["cloth" if group == "cloth" else name])
    me.polygons.foreach_set("material_index", mats)
    me.polygons.foreach_set("use_smooth", [True] * len(faces))
    me.uv_layers.new(name="light")
    me.set_sharp_from_angle(angle=math.radians(50))
    ob = bpy.data.objects.new(group, me)
    scene.collection.objects.link(ob)
    return ob, src


def unwrap(ob, group):
    only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0, area_weight=0.0)
    if group == "cloth":           # each cushion in one strip, over the nose: no seams to be seen
        bpy.ops.object.mode_set(mode="OBJECT")
        for e in ob.data.edges:
            e.use_seam = False
        ends = {}
        for p in ob.data.polygons:
            wall = abs(p.normal.z) < 0.02 and min(ob.data.vertices[i].co.z for i in p.vertices) > -1e-4
            for k in p.edge_keys:
                ends.setdefault(k, []).append(wall)
        for e in ob.data.edges:
            w = ends.get(tuple(sorted(e.vertices)), [])
            e.use_seam = len(w) > 1 and any(w) and not all(w)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=0.004, shape_method="AABB" if group == "shell" else "CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(ob, size, samples, kind):
    im = bpy.data.images.new(ob.name + kind, size, size, float_buffer=True, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    for m in ob.data.materials:
        n = m.node_tree.nodes.get("bake") or m.node_tree.nodes.new("ShaderNodeTexImage")
        n.name = "bake"
        n.image = im
        m.node_tree.nodes.active = n
    only(ob)
    scene.cycles.samples = samples
    scene.render.bake.margin = 12
    if kind == "AO":
        bpy.ops.object.bake(type="AO")
    else:
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"})
    px = np.empty(size * size * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    return px.reshape(size, size, 4)[::-1, :, :3]


surroundings()
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.022
world.light_settings.distance = 0.35
scene.cycles.max_bounces = scene.cycles.diffuse_bounces = 6
scene.cycles.sample_clamp_indirect = 0

obs = {g: load(g) for g in GROUPS}
for group, (ob, src) in obs.items():
    known = os.path.join(DIR, GROUPS[group][0] + "_uv.bin")
    if os.path.exists(known):      # another lamp over the same table: lit_*.res holds these UVs
        had = {n: np.fromfile(os.path.join(DIR, n + "_uv.bin"), dtype=np.float32).reshape(-1, 3, 2) for n in GROUPS[group]}
        uv = np.array([[had[n][t, o] for o in order] for n, t, order in src], dtype=np.float32)
        uv[..., 1] = 1 - uv[..., 1]
        ob.data.uv_layers[0].data.foreach_set("uv", uv.ravel())
        continue
    unwrap(ob, group)
    uv = np.empty(len(ob.data.loops) * 2, dtype=np.float32)
    ob.data.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    uv[..., 1] = 1 - uv[..., 1]
    for name in GROUPS[group]:
        out = np.zeros((os.path.getsize(os.path.join(DIR, name + "_v.bin")) // 36, 3, 2), dtype=np.float32)
        for f, (n, t, order) in enumerate(src):
            if n == name:
                for i, o in enumerate(order):
                    out[t, o] = uv[f, i]
        out.tofile(os.path.join(DIR, name + "_uv.bin"))
for group, (ob, src) in obs.items():
    if group == "cloth" and MODEL != "arch" and not FINE:      # the same in all tables: it keeps the light it has
        continue
    size = 4096 if FINE else 2048 if K >= 1 else 1024
    px = bake(ob, size, int(1500 * K), "light")
    # brightness = lamp + from_cloth * step, over the three channels
    a, b, c = STEPS
    s = np.array(STEPS)
    slope = ((px * (s - s.mean())).sum(-1)) / ((s - s.mean()) ** 2).sum()
    lamp = np.maximum(px.mean(-1) - slope * s.mean(), 0)
    ao = bake(ob, size, int(400 * K), "AO")[..., 0]
    np.save(os.path.join(DIR, "light_%s_%s.npy" % (BAKE, group)), np.stack([lamp, np.maximum(slope, 0), ao], -1))
    print("baked", group, "lamp p50 p99 max", np.percentile(lamp, (50, 99, 100)).round(3), "cloth", np.percentile(slope, (50, 99, 100)).round(3))
