# Copyright (c) 2026 Bida Sim fork authors.
#
# scooter.py — makes the scooter of street.py from a very detailed model (models/README.md):
#   blender -b --python tools/blender/scooter.py -- <SH_ver01.obj>      -> models/scooter.npz
# Badges and what nobody can see are taken out, the rest is reduced and painted in kinds.
# Along x, the front wheel at +x, standing on z = 0. Metres.
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree

LEFT = 24000                       # triangles in the end
KINDS = {
    "body": "ao_ngoai", "cord": "cao_su_vo_xe", "coffee": "yen_xe_1", "red": "Mat_13 blinn1", "amber": "Mat_14 Orange_Ping_Pong_Ball",
    "steel": "inox inox_1 inox_2 miror miror_1 miror_alpha miror_normal_soc inox_nhua dia_thang silver silver_mam_banh-xe silver_c_ng_sau silver_phuoc_nhung Anodised_ally nissin_normal son_titan_thang_dia Clear_Glass kinh_mau_den blinn21file6 Mat_34",
}
KIND = {m: k for k, names in KINDS.items() for m in names.split()}
NAMES = ["body", "cord", "coffee", "red", "amber", "steel", "iron"]
BADGES = {"_50i", "FI_", "ESP_", "polySurface5SG", "polySurface3SG", "polySurface1SG", "blinn28SG", "blinn12"}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.obj_import(filepath=sys.argv[sys.argv.index("--") + 1], up_axis="Y", forward_axis="NEGATIVE_Z", use_split_groups=True)
scene = bpy.context.scene
for o in list(scene.objects):
    if "logo" in o.name.lower() or max(o.dimensions) > 4000:           # (the sweep it was photographed on)
        bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = scene.objects[0]
bpy.ops.object.join()
o = bpy.context.object
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = o.data


def mesh(work):
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    work(bm)
    bm.to_mesh(me)
    bm.free()


def plain(bm):
    """Badges out, and the skin closed where they sat."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.05)
    badge = {i for i, m in enumerate(me.materials) if m.name in BADGES}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in badge], context="FACES")
    skin = [i for i, m in enumerate(me.materials) if m.name == "ao_ngoai"][0]
    left = {e for e in bm.edges if len(e.link_faces) == 1 and e.link_faces[0].material_index == skin}
    while left:
        loop, todo = [], [left.pop()]
        while todo:
            e = todo.pop()
            loop.append(e)
            for v in e.verts:
                for n in v.link_edges:
                    if n in left:
                        left.discard(n)
                        todo.append(n)
        c = np.array([v.co[:] for e in loop for v in e.verts])
        size, at = np.ptp(c, 0), c.mean(0)
        if max(size) < 210 and 0 < at[1] < 420 and 600 < at[2] < 860 and abs(at[0]) > 90:
            print("closed", len(loop), size.round(), at.round())
            for f in bmesh.ops.triangle_fill(bm, use_beauty=True, edges=loop)["geom"]:
                if isinstance(f, bmesh.types.BMFace):
                    f.material_index = skin


def reduce(to):
    m = o.modifiers.new("less", "DECIMATE")
    m.ratio, m.use_collapse_triangulate = min(1.0, to / sum(len(p.vertices) - 2 for p in me.polygons)), True
    bpy.ops.object.modifier_apply(modifier="less")


def outside(bm):
    """Only what can be seen, turned to where it is seen from."""
    tree = BVHTree.FromBMesh(bm)
    ways = []
    for i in range(26):
        z = -0.25 + 1.2 * (i + 0.5) / 26
        r = math.sqrt(1 - z * z)
        ways.append(V((r * math.cos(i * 2.399963), r * math.sin(i * 2.399963), z)))
    gone, back = [], []
    for f in bm.faces:
        c, n, seen = f.calc_center_median(), f.normal, [0, 0]
        for d in ways:
            s = n.dot(d) > 0
            if tree.ray_cast(c + n * (0.6 if s else -0.6) + d * 0.3, d)[0] is None:
                seen[s] += 1
        if not any(seen):
            gone.append(f)
        elif seen[0] > seen[1]:
            back.append(f)
    print("hidden", len(gone), "turned", len(back), "of", len(bm.faces))
    bmesh.ops.reverse_faces(bm, faces=back)
    bmesh.ops.delete(bm, geom=gone, context="FACES")


mesh(plain)
reduce(290000)
mesh(outside)
reduce(LEFT)
kind = [NAMES.index(KIND.get(m.name, "iron")) for m in me.materials]
v = np.array([p.co[:] for p in me.vertices], np.float32) / 1000
v = np.stack([-v[:, 1], v[:, 0], v[:, 2] - v[:, 2].min()], -1)          # it came with its nose to -y
v[:, 0] -= (v[:, 0].min() + v[:, 0].max()) / 2
f = np.array([p.vertices[:] for p in me.polygons], np.uint16 if len(v) < 65536 else np.int32)
k = np.array([kind[p.material_index] for p in me.polygons], np.uint8)
np.savez_compressed(os.path.join(os.path.dirname(os.path.abspath(__file__)), "models", "scooter.npz"), v=v.astype(np.float32), f=f, k=k, names=np.array(NAMES))
print("scooter", len(v), len(f), v.min(0), v.max(0), np.bincount(k))
