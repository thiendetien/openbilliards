# Copyright (c) 2026 Bida Sim fork authors.
#
# build_table_modern.py — Blender (5.x) script that builds the decorative
# shell of a modern pedestal 9-ft pool table around the KERNEL's geometry and
# exports it as game/assets/table/table_modern.glb.
#
#   blender --background --factory-startup --python tools/blender/build_table_modern.py
#
# Our own design (no brand, no logo): dark rail caps with inlaid diamonds,
# light satin corner/side castings with U-shaped pocket slots, a white body
# with rounded corners on a tapered pedestal and a floor plate.
#
# Units: metres, Blender Z-up, KERNEL coordinates (origin at the table centre,
# +Y toward the rack). glTF export converts to Y-up, which is exactly the
# Godot world mapping of the game's kernel node — the .glb drops in at the
# scene root with no transform.
#
# NOT modelled here (the game builds them from the kernel so physics and
# visuals match exactly): cloth bed, cushion noses, jaw tips.

import bpy
import bmesh
import json
import math
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GEOM = os.path.join(ROOT, "game", "assets", "table", "kernel_table_9ft.json")
OUT = os.path.join(ROOT, "game", "assets", "table", "table_modern.glb")

# must match game/scripts/table_builder.gd
CUSHION_DEPTH = 0.048
CUSHION_TOP_EXTRA = 0.006

# design numbers (decor only)
RAIL_W = 0.135          # rail cap width behind the cushion
CORNER_R = 0.075        # outer corner fillet
CAP_T = 0.035           # rail cap thickness
BODY_INSET = 0.012      # body sides sit just inside the cap edge
BODY_BOTTOM = -0.19
FLOOR_Z = -0.79         # bed is at z = 0
CAST_CORNER = 0.115     # casting reaches this far into the rail from the cushion-back corner
CAST_SIDE = 0.095       # half-length of the side castings


def rounded_rect(hx, hy, r, seg=12):
    pts = []
    corners = [(hx - r, hy - r, 0), (-hx + r, hy - r, 90), (-hx + r, -hy + r, 180), (hx - r, -hy + r, 270)]
    for cx, cy, a0 in corners:
        for i in range(seg + 1):
            a = math.radians(a0 + 90.0 * i / seg)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def circle(cx, cy, r, seg=48):
    return [(cx + r * math.cos(2 * math.pi * i / seg), cy + r * math.sin(2 * math.pi * i / seg)) for i in range(seg)]


def slot(cx, cy, dx, dy, rc, length, seg=24):
    """U-shaped pocket slot: a half-disc behind the pocket centre plus a
    channel of width 2*rc running `length` toward (dx, dy)."""
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n
    vx, vy = -uy, ux
    local = [(length, -rc), (length, rc), (0.0, rc)]
    for i in range(1, seg):
        a = math.pi * 0.5 + math.pi * i / seg      # back half-circle
        local.append((rc * math.cos(a), rc * math.sin(a)))
    local.append((0.0, -rc))
    return [(cx + u * ux + v * vx, cy + u * uy + v * vy) for u, v in local]


def slab(name, pts, z0, z1, mat=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bot = [bm.verts.new((x, y, z0)) for x, y in pts]
    top = [bm.verts.new((x, y, z1)) for x, y in pts]
    bm.faces.new(list(reversed(bot)))
    bm.faces.new(top)
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if mat:
        ob.data.materials.append(mat)
    return ob


def frustum(name, hx0, hy0, z0, hx1, hy1, z1, mat):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    b = [bm.verts.new(p) for p in [(-hx0, -hy0, z0), (hx0, -hy0, z0), (hx0, hy0, z0), (-hx0, hy0, z0)]]
    t = [bm.verts.new(p) for p in [(-hx1, -hy1, z1), (hx1, -hy1, z1), (hx1, hy1, z1), (-hx1, hy1, z1)]]
    bm.faces.new(list(reversed(b)))
    bm.faces.new(t)
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((b[i], b[j], t[j], t[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat)
    return ob


def boolean(target, cutter, op):
    m = target.modifiers.new("bool", "BOOLEAN")
    m.operation = op
    m.solver = "EXACT"
    m.object = cutter
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier=m.name)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def remove(ob):
    bpy.data.objects.remove(ob, do_unlink=True)


def material(name, color, rough, metal=0.0):
    m = bpy.data.materials.new(name)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def smooth(ob, angle=35):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    t = json.load(open(GEOM))
    w, l = t["width"], t["length"]
    nose_h = max(s["height"] for s in t["linear"])
    rail_top = nose_h + CUSHION_TOP_EXTRA + 0.001
    ix, iy = w / 2 + CUSHION_DEPTH, l / 2 + CUSHION_DEPTH     # cushion back
    ox, oy = ix + RAIL_W, iy + RAIL_W                          # outer edge
    pockets = [(p["center"]["x"], p["center"]["y"], p["radius"]) for p in t["pockets"]]

    m_rail = material("BS_Rail", (0.055, 0.055, 0.06), 0.38, 0.25)
    m_cast = material("BS_Casting", (0.80, 0.81, 0.83), 0.32, 0.85)
    m_body = material("BS_Body", (0.90, 0.90, 0.89), 0.22)
    m_ped = material("BS_Pedestal", (0.86, 0.86, 0.85), 0.28)
    m_pocket = material("BS_Pocket", (0.015, 0.015, 0.015), 0.55)
    m_dia = material("BS_Diamond", (0.93, 0.93, 0.95), 0.2, 0.3)

    # --- pocket cutters (U slots opening toward the play area) -----------
    cutters = []
    slot_dirs = []
    for cx, cy, r in pockets:
        rc = r * 1.12
        if abs(cy) > 0.5:      # corner: open along the diagonal
            d = (-math.copysign(1, cx), -math.copysign(1, cy))
            length = 0.16
        else:                  # side: open across the table
            d = (-math.copysign(1, cx), 0.0)
            length = 0.12
        slot_dirs.append((d, length))
        cutters.append(slab("cut", slot(cx, cy, d[0], d[1], rc, length), -1.0, 1.0))
    cutter = join(cutters, "Cutters")

    # --- rail cap: rounded frame minus play area minus pocket slots ------
    cap = slab("Cap", rounded_rect(ox, oy, CORNER_R), rail_top - CAP_T, rail_top, m_rail)
    inner = slab("inner", rect(-ix, -iy, ix, iy), -1.0, 1.0)
    boolean(cap, inner, "DIFFERENCE")
    boolean(cap, cutter, "DIFFERENCE")

    # split the cap into castings (light metal) and rails (dark)
    regions = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, x1 = sorted((sx * (ix - CAST_CORNER), sx * (ox + 0.1)))
            y0, y1 = sorted((sy * (iy - CAST_CORNER), sy * (oy + 0.1)))
            regions.append(slab("reg", rect(x0, y0, x1, y1), -1.0, 1.0))
        x0, x1 = sorted((sx * (ix - 0.05), sx * (ox + 0.1)))
        regions.append(slab("reg", rect(x0, -CAST_SIDE, x1, CAST_SIDE), -1.0, 1.0))
    region = join(regions, "Regions")
    castings = cap.copy()
    castings.data = cap.data.copy()
    castings.name = "Castings"
    bpy.context.collection.objects.link(castings)
    castings.data.materials[0] = m_cast
    boolean(castings, region, "INTERSECT")
    boolean(cap, region, "DIFFERENCE")
    cap.name = "Rails"
    # castings stand a hair proud of the rails, like a separate metal part
    castings.location.z += 0.0008

    # --- body: white shell under the cap, hollow over the bed -----------
    body = slab("Body", rounded_rect(ox - BODY_INSET, oy - BODY_INSET, CORNER_R - BODY_INSET),
                BODY_BOTTOM, rail_top - CAP_T, m_body)
    hollow = slab("hollow", rect(-ix - 0.001, -iy - 0.001, ix + 0.001, iy + 0.001), -0.04, 1.0)
    print("body faces", len(body.data.polygons))
    boolean(body, cutter, "DIFFERENCE")
    print("body faces after pockets", len(body.data.polygons))
    boolean(body, hollow, "DIFFERENCE")
    print("body faces after hollow", len(body.data.polygons))

    # --- pocket liners: U-shaped black leather cups following the slots,
    # so no white body wall shows inside a pocket
    cups = []
    for (cx, cy, r), (d, length) in zip(pockets, slot_dirs):
        rc = r * 1.12
        outer_c = slab("cup", slot(cx, cy, d[0], d[1], rc + 0.004, length), -0.17, rail_top + 0.0006, m_pocket)
        inner_c = slab("cupin", slot(cx, cy, d[0], d[1], rc - 0.002, length + 0.01), -0.155, 1.0)
        boolean(outer_c, inner_c, "DIFFERENCE")
        remove(inner_c)
        cups.append(outer_c)
    cups_ob = join(cups, "Pockets")
    # inside the play area the cloth bed covers the liners; anything above the
    # bed bottom there would poke through the cloth
    clip = slab("clip", rect(-ix, -iy, ix, iy), -0.035, 1.0)
    boolean(cups_ob, clip, "DIFFERENCE")
    remove(clip)

    # --- pedestal and floor plate ------------------------------------------
    ped = frustum("Pedestal", 0.30, 0.78, BODY_BOTTOM, 0.17, 0.40, FLOOR_Z + 0.05, m_ped)
    plate = slab("Plate", rounded_rect(0.42, 0.92, 0.06), FLOOR_Z, FLOOR_Z + 0.05, m_ped)
    pedestal = join([ped, plate], "Pedestal")

    # --- diamonds inlaid in the rail caps -----------------------------------
    dias = []
    mid_x = ix + RAIL_W * 0.47
    mid_y = iy + RAIL_W * 0.47
    def diamond(x, y, along_y):
        a, b = (0.0045, 0.010) if along_y else (0.010, 0.0045)
        dias.append(slab("dia", [(x + a, y), (x, y + b), (x - a, y), (x, y - b)], rail_top - 0.002, rail_top + 0.0006))
    for i in range(1, 8):
        if i == 4:
            continue
        y = -l / 2 + l * i / 8
        for sx in (-1, 1):
            diamond(sx * mid_x, y, True)
    for i in range(1, 4):
        x = -w / 2 + w * i / 4
        for sy in (-1, 1):
            diamond(x, sy * mid_y, False)
    dia = join(dias, "Diamonds")
    dia.data.materials.append(m_dia)

    for o in (cutter, region, inner, hollow):
        remove(o)
    for o in (cap, castings, body, cups_ob, pedestal):
        smooth(o)

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("exported", OUT, [o.name for o in bpy.context.scene.objects])


main()
