# Copyright (c) 2026 Bida Sim fork authors.
#
# plastic.py — the moulded plastic furniture of every pavement in Vietnam, made from scratch: a
# stool, an armchair with a woven back, a table. No maker's label. For street.py, with the
# collector of hall_kit.py. Metres; each stands on z with its middle at x, y, turned by a.
import math

from mathutils import Matrix, Vector

V = Vector


def placed(x, y, a, z=0.0):
    r = Matrix.Rotation(a, 3, "Z")
    return r, lambda *p: V((x, y, z)) + r @ V(p)


def shell(b, at, mat, top, foot, high, leg, spring, arch, bend, corner, edge, thick=0.009, fine=1):
    """One moulded piece on four legs: walls that lean out from `top` to `foot` (half sizes), each
    with an opening as high as `arch`, straight up to `spring`; `leg`: how wide a leg is next to
    it, above and below; `bend`: 2 a round opening, more: a squarer one; `edge`: the round shoulder."""
    half = lambda i, z: foot[i] + (top[i] - foot[i]) * min(z / (high - edge), 1.0) + 0.007 * max(0.0, 1 - z / 0.022)
    wide = lambda z: leg[1] + (leg[0] - leg[1]) * min(z / spring, 1.0)

    def opening(i, z):
        if z >= arch - 1e-6:
            return 0.0
        k = max(0.0, (z - spring) / (arch - spring))
        return (half(i, z) - wide(z)) * (1 - k ** bend) ** (1 / bend)

    steps = 6 * fine
    rows = [0.0, 0.022, spring * 0.5, spring] + [spring + (arch - spring) * math.sin(math.pi / 2 * k / steps) for k in range(1, steps + 1)]
    rows = [(z, 0.0) for z in rows] + [(high - edge, 0.0)]
    rows += [(high - edge + edge * math.sin(math.pi / 2 * k / 4), edge * (1 - math.cos(math.pi / 2 * k / 4))) for k in range(1, 5)]

    def line(z, inset):
        """Round one corner, from the middle of one wall to the middle of the next."""
        hx, hy = half(0, z) - inset, half(1, z) - inset
        ex, ey, c = opening(0, z), opening(1, z), max(min(corner, wide(min(z, spring)) - 0.008) - inset * 0.6, 0.004)
        pts = [(ex, hy), (max((ex + hx - c) / 2, ex), hy)]
        pts += [(hx - c + c * math.sin(math.pi / 2 * k / 4), hy - c + c * math.cos(math.pi / 2 * k / 4)) for k in range(5)]
        return pts + [(hx, max((ey + hy - c) / 2, ey)), (hx, ey)]

    for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        def quad(q):
            b.face(q if sx * sy > 0 else q[::-1], mat, smooth=True)
        out = [[at(sx * px, sy * py, z) for px, py in line(z, i)] for z, i in rows]
        into = [[at(sx * px, sy * py, min(z, high - thick)) for px, py in line(z, i + thick)] for z, i in rows[:-3]]
        n = len(out[0])
        for k in range(len(rows) - 1):
            for j in range(n - 1):
                quad([out[k][j], out[k + 1][j], out[k + 1][j + 1], out[k][j + 1]])
        for k in range(len(into) - 1):
            for j in range(n - 1):
                quad([into[k][j + 1], into[k + 1][j + 1], into[k + 1][j], into[k][j]])
            if rows[k][0] < arch - 1e-6:                   # the lip of the opening
                # (its corners its own, a hair off: else the walls would be shaded round into it)
                lip = lambda p, q: p.lerp(q, -0.06)
                for j, way in ((0, 1), (-1, -1)):
                    i0, i1, o0, o1 = into[k][j], into[k + 1][j], out[k][j], out[k + 1][j]
                    quad([lip(i0, o0), lip(i1, o1), lip(o1, i1), lip(o0, i0)][::way])
        for j in range(n - 1):
            quad([into[0][j], out[0][j], out[0][j + 1], into[0][j + 1]])
        mid = at(0, 0, high)
        quad([mid] + out[-1][::-1])
        quad([at(0, 0, high - thick)] + into[-1])
    return half


def rail(b, pts, across, wide, deep, mat, closed=True):
    """A moulded strip along `pts`; `across`: which way its breadth lies at each; rounded edges."""
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = across[i] - d * across[i].dot(d)
        u.normalize()
        n = d.cross(u)
        w, t = wide[i] / 2, deep / 2
        rings.append([p + u * w * c + n * t * s for c, s in ((-1, -0.3), (-0.82, -1), (0.82, -1), (1, -0.3), (1, 0.3), (0.82, 1), (-0.82, 1), (-1, 0.3))])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(8):
            b.face([r0[k], r0[(k + 1) % 8], r1[(k + 1) % 8], r1[k]], mat, smooth=True)
    if closed:
        b.face(rings[0][::-1], mat)
        b.face(rings[-1], mat)


def stool(b, x, y, a, mat, z=0.0, seat=True):
    r, at = placed(x, y, a, z)
    high = 0.43
    half = shell(b, at, mat, (0.148, 0.148), (0.188, 0.188), high, (0.040, 0.046), 0.20, 0.345, 2.3, 0.032, 0.020)
    for i, s in ((0, -1), (0, 1), (1, -1), (1, 1)):        # the bars that tie its legs
        h = half(i, 0.105) - 0.008
        w = h - 0.030
        mid = at(s * h, 0, 0.105) if i == 0 else at(0, s * h, 0.105)
        b.box(mid, (0.010, 2 * w, 0.036) if i == 0 else (2 * w, 0.010, 0.036), mat, r, cut=0.12)
    if not seat:
        return
    # the seat: a sunk field of slanting ribs with a hole for a finger
    q, deep, n = 0.108, 0.0022, 13
    # (its floor in strips from rib to rib: a corner hidden under a rib would be baked black)
    floor = lambda *pts: b.face([at(px, py, high + 0.001) for px, py in pts], mat)
    before = None
    for k in range(n):
        c = (k - (n - 1) / 2) * 2 * 2 * q / (n + 0.6)      # the line px + py = c, clipped to the field
        lo, hi = max(-q, c - q), min(q, c + q)
        p0, p1, w = V((lo, c - lo, 0)), V((hi, c - hi, 0)), V((0.0042, 0.0042, 0))
        if before is None:
            floor((-q, -q), (p1 - w).xy, (p0 - w).xy)
        else:
            floor(before[0], before[1], (p1 - w).xy, (p0 - w).xy)
        before = (p0 + w).xy, (p1 + w).xy
        parts = [(p0, p1)]
        d = abs(c) / math.sqrt(2)
        if d < 0.022:                                      # it goes round the hole
            m, run = V((c / 2, c / 2, 0)), V((1, -1, 0)).normalized() * math.sqrt(0.026 ** 2 - d ** 2)
            parts = [(p0, m - run), (m + run, p1)]
            floor((m - run - w).xy, (m + run - w).xy, (m + run + w).xy, (m - run + w).xy)
        for e0, e1 in parts:
            base, crest = high + 0.001, high + 0.001 + deep * 1.6
            f = [at(*(e0 - w).xy, base), at(*(e1 - w).xy, base), at(*(e1).xy, crest), at(*(e0).xy, crest)]
            g = [at(*(e0).xy, crest), at(*(e1).xy, crest), at(*(e1 + w).xy, base), at(*(e0 + w).xy, base)]
            b.face(f, mat)
            b.face(g, mat)
            b.face([f[2], f[1], g[2]], mat)
            b.face([f[0], f[3], g[3]], mat)
    floor(before[0], before[1], (q, q))
    ring = lambda q0, h: [at(1.25 * q0 * math.cos(math.tau * i / 14), q0 * math.sin(math.tau * i / 14), high + h) for i in range(14)]
    o, c = ring(0.0195, 0.0014), ring(0.0150, 0.0040)
    for i in range(14):
        b.face([o[i], o[(i + 1) % 14], c[(i + 1) % 14], c[i]], mat, smooth=True)
    b.face(ring(0.0150, 0.0038), "cord")


def table(b, x, y, a, mat, high=0.66, top=(0.315, 0.455)):
    """Its long side along y."""
    r, at = placed(x, y, a)
    shell(b, at, mat, top, (top[0] + 0.012, top[1] + 0.012), high, (0.060, 0.056), high - 0.19, high - 0.085, 4.0, 0.050, 0.022)
    w, d = top[0] - 0.050, top[1] - 0.050                  # a border, and the top a step higher
    b.box(at(0, 0, high + 0.0015), (2 * w, 2 * d, 0.003), mat, r, "-z", cut=0.07)


def armchair(b, x, y, a, mat):
    """Looks along +y."""
    r, at = placed(x, y, a)
    turn = lambda *p: r @ V(p)
    seat = 0.415
    # one moulded line: up a front leg, back along the arm, over the back, and down again
    half = [(0.262, 0.245, 0.0), (0.255, 0.225, 0.20), (0.250, 0.212, 0.40), (0.250, 0.205, 0.52), (0.251, 0.185, 0.595), (0.254, 0.140, 0.628), (0.257, 0.060, 0.640),
            (0.258, -0.040, 0.650), (0.254, -0.130, 0.680), (0.240, -0.195, 0.730), (0.212, -0.235, 0.785), (0.165, -0.258, 0.830), (0.090, -0.270, 0.858), (0.0, -0.274, 0.866)]
    lie = [(0.35, -1, 0)] * 4 + [(0.6, -0.8, -0.5), (1, -0.15, 0), (1, 0, 0), (1, 0.0, 0), (1, 0.1, 0.25), (0.9, 0.0, 0.7), (0.65, -0.05, 1), (0.35, -0.1, 1), (0.15, -0.15, 1), (0, -0.2, 1)]
    wide = [0.052, 0.058, 0.060, 0.058, 0.056, 0.060, 0.064, 0.062, 0.058, 0.054, 0.052, 0.050, 0.050, 0.050]
    mirror = lambda p: (-p[0], p[1], p[2])
    line = half + [mirror(p) for p in half[-2::-1]]
    ways = lie + [mirror(p) for p in lie[-2::-1]]
    rail(b, [at(*p) for p in line], [turn(*p) for p in ways], wide + wide[-2::-1], 0.022, mat)
    for s in (-1, 1):                                      # the legs behind
        rail(b, [at(s * 0.250, -0.300, 0), at(s * 0.235, -0.255, 0.20), at(s * 0.222, -0.215, seat), at(s * 0.236, -0.205, 0.56), at(s * 0.252, -0.135, 0.672)],
            [turn(s, -0.5, 0)] * 5, [0.050, 0.055, 0.058, 0.040, 0.030], 0.020, mat)
    # the seat: dished, with slots, and an apron round it
    n = 8
    sx = lambda u, v: (0.232 - 0.022 * v) * u
    sy = lambda v: 0.215 - 0.420 * v
    sz = lambda u, v: seat - 0.016 * math.sin(math.pi * min(v * 1.05, 1)) * (1 - u * u) - 0.012 * max(0, 0.15 - v) / 0.15
    for i in range(n):
        for j in range(n):
            c = [(-1 + 2 * (i + p) / n, (j + q) / n) for p, q in ((0, 1), (1, 1), (1, 0), (0, 0))]
            f = [at(sx(u, v), sy(v), sz(u, v)) for u, v in c]
            b.face(f, mat, smooth=True)
            b.face([p - V((0, 0, 0.008)) for p in f[::-1]], mat, smooth=True)
    for row in range(3):
        for k in range(9):
            u, v = -0.72 + 0.18 * k, 0.30 + 0.20 * row
            f = [(u - 0.020, v - 0.065), (u - 0.020, v + 0.065), (u + 0.020, v + 0.065), (u + 0.020, v - 0.065)]
            b.face([at(sx(p, q), sy(q), sz(p, q) + 0.0012) for p, q in f], "cord")
    rim = [(-1, 1), (-1, 0.5), (-1, 0), (-0.5, 0), (0, 0), (0.5, 0), (1, 0), (1, 0.5), (1, 1), (0, 1), (-1, 1)]
    for (u0, v0), (u1, v1) in zip(rim, rim[1:]):
        p, q = at(sx(u0, v0), sy(v0), sz(u0, v0)), at(sx(u1, v1), sy(v1), sz(u1, v1))
        d = V((0, 0, 0.045))
        b.face([p, q, q - d, p - d], mat)
        k = (at(0, 0, seat) - (p + q) / 2)
        k = V((k.x, k.y, 0)).normalized() * 0.006
        b.face([p - d + k, q - d + k, q + k, p + k], mat)
        b.face([p - d, q - d, q - d + k, p - d + k], mat)
    # the back: a woven field between two uprights, wider above
    def back(u, t):
        z = 0.425 + t * (0.440 - 0.040 * u * u)
        return V(at((0.098 + 0.062 * t) * u, -0.205 - 0.068 * t ** 0.8 - 0.012 * (1 - u * u), z))
    side = turn(1, 0, 0)
    for s in (-1, 1):
        rail(b, [back(s, k / 6) for k in range(7)], [side] * 7, [0.026] * 7, 0.016, mat)
    rail(b, [back(-1 + k / 2, 0.06) for k in range(5)], [turn(0, 0, 1)] * 5, [0.045] * 5, 0.014, mat)
    face, up = turn(0, 1, 0), V((0, 0, 1))
    def strip(line, w, lift):
        for p, q in zip(line, line[1:]):
            d = (q - p).normalized().cross(face).normalized() * w / 2
            e = face * lift
            f = [p + d + e, q + d - e, q - d - e, p - d + e]
            b.face(f, mat)
            b.face([v - face * 0.0006 for v in f[::-1]], mat)
    for i in range(1, 12):                                 # (their corners between the crossings, where there is light)
        strip([back(-1 + i / 6, 0.06 + 0.05 * k) for k in range(20)], 0.0115, 0.0014)
    for k in range(18):
        strip([back(max(-1, min(1, -1 + (i - 0.5) / 6)), 0.085 + 0.05 * k) for i in range(14)], 0.0095, -0.0014)
