# Copyright (c) 2026 Bida Sim fork authors.
#
# scooter.py — makes the scooter of street.py from a very detailed model (models/README.md):
#   blender -b --python tools/blender/scooter.py -- <SH_ver01.obj>      -> models/scooter.npz
# KEEP=<file.blend> keeps the slow first half; that .blend can then be given instead of the .obj.
# Badges and what nobody can see are taken out, the wheels are built anew, the rest is reduced and painted in kinds.
# Along x, the front wheel at +x, standing on z = 0. Metres.
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree

LEFT = {"body": 9000, "coffee": 900, "red": 300, "amber": 300, "steel": 4500, "iron": 6000}      # triangles in the end, wheels apart
SMALL = {"steel": 130, "iron": 90}                                     # mm: loose parts under this are left out
WHEEL = {"cao_su_vo_xe", "silver_mam_banh-xe", "dia_thang", "nissin_normal", "son_titan_thang_dia", "son_den_thang_dia"}      # built anew
KINDS = {
    "body": "ao_ngoai", "cord": "cao_su_vo_xe", "coffee": "yen_xe_1", "red": "Mat_13 blinn1", "amber": "Mat_14 Orange_Ping_Pong_Ball",
    "steel": "inox inox_1 inox_2 miror miror_1 miror_alpha miror_normal_soc inox_nhua dia_thang silver silver_mam_banh-xe silver_c_ng_sau silver_phuoc_nhung Anodised_ally nissin_normal son_titan_thang_dia Clear_Glass kinh_mau_den blinn21file6 Mat_34",
}
KIND = {m: k for k, names in KINDS.items() for m in names.split()}
NAMES = ["body", "cord", "coffee", "red", "amber", "steel", "iron"]
BADGES = {"_50i", "FI_", "ESP_", "polySurface5SG", "polySurface3SG", "polySurface1SG", "blinn28SG", "blinn12"}



def load(path):
    """The model as one mesh, in millimetres, without the maker's name."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.obj_import(filepath=path, up_axis="Y", forward_axis="NEGATIVE_Z", use_split_groups=True)
    scene = bpy.context.scene
    for o in list(scene.objects):
        if "logo" in o.name.lower() or max(o.dimensions) > 4000:           # (the sweep it was photographed on)
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = scene.objects[0]
    bpy.ops.object.join()
    o = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return o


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


def big(bm, small):
    """Without bolts, hoses and other small loose parts."""
    left, gone = set(bm.verts), []
    while left:
        part, todo = [], [left.pop()]
        while todo:
            v = todo.pop()
            part.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w in left:
                    left.discard(w)
                    todo.append(w)
        if max(np.ptp(np.array([v.co[:] for v in part]), 0)) < small:
            gone += part
    bmesh.ops.delete(bm, geom=gone, context="VERTS")


def skin():
    """One closed skin round all the parts, so that few triangles can still hold it."""
    m = o.modifiers.new("thick", "SOLIDIFY")
    m.thickness, m.offset = 11, -1       # inwards: the outside stays where it was
    bpy.ops.object.modifier_apply(modifier="thick")
    m = o.modifiers.new("skin", "REMESH")
    m.mode, m.voxel_size = "VOXEL", 6
    bpy.ops.object.modifier_apply(modifier="skin")


def stalks(v, f, k):
    """The mirrors on their rods: those are too thin for skin()."""
    for side in (-1, 1):
        glass = (v[:, 2] > 1.13) & (v[:, 1] * side > 0.16)
        rest = v[(v[:, 2] < 1.08) & (v[:, 2] > 0.95) & (v[:, 1] * side > 0.10)]
        foot = v[glass][v[glass][:, 2].argmin()]
        to = rest[np.linalg.norm(rest - foot, axis=1).argmin()]
        print("mirror", foot.round(3), to.round(3))
        d = V(foot - to).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a)
        ring = [np.array(a * math.cos(i * math.tau / 6) + b * math.sin(i * math.tau / 6)) * .006 for i in range(6)]
        n = len(v)
        v = np.concatenate([v, [to - np.array(d) * .01 + r for r in ring], [foot + np.array(d) * .02 + r for r in ring]])
        f = np.concatenate([f, [[n + q for q in t] for i in range(6) for j in [(i + 1) % 6] for t in ((i, j, j + 6), (i, j + 6, i + 6))]])
        k = np.concatenate([k, [NAMES.index("iron")] * 12]).astype(np.uint8)
    return v, f, k


def linings(v, f, k):
    """The dark inside of the panels wherever it can be seen: the game draws no backs, and one looked right through."""
    tree = BVHTree.FromPolygons(v.tolist(), f.tolist())
    p = v[f]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12
    ways = []
    for j in range(90):
        z = -0.25 + 1.2 * (j + 0.5) / 90
        r = math.sqrt(1 - z * z)
        ways.append(V((r * math.cos(j * 2.399963), r * math.sin(j * 2.399963), z)))
    mid = p.mean(1)
    spots = np.stack([mid] + [mid + (p[:, e] - mid) * .85 for e in range(3)], 1) - n[:, None] * 4e-4
    shown = lambda i: any(d.dot(n[i]) < -0.02 and tree.ray_cast(V(c), d)[0] is None for c in spots[i] for d in ways)
    seen = [i for i in range(len(f)) if shown(i)]
    q = p[seen] - n[seen][:, None] * .0015                 # a little inside, so that neither shades the other
    print("lined", len(seen), "of", len(f))
    at = np.arange(len(seen) * 3).reshape(-1, 3)[:, ::-1] + len(v)
    return np.concatenate([v, q.reshape(-1, 3)]), np.concatenate([f, at]), np.concatenate([k, [NAMES.index("iron")] * len(seen)]).astype(np.uint8)


class Wheel:
    """A tyre, a rim of five spokes and a brake disc, in a few hundred triangles."""

    def __init__(self, x, z, r, wide):
        self.at, self.v, self.f, self.k = np.array([x, 0, z]), [], [], []
        self.turn([(r * .80, -wide * .36), (r * .93, -wide * .5), (r, -wide * .22), (r, wide * .22), (r * .93, wide * .5), (r * .80, wide * .36)], "cord", 26)
        self.turn([(r * .82, -wide * .34), (r * .82, wide * .34), (r * .73, wide * .28), (r * .73, -wide * .28)], "steel", 26)
        self.turn([(.001, -.045), (.038, -.045), (.038, .045), (.001, .045)], "steel", 10)
        self.turn([(r * .27, .046), (r * .44, .046), (r * .44, .050), (r * .27, .050)], "steel", 18)
        for i in range(5):
            a = math.tau * i / 5 + .3
            out, side = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
            ring = lambda d, w, t: [out * d + side * w * p + np.array([0, t * q, 0]) for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            self.add(np.array(ring(.03, .017, .024) + ring(r * .76, .011, .016)), [q for j in range(4) for n in [(j + 1) % 4] for q in ((j, n, n + 4), (j, n + 4, j + 4))], "steel")

    def turn(self, rows, name, n):
        c = [(r * math.cos(math.tau * i / n), y, r * math.sin(math.tau * i / n)) for r, y in rows for i in range(n)]
        m = len(rows)
        self.add(np.array(c), [t for j in range(m) for i in range(n) for a, b, c, d in [(j * n + i, j * n + (i + 1) % n, (j + 1) % m * n + (i + 1) % n, (j + 1) % m * n + i)] for t in ((a, b, c), (a, c, d))], name)

    def add(self, c, faces, name):
        faces = np.array(faces)
        p = c[faces] - c.mean(0)
        if (np.cross(p[:, 0], p[:, 1]) * p[:, 2]).sum() < 0:
            faces = faces[:, ::-1]
        self.f.append(faces + sum(map(len, self.v)))
        self.v.append(c + self.at)
        self.k += [NAMES.index(name)] * len(faces)


if sys.argv[-1].endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=sys.argv[-1])
    o = [x for x in bpy.context.scene.objects if x.type == "MESH"][0]
    bpy.context.view_layer.objects.active = o
    me = o.data
else:
    o = load(sys.argv[-1])
    me = o.data
    mesh(plain)
    reduce(290000)
    mesh(outside)
    if os.environ.get("KEEP"):
        bpy.ops.wm.save_as_mainfile(filepath=os.environ["KEEP"])

names = [m.name for m in me.materials]
kind = np.array([NAMES.index(KIND.get(m, "iron")) for m in names])
co = np.array([p.co[:] for p in me.vertices])
low = co[:, 2].min()
mid = (co[:, 1].min() + co[:, 1].max()) / 2
place = lambda c: np.stack([mid - c[:, 1], c[:, 0], c[:, 2] - low], -1) / 1000       # it came with its nose to -y
tyre = place(co[sorted({i for p in me.polygons if names[p.material_index] == "cao_su_vo_xe" for i in p.vertices})])
v, f, k, n = [], [], [], 0
tyre = tyre[(abs(tyre[:, 1]) < .065) & (tyre[:, 2] < .66)]                # (the grips are of the same rubber)
r = np.ptp(tyre[tyre[:, 0] < 0][:, 2]) / 2
for e in (-1, 1):
    c = tyre[tyre[:, 0] * e > 0]
    w = Wheel(e * (abs(c[:, 0]).max() - r), c[:, 2].min() + r, r, .11)
    print("wheel", w.at.round(3), round(r, 3), np.ptp(c, 0).round(3), len(w.k))
    v += w.v
    f += [q + n for q in w.f]
    k += w.k
    n += sum(map(len, w.v))
whole = me
for i, name in enumerate(NAMES):                                       # each kind by itself, or the engine gets it all
    if name not in LEFT:
        continue
    me = whole.copy()
    o.data = me
    mesh(lambda bm: bmesh.ops.delete(bm, geom=[p for p in bm.faces if kind[p.material_index] != i or names[p.material_index] in WHEEL], context="FACES"))
    mesh(lambda bm: big(bm, SMALL.get(name, 40)))
    if name in SMALL:
        skin()
    reduce(LEFT[name])
    if name in SMALL:
        mesh(outside)
    v.append(place(np.array([p.co[:] for p in me.vertices])))
    f.append(np.array([p.vertices[:] for p in me.polygons]) + n)
    k += [i] * len(me.polygons)
    n += len(me.vertices)
v, f, k = np.concatenate(v), np.concatenate(f), np.array(k, np.uint8)
v, f, k = linings(*stalks(v, f, k))
f = f.astype(np.uint16)
np.savez_compressed(os.path.join(os.path.dirname(os.path.abspath(__file__)), "models", "scooter.npz"), v=v.astype(np.float32), f=f, k=k, names=np.array(NAMES))
print("scooter", len(v), len(f), v.min(0), v.max(0), np.bincount(k))
