# Copyright (c) 2026 Bida Sim fork authors.
#
# build_table_modern.py — Blender (5.x) script that builds the decorative
# shell of a modern pedestal 9-ft pool table around the KERNEL's geometry and
# exports it as game/assets/table/table_modern.glb.
#
#   blender --background --factory-startup --python tools/blender/build_table_modern.py
#   ... --python tools/blender/build_table_modern.py -- arch     the black one, table_arch.glb
#   ... -- prism | wedge | oak | taper | column                  one for each of the other halls
#
# They all have the same bed, rails and pockets to the millimetre. The black one has chromed
# corners that reach down the sides, and stands on four legs joined by arches. What the others
# change is in STYLES: the outline, the metal round the rail, the sides and what they stand on.
#
# Our own design (no brand, no logo): dark rail caps with inlaid diamonds,
# satin corner/side castings with U-shaped pocket slots, a metal strip, a body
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
import sys

STYLE = (sys.argv[sys.argv.index("--") + 1:] + ["modern"])[0] if "--" in sys.argv else "modern"
ARCH = STYLE != "modern"
# cut: how far the corners are cut off, or round: their radius; band: width of the metal all round
# the rail; plate: thickness of the metal; post: metal down the corners, as (narrower at the top,
# at the bottom); sides: how far they stand in, at which height, downwards from the rail
STYLES = {
    "arch": {"round": 0.055, "plate": 0.017, "post": (0.016, 0.082), "sides": ((-0.181, 0.026), (-0.185, 0.030))},
    "prism": {"cut": 0.075, "band": 0.017, "plate": 0.030, "sides": ((-0.145, 0.012), (-0.185, 0.050))},
    "wedge": {"round": 0.085, "band": 0.013, "plate": 0.022, "sides": ((-0.112, 0.004), (-0.181, 0.030), (-0.185, 0.034))},
    "oak": {"round": 0.070, "plate": 0.020, "post": (0.050, 0.050), "sides": ((-0.181, 0.020), (-0.185, 0.024))},
    "taper": {"cut": 0.070, "band": 0.019, "plate": 0.032, "post": (0.056, 0.056), "sides": ((-0.182, 0.0), (-0.185, 0.003))},
    "column": {"round": 0.060, "plate": 0.014, "post": (0.030, 0.030), "sides": ((-0.100, 0.0), (-0.112, 0.012), (-0.165, 0.016), (-0.172, 0.004), (-0.185, 0.008))},
}
LOOK = STYLES.get(STYLE, STYLES["arch"])
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GEOM = os.path.join(ROOT, "game", "assets", "table", "kernel_table_9ft.json")   # tournament_table() in crates/pool-godot/src/lib.rs
OUT = os.path.join(ROOT, "game", "assets", "table", "table_%s.glb" % STYLE)

# must match game/scripts/table_builder.gd
CUSHION_DEPTH = 0.0548
CUSHION_TOP_EXTRA = 0.006

# design numbers (decor only)
RAIL_W = 0.0865         # rail cap width behind the cushion (measured on the reference 8-ft model)
CORNER_R = 0.055        # outer corner fillet (measured)
CAP_T = 0.035           # rail cap thickness
BODY_INSET = 0.004 if ARCH else 0.012      # body sides sit just inside the cap edge
BODY_BOTTOM = -0.185     # apron bottom below the cloth (measured)
FLOOR_Z = -0.72         # bed is at z = 0 (cloth height measured on the reference: 0.717 m)
CAST_CORNER = 0.097     # casting reaches this far into the rail from the cushion-back corner
# Plan of the pockets, measured from above on the reference table. SLOT: how far the
# centre of the round end lies outside the nose lines (down the diagonal at a corner);
# half width of the slot where the cushions end, under the cap and at the bed (their
# facings lean back); radius of the round end. The first width is where the facings end
# at the top: any wider and their ends stick out into the hole, any narrower and it
# covers them.
SLOT_CORNER = (0.052, 0.0486, 0.0550, 0.0490)
SLOT_SIDE = (0.055, 0.0568, 0.0592, 0.0525)
CORNER_DEEP = 0.020      # a corner liner goes on this far behind the kernel's circle (pocket_fall.rs)
COLLAR_W = (0.013, 0.025)   # rubber collar round a pocket: width beside the cushions, at the back
COLLAR_H = 0.003            # how far it stands above the casting
CAST_SIDE = 0.083       # half-length of the side castings
# the black table
TAPER = max(d for _, d in LOOK["sides"][:-1])        # its sides lean in this much from the rail down to the bottom edge
PLATE = LOOK["plate"]   # thickness of the chromed plates let into the rail round the pockets
PLATE_CUT = 0.036       # their outer corner is cut off this far
SKIRT_TOP, SKIRT_LOW = LOOK.get("post", (0, 0))     # the shield under a corner plate: so much narrower on each side
SKIRT_END = -0.176 if STYLE == "arch" else -0.184      # and it ends here


def prism(name, pts, across, x0, x1, mat):
    """Flat outline `pts` standing upright, given thickness: (y, z) from x0 to x1, or with
    `across` (x, z) from y0 to y1."""
    at = (lambda a, z, d: (a, d, z)) if across else (lambda a, z, d: (d, a, z))
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    one = [bm.verts.new(at(a, z, x0)) for a, z in pts]
    two = [bm.verts.new(at(a, z, x1)) for a, z in pts]
    bm.faces.new(one)
    bm.faces.new(two)
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((one[i], one[j], two[j], two[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat)
    return ob


def arch(half, top, crown, spring, seg=40):
    """Outline of a panel between two legs `half` from the middle, its underside an arch."""
    pts = [(half, top), (-half, top)]
    for i in range(seg + 1):
        a = math.pi * (1.0 - i / seg)
        pts.append((half * math.cos(a), spring + (crown - spring) * math.sin(a)))
    return pts


def loft(name, rings, mat):
    """Solid through outlines of as many points each: [(points, z), ...] upwards."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rows = [[bm.verts.new((x, y, z)) for x, y in pts] for pts, z in rings]
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    n = len(rows[0])
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if mat:
        ob.data.materials.append(mat)
    return ob


def arch_base(m_wood, m_foot, m_metal):
    """Four leaning legs that run into the arches between them, all in one face; the feet
    stand back under them. Outer corners of a leg: LEG_LOW at the foot, LEG_TOP under the body."""
    box = STYLE == "oak"                                  # one box with its underside cut out, on four discs
    leg_low, leg_top = ((0.455, 0.985), (0.500, 1.060)) if box else ((0.655, 1.135), (0.615, 1.050))
    wide, deep, edge = (0.150, 0.170, 0.012) if box else (0.170, 0.200, 0.028)                # of a leg, and its cut outer edge
    top, foot = BODY_BOTTOM + 0.004, FLOOR_Z + (0.085 if box else 0.050)
    lean = [(leg_low[k] - leg_top[k]) / (top - foot) for k in (0, 1)]

    def face(k, z):                                       # where the outer face is at a height
        return leg_low[k] - lean[k] * (z - foot)

    parts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            def ring(x, y, inset=0.0):
                pts = [(x - inset, y - deep + inset), (x - inset, y - edge), (x - edge, y - inset),
                       (x - wide + inset, y - inset), (x - wide + inset, y - deep + inset)]
                return [(sx * a, sy * b) for a, b in pts]
            leg = loft("leg", [(ring(*leg_low), foot), (ring(*leg_top), top)], m_wood)
            bevel(leg, 0.004, 3, 30)
            if box:
                x, y = sx * (leg_low[0] - 0.085), sy * (leg_low[1] - 0.095)
                parts += [leg, turned("disc", x, y, ((FLOOR_Z, 0.062), (FLOOR_Z + 0.006, 0.064), (FLOOR_Z + 0.014, 0.050), (FLOOR_Z + 0.022, 0.024), (foot + 0.002, 0.022)), m_metal)]
                continue
            block = loft("block", [(ring(*leg_low, 0.011), FLOOR_Z + 0.004), (ring(*leg_low, 0.011), foot + 0.004)], m_wood)
            bevel(block, 0.004, 2, 30)
            parts += [leg, block, loft("pad", [(ring(*leg_low, 0.022), FLOOR_Z), (ring(*leg_low, 0.022), FLOOR_Z + 0.006)], m_foot)]
        # the arches; a hair behind the face of the legs
        spring = foot - 0.001 if box else FLOOR_Z + 0.215
        for across, k, thick in ((False, 0, 0.050), (True, 1, 0.050)):
            inner = face(1 - k, spring) - (wide if across else deep)
            p = prism("arch", arch(inner, top, foot + 0.10 if box else top - 0.028, spring), across, -thick, 0.0, m_wood)
            for v in p.data.vertices:                     # lean it with the legs, and out to their face
                v.co[k] = sx * (face(k, v.co.z) - 0.0008 + v.co[k])
            bm = bmesh.new()
            bm.from_mesh(p.data)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(p.data)
            bm.free()
            bevel(p, 0.003, 2, 50)
            parts.append(p)
    return join(parts, "Pedestal")


def turned(name, cx, cy, line, mat, seg=40):
    """Off the lathe: (height, radius) upwards."""
    return loft(name, [(circle(cx, cy, r, seg), z) for z, r in line], mat)


def prism_base(m_wood, m_foot, m_metal):
    """A block of flat faces, narrow in the middle, on a wide slab with its corners cut off."""
    top, low, waist = BODY_BOTTOM + 0.004, FLOOR_Z + 0.075, FLOOR_Z + 0.235
    slab_ = loft("slab", [(cut_rect(0.395, 0.845, 0.130), FLOOR_Z + 0.006), (cut_rect(0.395, 0.845, 0.130), low - 0.012), (cut_rect(0.380, 0.830, 0.124), low)], m_wood)
    bevel(slab_, 0.003, 2, 20)
    line = loft("line", [(cut_rect(0.262, 0.662, 0.175), low - 0.001), (cut_rect(0.262, 0.662, 0.175), low + 0.007)], m_metal)
    under = loft("under", [(cut_rect(0.255, 0.655, 0.175), low + 0.006), (cut_rect(0.150, 0.405, 0.050), waist)], m_wood)
    seam = loft("seam", [(cut_rect(0.154, 0.409, 0.050), waist - 0.003), (cut_rect(0.154, 0.409, 0.050), waist + 0.003)], m_metal)
    over = loft("over", [(cut_rect(0.150, 0.405, 0.050), waist), (cut_rect(0.560, 0.960, 0.330), top)], m_wood)
    for o in (under, over):
        bevel(o, 0.003, 2, 8)
    return join([slab_, line, under, seam, over, loft("pad", [(cut_rect(0.36, 0.81, 0.12), FLOOR_Z), (cut_rect(0.36, 0.81, 0.12), FLOOR_Z + 0.007)], m_foot)], "Pedestal")


def wedge_base(m_wood, m_foot, m_metal):
    """Four open legs, each two bars that spread from one foot up to the body."""
    top, foot, parts = BODY_BOTTOM + 0.006, FLOOR_Z + 0.040, []
    fx, fy, half = 0.560, 1.085, 0.044
    # seen from the side: (along the table from the foot, height)
    shape = [(0.075, foot), (0.150, top), (0.020, top), (-0.045, foot + 0.115), (-0.110, foot + 0.115), (-0.400, top), (-0.565, top), (-0.115, foot)]
    turn = math.radians(13)
    for sx in (-1, 1):
        for sy in (-1, 1):
            leg = prism("leg", shape, False, -half, half, m_wood)
            sole = prism("sole", [(-0.150, FLOOR_Z + 0.004), (0.110, FLOOR_Z + 0.004), (0.104, FLOOR_Z + 0.024), (-0.144, FLOOR_Z + 0.024)], False, -half - 0.010, half + 0.010, m_metal)
            neck = prism("neck", [(-0.080, FLOOR_Z + 0.020), (0.045, FLOOR_Z + 0.020), (0.045, foot + 0.004), (-0.080, foot + 0.004)], False, -0.018, 0.018, m_foot)
            for o in (leg, sole, neck):
                for v in o.data.vertices:
                    x, y = v.co.x, v.co.y
                    v.co.x = sx * (fx + x * math.cos(turn) + y * math.sin(turn))
                    v.co.y = sy * (fy - x * math.sin(turn) + y * math.cos(turn))
                out(o)
                if o is not neck:
                    bevel(o, 0.004 if o is leg else 0.002, 3, 30)
            parts += [leg, sole, neck]
    return join(parts, "Pedestal")


def out(ob):
    """Every face turned outwards again, after a mirroring."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def taper_base(m_wood, m_foot, m_metal):
    """Four legs with cut edges that get thinner and lean out to the ends, in metal shoes; a
    shallow box between them under the body."""
    top, foot, parts = BODY_BOTTOM + 0.004, FLOOR_Z + 0.062, []
    def ring(x, y, a, b, c, sx, sy, grow=0.0):        # its middle, half sizes, cut
        return [(sx * (x + u), sy * (y + v)) for u, v in cut_rect(a + grow, b + grow, c)]
    hi, lo = (0.590, 1.115, 0.112, 0.145, 0.036), (0.628, 1.245, 0.062, 0.078, 0.022)
    for sx in (-1, 1):
        for sy in (-1, 1):
            leg = loft("leg", [(ring(*lo, sx, sy), foot), (ring(*hi, sx, sy), top)], m_wood)
            bevel(leg, 0.003, 2, 20)
            shoe = loft("shoe", [(ring(*lo, sx, sy, 0.012), FLOOR_Z + 0.004), (ring(*lo, sx, sy, 0.006), foot - 0.010), (ring(*lo, sx, sy, 0.001), foot - 0.007)], m_metal)
            bevel(shoe, 0.002, 2, 20)
            parts += [leg, shoe, loft("neck", [(ring(*lo, sx, sy, -0.006), foot - 0.012), (ring(*lo, sx, sy, -0.006), foot + 0.002)], m_foot),
                      loft("pad", [(ring(*lo, sx, sy, -0.008), FLOOR_Z), (ring(*lo, sx, sy, -0.008), FLOOR_Z + 0.006)], m_foot)]
    box = loft("box", [(rect(-0.520, -1.140, 0.520, 1.140), top - 0.100), (rect(-0.545, -1.165, 0.545, 1.165), top)], m_wood)
    return join(parts + [box, slab("line", rect(-0.524, -1.144, 0.524, 1.144), top - 0.106, top - 0.099, m_metal)], "Pedestal")


def column_base(m_wood, m_foot, m_metal):
    """Four heavy legs off the lathe under square blocks, with rings of metal."""
    top, parts = BODY_BOTTOM + 0.004, []
    z = FLOOR_Z
    line = ((z + 0.046, 0.046), (z + 0.060, 0.052), (z + 0.085, 0.053), (z + 0.100, 0.046), (z + 0.120, 0.050), (z + 0.170, 0.064), (z + 0.230, 0.079), (z + 0.285, 0.088),
            (z + 0.325, 0.088), (z + 0.352, 0.078), (z + 0.366, 0.062), (z + 0.378, 0.060), (z + 0.392, 0.072), (z + 0.404, 0.078), (z + 0.416, 0.078), (z + 0.424, 0.070))
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 0.590, sy * 1.140
            block = loft("block", [(rounded_rect(0.092, 0.092, 0.010, 4), z + 0.423), (rounded_rect(0.092, 0.092, 0.010, 4), top)], m_wood)
            for v in block.data.vertices:
                v.co.x += x
                v.co.y += y
            bevel(block, 0.004, 2, 40)
            parts += [block, turned("leg", x, y, line, m_wood),
                      turned("shoe", x, y, ((z, 0.050), (z + 0.004, 0.056), (z + 0.018, 0.058), (z + 0.036, 0.050), (z + 0.047, 0.050)), m_metal)]
            for at, r in ((0.103, 0.0505), (0.372, 0.0655)):
                parts.append(turned("ring", x, y, ((z + at - 0.006, r - 0.004), (z + at - 0.004, r + 0.001), (z + at, r + 0.003), (z + at + 0.004, r + 0.001), (z + at + 0.006, r - 0.004)), m_metal))
    for sx in (-1, 1):                                    # a low rail from block to block, in from the body
        parts.append(slab("rail", rect(*sorted((sx * 0.560, sx * 0.620))[:1], -1.06, sorted((sx * 0.560, sx * 0.620))[1], 1.06), top - 0.060, top, m_wood))
    for sy in (-1, 1):
        y0, y1 = sorted((sy * 1.110, sy * 1.170))
        parts.append(slab("rail", rect(-0.51, y0, 0.51, y1), top - 0.060, top, m_wood))
    return join(parts, "Pedestal")


BASES = {"arch": arch_base, "oak": arch_base, "prism": prism_base, "wedge": wedge_base, "taper": taper_base, "column": column_base}


def outline(hx, hy, d, steps=20):
    """The plan of the table, `d` in from its edge."""
    if "cut" in LOOK:
        return cut_rect(hx - d, hy - d, LOOK["cut"] - d * (2 - math.sqrt(2)))
    return rounded_rect(hx - d, hy - d, LOOK["round"] - d, steps)


def lean(z, lip):
    """How far the side stands in at a height."""
    z1, d1 = lip, 0.0
    for z2, d2 in LOOK["sides"]:
        if z >= z2:
            return d1 + (d2 - d1) * min(max((z1 - z) / (z1 - z2), 0.0), 1.0)
        z1, d1 = z2, d2
    return d1


def cut_rect(hx, hy, c):
    """Rectangle with its corners cut off."""
    return [(hx, hy - c), (hx - c, hy), (c - hx, hy), (-hx, hy - c), (-hx, c - hy), (c - hx, -hy), (hx - c, -hy), (hx, c - hy)]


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


def hull(points):
    """Convex hull (monotone chain), counter-clockwise."""
    pts = sorted(set((round(x, 7), round(y, 7)) for x, y in points))
    if len(pts) < 3:
        return pts
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for q in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], q) <= 0:
            lower.pop()
        lower.append(q)
    for q in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], q) <= 0:
            upper.pop()
        upper.append(q)
    return lower[:-1] + upper[:-1]


def hull_offset(points, delta, seg=24):
    """Hull of the points grown by `delta` (exact Minkowski offset of a convex set)."""
    if delta <= 0:
        return hull(points)
    grown = []
    for x, y in points:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            grown.append((x + delta * math.cos(a), y + delta * math.sin(a)))
    return hull(grown)


def mouth_parts(t, cx, cy, r):
    """The pocket mouth as convex parts: the pocket circle, and for each of
    the two facing cushions the strip from its nose line back CUSHION_DEPTH
    (the rubber the cap must not cover). Their union is the opening; it
    follows the cushion backs like a real cap, so it is not convex."""
    parts = [circle(cx, cy, r, 96)]
    for sgm in t["linear"]:
        x1, y1 = sgm["p1"]["x"], sgm["p1"]["y"]
        x2, y2 = sgm["p2"]["x"], sgm["p2"]["y"]
        ln = math.hypot(x2 - x1, y2 - y1)
        if ln > 0.2:
            continue                      # a main rail, not a pocket facing
        mx, my = (x1 + x2) / 2, (y1 + y2) / 2
        if math.hypot(mx - cx, my - cy) > 0.16:
            continue                      # a facing of another pocket
        nx, ny = -(y2 - y1) / ln, (x2 - x1) / ln          # into the play area
        back = CUSHION_DEPTH + 0.004
        quad = [(x1, y1), (x2, y2), (x2 - nx * back, y2 - ny * back), (x1 - nx * back, y1 - ny * back)]
        # open the cap only up to the cushions' back line: any further and the
        # edge between wood and cloth jumps sideways beside the pocket
        clipped = clip_rect(quad, t["width"] / 2 + CUSHION_DEPTH - 0.001, t["length"] / 2 + CUSHION_DEPTH - 0.001)
        if len(clipped) >= 3:
            parts.append(clipped)
    return parts


def clip_rect(poly, hx, hy):
    """Sutherland-Hodgman: convex polygon clipped to |x| <= hx, |y| <= hy."""
    def clip(pts, inside, cut):
        out = []
        for i in range(len(pts)):
            a, b = pts[i - 1], pts[i]
            ia, ib = inside(a), inside(b)
            if ib:
                if not ia:
                    out.append(cut(a, b))
                out.append(b)
            elif ia:
                out.append(cut(a, b))
        return out
    def cx(v):
        return lambda a, b: (v, a[1] + (b[1] - a[1]) * (v - a[0]) / (b[0] - a[0]))
    def cy(v):
        return lambda a, b: (a[0] + (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1]), v)
    for inside, cut in ((lambda p: p[0] <= hx, cx(hx)), (lambda p: p[0] >= -hx, cx(-hx)),
                        (lambda p: p[1] <= hy, cy(hy)), (lambda p: p[1] >= -hy, cy(-hy))):
        poly = clip(poly, inside, cut)
        if not poly:
            break
    return poly


def clip_corner(poly, far):
    """Convex polygon clipped to |x| + |y| <= far."""
    res, f = [], lambda p: abs(p[0]) + abs(p[1]) - far
    for i in range(len(poly)):
        a, b = poly[i - 1], poly[i]
        if (f(a) > 0) != (f(b) > 0):
            k = f(a) / (f(a) - f(b))
            res.append((a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k))
        if f(b) <= 0:
            res.append(b)
    return res


def union_slab(name, polys, z0, z1, mat=None):
    """One solid = boolean union of convex slabs."""
    obs = [slab(name, pl, z0, z1, mat) for pl in polys]
    base = obs[0]
    for o in obs[1:]:
        boolean(base, o, "UNION")
        remove(o)
    return base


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


def hexa(name, bot, top, mat):
    """Solid from a bottom quad and a top quad (each 4 (x, y, z), CCW from above)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    b = [bm.verts.new(p) for p in bot]
    t = [bm.verts.new(p) for p in top]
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


def slot_path(cx, cy, ix, iy, rad, over=0.0):
    """Plan of a pocket slot from cushion to cushion round the back, as (point, how far
    back 0..1): `rad` gives the half width for that, `over` starts it further in."""
    corner = abs(cy) > 0.5
    sx, sy = math.copysign(1, cx), math.copysign(1, cy) if corner else 1
    out = (sx / math.sqrt(2), sy / math.sqrt(2)) if corner else (sx, 0.0)
    perp = (-out[1], out[0])
    w = rad(0.0)
    u0 = ((iy - abs(cy)) * math.sqrt(2) - w if corner else ix - abs(cx)) - over     # the cushions' back line cuts it here
    uv = [(u0, -w)]
    for i in range(49):
        a = math.pi * i / 48
        uv.append((rad(math.sin(a)) * math.sin(a), -rad(math.sin(a)) * math.cos(a)))
    uv.append((u0, w))
    return [((cx + out[0] * u + perp[0] * v, cy + out[1] * u + perp[1] * v), u) for u, v in uv]


def sheet(name, rows, mat):
    """Surface through rows of points."""
    n = len(rows[0])
    faces = [(a * n + i, a * n + i + 1, (a + 1) * n + i + 1, (a + 1) * n + i) for a in range(len(rows) - 1) for i in range(n - 1)]
    me = bpy.data.meshes.new(name)
    me.from_pydata([p for row in rows for p in row], [], faces)
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def liner(cx, cy, top, low, back, ix, iy, z_top, mat):
    """Wall of a pocket: it widens from the cap down to the bed beside the cushions, as
    their facings do, and stays upright at the back."""
    rows = []
    for z, k in ((z_top, 0.0), (z_top * 0.5, 0.5), (0.0, 1.0), (-0.156, 1.0)):
        rows.append([(x, y, z) for (x, y), _ in slot_path(cx, cy, ix, iy, lambda b: (top + (low - top) * k) * (1.0 - b) + back * b)])
    return sheet("cup", rows, mat)


def collar_ring(cx, cy, side, back, ix, iy, z0, mat):
    """Rubber collar swept round the back of a pocket, from cushion to cushion. It dips
    into the hole, starts level with the casting and swells towards the back."""
    profile = [(-0.02, None), (-0.02, -1.0), (0.1, -0.15), (0.25, 0.55), (0.45, 1.0), (0.65, 0.95), (0.85, 0.6), (1.0, 0.0), (1.0, None)]
    rows = []
    for w, h in profile:
        row = []
        for (x, y), u in slot_path(cx, cy, ix, iy, lambda b: side + COLLAR_W[0] * w + (back - side + (COLLAR_W[1] - COLLAR_W[0]) * w) * b):
            t = min(max((u + 0.01) / (back + 0.01), 0.0), 1.0)
            swell = 0.12 + 0.88 * t * t * (3 - 2 * t)
            z = z0 - 0.004 if h is None else z0 + 0.0009 + COLLAR_H * h * swell
            row.append((x, y, z))
        rows.append(row)
    ob = sheet("Collar", rows, mat)
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    top = max(bm.faces, key=lambda f: f.calc_center_median().z)
    top.normal_update()
    if top.normal.z < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return ob


def keep_sharp(ob, seams, angle=50):
    """Weights for bevel(): every edge sharper than `angle`, except those on a seam
    (axis, distance), where two parts of the cap butt together: rounding those
    leaves a nick beside the cushion."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    layer = bm.edges.layers.float.new("bevel_weight_edge")
    for e in bm.edges:
        on_seam = any(all(abs(abs(v.co[axis]) - at) < 1e-5 for v in e.verts) for axis, at in seams)
        if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(angle) and not on_seam:
            e[layer] = 1.0
    bm.to_mesh(ob.data)
    bm.free()


def bevel(ob, width, segments=2, angle=50):
    """Small rounded edges that catch the light (angle-limited, applied)."""
    m = ob.modifiers.new("bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "WEIGHT" if "bevel_weight_edge" in ob.data.attributes else "ANGLE"
    m.angle_limit = math.radians(angle)
    m.harden_normals = True
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=m.name)


def one_material(ob, mat):
    """Boolean operands without a material leave material-less faces (white in
    the game): give the whole object a single material."""
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for poly in ob.data.polygons:
        poly.material_index = 0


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
    drops = [(p["center"]["x"], p["center"]["y"], p["radius"]) for p in t["pockets"]]
    # pocket slots: centre of the round end, SLOT numbers
    pockets = []
    for cx, cy, r in drops:
        corner = abs(cy) > 0.5
        out, top, low, back = SLOT_CORNER if corner else SLOT_SIDE
        k = out / math.sqrt(2) if corner else out
        pockets.append((math.copysign(w / 2 + k, cx), math.copysign(l / 2 + k, cy) if corner else cy, top, low, back))

    m_rail = material("BS_Black" if ARCH else "BS_Rail", (0.055, 0.055, 0.06), 0.38, 0.25)
    m_cast = material("BS_Chrome" if ARCH else "BS_Casting", (0.80, 0.81, 0.83), 0.32, 0.85)
    m_body = m_rail if STYLE == "arch" else material("BS_Side", (0.055, 0.055, 0.06), 0.38, 0.25) if ARCH else material("BS_Body", (0.90, 0.90, 0.89), 0.22)
    m_ped = material("BS_Pedestal", (0.86, 0.86, 0.85), 0.28)
    m_pocket = material("BS_Pocket", (0.015, 0.015, 0.015), 0.55)
    m_collar = material("BS_Collar", (0.015, 0.015, 0.015), 0.55)
    m_trim = material("BS_Trim", (0.8, 0.8, 0.82), 0.15, 1.0)
    m_dia = material("BS_Diamond", (0.93, 0.93, 0.95), 0.2, 0.3)

    # --- pocket cutters: union of the pocket circle and both facing strips --
    mouths = [mouth_parts(t, cx, cy, r) for cx, cy, r in drops]   # exactly the cloth hole: the wall drops straight from the cloth edge
    # only the pocket circle is grown (the liner rim shows inside it); the
    # facing strips are cut exactly, the game's cushion fills them edge to edge
    # U slot: the liner's plan, running straight toward the table; unioned with the
    # two facing strips (clipped at the cushion back line). Inside the cushion
    # rectangle the game's cushion covers the cut, so only the U shows.
    def u_parts(m, cx, cy, side, back):
        ends = [p for p, _ in slot_path(cx, cy, ix, iy, lambda b: side + (back - side) * b, 0.06)]
        return [ends] + m[1:]
    # the cap is cut wider than the liner, out to where the collar rises above it: its
    # inner edge dips below the cap
    u_sets = [u_parts(m, cx, cy, top + 0.004, back + 0.0075) for m, (cx, cy, top, low, back) in zip(mouths, pockets)]
    low_sets = [u_parts(m, cx, cy, low, back) for m, (cx, cy, top, low, back) in zip(mouths, pockets)]
    cutter = join([union_slab("cut", [us[0]] + [hull_offset(pt, 0.001) for pt in us[1:]], -1.0, 1.0) for us in u_sets], "Cutters")

    # --- rail cap: rounded frame minus play area minus pocket slots ------
    cap = slab("Cap", outline(ox, oy, 0.0, 12) if ARCH else rounded_rect(ox, oy, CORNER_R), rail_top - CAP_T, rail_top, m_rail)
    inner = slab("inner", rect(-ix, -iy, ix, iy), -1.0, 1.0)
    boolean(cap, inner, "DIFFERENCE")
    boolean(cap, cutter, "DIFFERENCE")
    # below its lip the cap is cut as wide as the liner gets, or it shows through
    under = join([union_slab("ucut", [hull_offset(us[0], 0.004)] + [hull_offset(pt, 0.001) for pt in us[1:]], -1.0, rail_top - 0.0035) for us in low_sets], "Under")
    boolean(cap, under, "DIFFERENCE")
    plates, skirts = None, None
    if ARCH:
        z = rail_top
        lip = rail_top - CAP_T
        def rim(d):
            return cut_rect(ox + d, oy + d, PLATE_CUT) if STYLE == "arch" else outline(ox, oy, -d)
        plates = loft("Plates", [(rim(0.002), z - PLATE - 0.001), (rim(0.0075), z - PLATE + 0.004), (rim(0.0075), z - 0.0045), (rim(0.0060), z - 0.0015), (rim(0.0030), z)], m_cast)
        for o in (inner, cutter, under):
            boolean(plates, o, "DIFFERENCE")
        # the shields follow the side of the table, a little in front of it
        def side(out, z):
            return outline(ox, oy, lean(z, lip) - out), z
        down = [side(0.0035, h) for h, _ in reversed(LOOK["sides"]) if SKIRT_END + 0.013 < h]
        skirts = loft("Skirts", [side(-0.004, SKIRT_END), side(0.0010, SKIRT_END + 0.004), side(0.0035, SKIRT_END + 0.012)] + down + [side(0.0035, lip), side(0.0035, z - PLATE + 0.002)], m_cast)
        core = loft("core", [side(-0.0075, SKIRT_END - 0.05)] + [side(-0.0075, h) for h, _ in reversed(LOOK["sides"]) if h > SKIRT_END] + [side(-0.0075, lip), side(-0.0075, 1.0)], None)
        boolean(skirts, core, "DIFFERENCE")
        remove(core)
    remove(under)

    # split the cap into castings (light metal) and rails (dark)
    regions = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, x1 = sorted((sx * (ix - CAST_CORNER), sx * (ox + 0.1)))
            y0, y1 = sorted((sy * (iy - CAST_CORNER), sy * (oy + 0.1)))
            regions.append(slab("reg", rect(x0, y0, x1, y1), -1.0, 1.0))
        x0, x1 = sorted((sx * (ix - 0.05), sx * (ox + 0.1)))
        regions.append(slab("reg", rect(x0, -CAST_SIDE, x1, CAST_SIDE), -1.0, 1.0))
    if ARCH:      # the plates only: under them the rail goes on
        for o in regions:
            remove(o)
        regions = []
        for sx in (-1, 1):
            for sy in (-1, 1):
                x0, x1 = sorted((sx * (ix - CAST_CORNER), sx * (ox + 0.1)))
                y0, y1 = sorted((sy * (iy - CAST_CORNER), sy * (oy + 0.1)))
                regions.append(slab("reg", rect(x0, y0, x1, y1), rail_top - PLATE, 1.0))
            clip = [(ix - 0.05, -CAST_SIDE), (ox - 0.004, -CAST_SIDE), (ox + 0.010, 0.014 - CAST_SIDE),
                    (ox + 0.010, CAST_SIDE - 0.014), (ox - 0.004, CAST_SIDE), (ix - 0.05, CAST_SIDE)]
            regions.append(slab("reg", [(sx * x, sx * y) for x, y in clip], rail_top - PLATE, 1.0))
        if "band" in LOOK:      # metal all the way round
            ring = slab("reg", rect(-9, -9, 9, 9), rail_top - PLATE, 1.0)
            hole = slab("hole", rect(LOOK["band"] - ox, LOOK["band"] - oy, ox - LOOK["band"], oy - LOOK["band"]), -2.0, 2.0)
            boolean(ring, hole, "DIFFERENCE")
            remove(hole)
            for o in regions:
                boolean(ring, o, "UNION")
                remove(o)
            regions = [ring]
    region = join(regions, "Regions")
    castings = cap.copy()
    castings.data = cap.data.copy()
    castings.name = "Castings"
    bpy.context.collection.objects.link(castings)
    castings.data.materials[0] = m_cast
    if ARCH:
        remove(castings)
        boolean(plates, region, "INTERSECT")
        shields = []
        if "post" not in LOOK:
            remove(skirts)
        for sx in (-1, 1) if "post" in LOOK else ():
            for sy in (-1, 1):
                def corner(d, z):
                    xs, ys = sorted((sx * (ix - CAST_CORNER + d), sx * (ox + 0.1))), sorted((sy * (iy - CAST_CORNER + d), sy * (oy + 0.1)))
                    return [(xs[0], ys[0], z), (xs[1], ys[0], z), (xs[1], ys[1], z), (xs[0], ys[1], z)]
                shields.append(hexa("reg", corner(SKIRT_LOW, SKIRT_END - 0.002), corner(SKIRT_TOP, rail_top), m_cast))
        if shields:
            shields = join(shields, "Shields")
            boolean(skirts, shields, "INTERSECT")
            remove(shields)
        castings = join([plates] + ([skirts] if shields else []), "Castings")
    else:
        boolean(castings, region, "INTERSECT")
    boolean(cap, region, "DIFFERENCE")
    cap.name = "Rails"
    # castings stand a hair proud of the rails, like a separate metal part
    castings.location.z += 0.0008

    # --- black rubber collar round the back of every pocket, on the casting ----
    collar = join([collar_ring(cx, cy, top, back, ix, iy, rail_top, m_collar) for cx, cy, top, _, back in pockets], "Collars")

    # --- polished metal strip round the table, under the edge of the cap ----
    trim = slab("Trim", rounded_rect(ox + 0.0025, oy + 0.0025, CORNER_R + 0.0025), rail_top - CAP_T - 0.007, rail_top - CAP_T + 0.003)
    core = slab("core", rounded_rect(ox - 0.006, oy - 0.006, CORNER_R - 0.006), -1.0, 1.0)
    boolean(trim, core, "DIFFERENCE")
    remove(core)
    if ARCH:
        remove(trim)

    # --- body: shell under the cap, hollow over the bed -----------
    body = slab("Body", rounded_rect(ox - BODY_INSET, oy - BODY_INSET, CORNER_R - BODY_INSET),
                BODY_BOTTOM, rail_top - CAP_T, m_body)
    if ARCH:
        remove(body)
        body = loft("Body", [(outline(ox, oy, BODY_INSET + d), h) for h, d in reversed(LOOK["sides"])] + [(outline(ox, oy, BODY_INSET), rail_top - CAP_T)], m_body)
    hollow = slab("hollow", rect(-ix - 0.001, -iy - 0.001, ix + 0.001, iy + 0.001), -0.04, 1.0)
    print("body faces", len(body.data.polygons))
    # the pocket openings must not break through the body's outer wall (with a
    # slim rail the side pockets reach almost to the edge): cut with the
    # cutters clipped to a 6 mm shell inside the outline (the side pockets of the
    # kernel reach to about 9 mm from the edge)
    # the body is cut 4 mm wider than the liner wall, so the black liner always
    # sits in front of it (an exactly coincident cut z-fights: white stripes)
    body_cut = join([union_slab("bcut", [hull_offset(pt, 0.004) for pt in us], -0.158 if ARCH else -1.0, 1.0) for us in low_sets], "BodyCut")
    inner_shell = BODY_INSET + 0.004   # a 4 mm wall inside the body face, which sits BODY_INSET in from the cap edge
    inside = slab("inside", outline(ox, oy, inner_shell) if ARCH else rounded_rect(ox - inner_shell, oy - inner_shell, CORNER_R - inner_shell), -2.0, 2.0)
    boolean(body_cut, inside, "INTERSECT")
    boolean(body, body_cut, "DIFFERENCE")
    remove(body_cut)
    print("body faces after pockets", len(body.data.polygons))
    boolean(body, hollow, "DIFFERENCE")
    print("body faces after hollow", len(body.data.polygons))

    # --- pocket liners: black rubber walls around each mouth; the inner 4 mm
    # stand proud of the cap as a rim, a floor closes the bottom
    cups = []
    for (cx, cy, top, low, back), (dx, dy, r) in zip(pockets, drops):
        cups.append(liner(cx, cy, top, low, back, ix - 0.001, iy - 0.001, rail_top - 0.0008, m_pocket))
        back = CORNER_DEEP / math.sqrt(2) if abs(dy) > 0.5 else 0.0
        floor = circle(dx, dy, r + 0.016) + circle(dx + math.copysign(back, dx), dy + math.copysign(back, dy), r + 0.004)
        floor = hull_offset(floor, 0.0)
        if ARCH:      # the side leans in: no farther out than the wall of the pocket
            floor = clip_rect(floor, w / 2 + SLOT_SIDE[0] + SLOT_SIDE[3] + 0.003, 9.0)
            if "cut" in LOOK and abs(dy) > 0.5:
                floor = clip_corner(floor, ox + oy - 2 * (BODY_INSET + lean(-0.157, 0.0) + 0.004) - LOOK["cut"])
        cups.append(slab("floor", floor, -0.157, -0.155, m_pocket))
    cups_ob = join(cups, "Pockets")
    remove(inside)
    # side pockets reach the thin outer wall: a black plate just in front of the
    # wall's inner face (plain slab, no boolean — a 1 mm boolean ring came out
    # empty). Outside the pocket it is buried in the body, so no clipping needed.
    plates = []
    wall_x = ox - inner_shell
    for cx, cy, r in drops:
        if abs(cy) > 0.3 or ARCH:
            continue
        sx = math.copysign(1, cx)
        x0, x1 = sorted((sx * (wall_x - 0.0015), sx * (wall_x - 0.0005)))
        plates.append(slab("plate", rect(x0, cy - r * 1.3, x1, cy + r * 1.3), -0.17, rail_top - CAP_T + 0.003))
    cups_ob = join([cups_ob] + plates, "Pockets")
    one_material(cups_ob, m_pocket)
    # --- pedestal (proportions measured on the reference model): one twisted
    # frustum — seen from the long side a trapezoid (1.15 m at the floor, 0.48 m
    # under the body), seen from the end a V (0.30 m at the floor, the full
    # width under the body) — on a thin plate a little larger than its foot.
    zt = BODY_BOTTOM - 0.002
    zb = FLOOR_Z + 0.03
    trunk = hexa("trunk",
                 [(-0.15, -0.575, zb), (0.15, -0.575, zb), (0.15, 0.575, zb), (-0.15, 0.575, zb)],
                 [(-(ix + RAIL_W - 0.04), -0.24, zt), (ix + RAIL_W - 0.04, -0.24, zt),
                  (ix + RAIL_W - 0.04, 0.24, zt), (-(ix + RAIL_W - 0.04), 0.24, zt)], m_ped)
    plate = slab("Plate", rounded_rect(0.17, 0.595, 0.03), FLOOR_Z + 0.006, zb, m_ped)
    bevel(plate, 0.008, 3, 40)
    parts = [trunk, plate]
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(slab("foot", circle(sx * 0.12, sy * 0.53, 0.025, 20), FLOOR_Z, FLOOR_Z + 0.006, m_pocket))
    pedestal = join(parts, "Pedestal")
    if ARCH:
        remove(pedestal)
        pedestal = BASES[STYLE](m_body, m_pocket, m_cast)

    # --- diamonds inlaid in the rail caps -----------------------------------
    dias = []
    mid_x = ix + RAIL_W * 0.385
    mid_y = iy + RAIL_W * 0.385
    def diamond(x, y, along_y):
        if ARCH:          # round sights
            dias.append(slab("dia", circle(x, y, 0.0042, 20), rail_top - 0.002, rail_top + 0.0004))
            return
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

    for o in (cutter, region, hollow):
        remove(o)
    for o, mt in ((cap, m_rail), (castings, m_cast), (body, m_body)) + (() if ARCH else ((trim, m_trim),)):
        one_material(o, mt)
    # beside the liner's ends the cut through the body can be seen from the table: black too
    body.data.materials.append(m_pocket)
    black, count = len(body.data.materials) - 1, 0
    for f in body.data.polygons:
        x, y, _ = f.center
        within = abs(x) < ox - BODY_INSET - 0.003 - (TAPER if ARCH else 0.0) and abs(y) < oy - BODY_INSET - 0.003 - (TAPER if ARCH else 0.0)   # not the outer wall
        if "cut" in LOOK and abs(x) + abs(y) > ox + oy - LOOK["cut"] - 2 * (BODY_INSET + 0.003 + TAPER):
            within = False
        if within and abs(f.normal.z) < 0.5 and any(math.hypot(x - dx, y - dy) < 0.1 for dx, dy, _ in drops):
            f.material_index = black
            count += 1
    print("black faces", count)
    seams = [(0, ix - CAST_CORNER), (1, iy - CAST_CORNER), (1, CAST_SIDE)]
    for o in (cap,) if ARCH else (cap, castings):
        keep_sharp(o, seams)
    for o, w in ((cap, 0.005),) if ARCH else ((cap, 0.003), (castings, 0.003), (body, 0.0015), (trim, 0.0045)):
        bevel(o, w, 5 if w == 0.0045 else 2)
    # flat tops stay flat: smooth-by-angle over the big boolean n-gons of the
    # rails/castings streaks the light; their bevels carry hardened normals
    for o in (body, cups_ob, pedestal, collar) + ((castings,) if ARCH else ()):
        smooth(o)

    remove(inner)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("exported", OUT, [o.name for o in bpy.context.scene.objects])


main()
