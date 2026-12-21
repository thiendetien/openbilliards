# Copyright (c) 2026 Bida Sim fork authors.
#
# import_ref_table.py — turn a downloaded SketchUp/COLLADA table (3D Warehouse
# "Collada" download = a zip holding model.dae + textures) into
#   game/assets/table/local/table_ref8.glb   (git-ignored: third-party model,
#                                             not redistributed with the repo)
#   <folder of the .dae>/table_ref8.blend    (to edit by hand in Blender; kept OUT of
#                                             the Godot project, whose importer would
#                                             try to open .blend files with Blender)
#
#   blender --background --factory-startup --python tools/blender/import_ref_table.py -- "C:/Users/<you>/Downloads/RASSON+BILLIARD+TABLE.dae"
#
# What it does: follows the COLLADA node tree (instance_node / instance_geometry
# with matrices), builds one Blender object per material, drops the balls, the
# rack and the line on the cloth (the game draws its own), colours each part
# from the file's own material colours, and moves the table into KERNEL space:
# cloth top at z = 0, centred, long axis along +y (the kernel's 8-ft
# "pool_pro_8ft" table, 90 x 45 in, matches this model's bed).

import bpy
import bmesh
import math
import os
import sys
import tempfile
import zipfile
import xml.etree.ElementTree as ET

NS = {'c': 'http://www.collada.org/2005/11/COLLADASchema'}
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT_DIR = os.path.join(ROOT, 'game', 'assets', 'table', 'local')

# materials that are balls, the rack or markings: the game draws those itself
DROP = {'material', 'Color_C01', 'Color_C25', 'Color_009', 'Color_G18', 'Color_D01', 'Color_I13',
        'Color_A11', 'Color_J18', 'Color_A21', 'Color_008_1', 'q6021', 'Color_008'}
# textured materials get a plain colour (the export has no usable UVs)
TEXTURED = {
    'dark_teak': ((0.07, 0.06, 0.06), 0.45, 0.2),
    'dark_teak_0': ((0.07, 0.06, 0.06), 0.45, 0.2),
    'WOOD_2_SUEDU_06': ((0.30, 0.22, 0.15), 0.5, 0.0),
    'join_collar_metal': ((0.72, 0.73, 0.75), 0.3, 0.9),
}


def load_dae(path):
    if zipfile.is_zipfile(path):
        tmp = tempfile.mkdtemp()
        with zipfile.ZipFile(path) as z:
            name = next(n for n in z.namelist() if n.endswith('.dae'))
            z.extract(name, tmp)
            return os.path.join(tmp, name)
    return path


def mat4(e):
    m = e.find('c:matrix', NS)
    return [float(v) for v in m.text.split()] if m is not None else [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]


def mul(a, b):
    return [sum(a[r * 4 + k] * b[k * 4 + c] for k in range(4)) for r in range(4) for c in range(4)]


def xf(m, p):
    x, y, z = p
    return (m[0] * x + m[1] * y + m[2] * z + m[3], m[4] * x + m[5] * y + m[6] * z + m[7], m[8] * x + m[9] * y + m[10] * z + m[11])


def main():
    src = load_dae(sys.argv[sys.argv.index('--') + 1])
    root = ET.parse(src).getroot()
    unit = float(root.find('c:asset/c:unit', NS).get('meter'))
    geoms = {g.get('id'): g for g in root.iter('{%s}geometry' % NS['c'])}
    lib = {n.get('id'): n for n in root.findall('c:library_nodes/c:node', NS)}
    effects = {}
    for e in root.iter('{%s}effect' % NS['c']):
        c = e.find('.//c:diffuse/c:color', NS)
        effects[e.get('id')] = [float(v) for v in c.text.split()][:3] if c is not None else None
    mats = {}
    for m in root.iter('{%s}material' % NS['c']):
        mats[m.get('id')] = (m.get('name') or m.get('id'), effects.get(m.find('c:instance_effect', NS).get('url')[1:]))

    parts = {}   # material name -> (verts, tris)

    def emit(g, m, bind):
        mesh = g.find('c:mesh', NS)
        if mesh is None or mesh.find('c:vertices', NS) is None:
            return
        srcs = {}
        for s in mesh.findall('c:source', NS):
            fa = s.find('c:float_array', NS)
            srcs[s.get('id')] = [float(v) for v in ((fa.text if fa is not None else '') or '').split()]
        pos = srcs[mesh.find('c:vertices/c:input[@semantic="POSITION"]', NS).get('source')[1:]]
        world = [xf(m, (pos[i], pos[i + 1], pos[i + 2])) for i in range(0, len(pos), 3)]
        for tri in mesh.findall('c:triangles', NS):
            name = bind.get(tri.get('material'), (tri.get('material'), None))[0]
            if name in DROP:
                continue
            ins = tri.findall('c:input', NS)
            stride = max(int(i.get('offset')) for i in ins) + 1
            voff = int(next(i for i in ins if i.get('semantic') == 'VERTEX').get('offset'))
            idx = [int(v) for v in ((tri.find('c:p', NS).text or '')).split()]
            vs, ts = parts.setdefault(name, ([], []))
            for k in range(0, len(idx), 3 * stride):
                base = len(vs)
                for s in range(3):
                    vs.append(world[idx[k + voff + s * stride]])
                ts.append((base, base + 1, base + 2))

    def walk(node, m):
        m = mul(m, mat4(node))
        for ig in node.findall('c:instance_geometry', NS):
            bind = {im.get('symbol'): mats.get(im.get('target')[1:], (im.get('target'), None))
                    for im in ig.iter('{%s}instance_material' % NS['c'])}
            emit(geoms[ig.get('url')[1:]], m, bind)
        for inn in node.findall('c:instance_node', NS):
            walk(lib[inn.get('url')[1:]], m)
        for ch in node.findall('c:node', NS):
            walk(ch, m)

    for vs in root.iter('{%s}visual_scene' % NS['c']):
        for n in vs.findall('c:node', NS):
            walk(n, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])

    # kernel placement: centre of the cloth outline, cloth top at z = 0,
    # long side along +y
    cloth = parts.get('__DarkGreen_')
    ref = cloth[0] if cloth else [v for p in parts.values() for v in p[0]]
    cx = (min(v[0] for v in ref) + max(v[0] for v in ref)) / 2
    cy = (min(v[1] for v in ref) + max(v[1] for v in ref)) / 2
    cz = min(v[2] for v in ref) if cloth else 0.0
    long_is_x = (max(v[0] for v in ref) - min(v[0] for v in ref)) > (max(v[1] for v in ref) - min(v[1] for v in ref))

    def place(v):
        x, y, z = (v[0] - cx) * unit, (v[1] - cy) * unit, (v[2] - cz) * unit
        return (-y, x, z) if long_is_x else (x, y, z)

    # faces lying flat under the cloth (slate tops, the model's own cloth) would
    # fight with the cloth the game draws: drop every face inside the cloth
    # outline at or below the cloth plane
    if cloth:
        cp = [place(v) for v in cloth[0]]
        hx = max(abs(p[0]) for p in cp) + 0.002
        hy = max(abs(p[1]) for p in cp) + 0.002
    else:
        hx = hy = 0.0

    def under_cloth(a, b, c):
        return all(abs(p[0]) <= hx and abs(p[1]) <= hy and p[2] <= 0.002 for p in (a, b, c))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (vs, ts) in parts.items():
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        pv = [place(v) for v in vs]
        bv = [bm.verts.new(p) for p in pv]
        for a, b, c in ts:
            if under_cloth(pv[a], pv[b], pv[c]):
                continue
            try:
                bm.faces.new((bv[a], bv[b], bv[c]))
            except ValueError:
                pass
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        mt = bpy.data.materials.new('REF_' + name)
        col = next((c for n, c in mats.values() if n == name), None)
        rough, metal = 0.5, 0.0
        if name in TEXTURED:
            col, rough, metal = TEXTURED[name]
        bsdf = mt.node_tree.nodes.get('Principled BSDF')
        bsdf.inputs['Base Color'].default_value = (*(col or (0.8, 0.8, 0.8)), 1.0)
        bsdf.inputs['Roughness'].default_value = rough
        bsdf.inputs['Metallic'].default_value = metal
        me.materials.append(mt)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
        ob.select_set(False)

    os.makedirs(OUT_DIR, exist_ok=True)
    blend_out = os.path.join(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index('--') + 1])), 'table_ref8.blend')
    bpy.ops.wm.save_as_mainfile(filepath=blend_out)
    print('blend', blend_out)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT_DIR, 'table_ref8.glb'), export_format='GLB',
                              use_selection=True, export_yup=True)
    print('parts', {n: len(p[1]) for n, p in parts.items()})
    print('exported', OUT_DIR)


main()
