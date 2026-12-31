# Copyright (c) 2026 Bida Sim fork authors.
#
# motorbike.py — a small step-through motorbike of no particular make, for street.py.
# Along x, the front wheel at +x, standing on z = 0. Metres.
import math

from mathutils import Matrix, Vector

TAU = math.tau
V = Vector
AXLE, WHEEL = 0.285, 0.60          # height of the axles, and how far they are from the middle


def spline(rows, sub):
    """Rows of numbers with `sub` steps between each two, smoothly (Catmull-Rom)."""
    out = []
    for i in range(len(rows) - 1):
        p = [rows[max(i - 1, 0)], rows[i], rows[i + 1], rows[min(i + 2, len(rows) - 1)]]
        for k in range(sub):
            t = k / sub
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(*p)))
    return out + [tuple(rows[-1])]


class Bike:
    def __init__(self, b, x, y, z, turn, paint, lean=-6.0):
        self.b, self.paint = b, paint
        r = Matrix.Rotation(turn, 3, "Z") @ Matrix.Rotation(math.radians(lean), 3, "X")
        self.at = lambda *p: V((x, y, z)) + r @ V(p)
        self.wheels()
        self.engine()
        self.body()
        self.front()

    # ---- pieces
    def loft(self, rows, mat, n=14, sub=3, box=0.75):
        """A skin around x: rows of x, z, half width, half height. `box`: 1 round, less: squarer."""
        rings = []
        for x, z, w, h in spline(rows, sub):
            f = lambda c: math.copysign(abs(c) ** box, c)
            rings.append([self.at(x, max(w, 0.002) * f(math.cos(TAU * i / n)), z + max(h, 0.002) * f(math.sin(TAU * i / n))) for i in range(n)])
        flip = rows[-1][0] < rows[0][0]
        for p, q in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                face = [p[i], p[j], q[j], q[i]]
                self.b.face(face[::-1] if flip else face, mat, smooth=True)
        self.b.face(rings[0][::-1] if flip else rings[0], mat)
        self.b.face(rings[-1] if flip else rings[-1][::-1], mat)

    def pipe(self, points, r, mat, sides=8, sub=4, caps=True):
        pts = [self.at(*p) for p in spline(points, sub)] if len(points) > 2 else [self.at(*p) for p in points]
        for i, (p, q) in enumerate(zip(pts, pts[1:])):
            self.b.tube(p, q, r, mat, sides, caps=caps and i in (0, len(pts) - 2))

    def disc(self, x, y, z, r, wide, mat, r2=None, n=20):
        self.b.tube(self.at(x, y - wide / 2, z), self.at(x, y + wide / 2, z), r, mat, n, caps=True, r2=r2)

    def arc(self, x, r, a0, a1, wide, mat, drop=0.022, n=16):
        """A mudguard: a strip around a wheel, its sides turned down."""
        prev = None
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            w = wide * (0.72 + 0.28 * math.sin(math.pi * min(max(i / n, 0.08), 0.92)))
            row = [(e * w, r - drop * abs(e) ** 2.5) for e in (-1.0, -0.8, -0.45, 0.0, 0.45, 0.8, 1.0)]
            ring = [self.at(x + math.cos(a) * q, y, AXLE + math.sin(a) * q) for y, q in row]
            inner = [self.at(x + math.cos(a) * (q - 0.004), y, AXLE + math.sin(a) * (q - 0.004)) for y, q in row]
            if prev:
                for k in range(6):
                    self.b.face([prev[0][k], ring[k], ring[k + 1], prev[0][k + 1]][::-1], mat, smooth=True)
                    self.b.face([prev[1][k], inner[k], inner[k + 1], prev[1][k + 1]], "cord", smooth=True)
            prev = (ring, inner)

    # ---- the whole
    def wheels(self):
        for x in (-WHEEL, WHEEL):
            n, m = 32, 10
            for i in range(n):
                t0, t1 = TAU * i / n, TAU * (i + 1) / n
                for k in range(m):
                    p = lambda t, u: self.at(x + math.cos(t) * (0.243 + 0.040 * math.cos(u)), 0.036 * math.sin(u), AXLE + math.sin(t) * (0.243 + 0.040 * math.cos(u)))
                    u0, u1 = TAU * k / m, TAU * (k + 1) / m
                    self.b.face([p(t0, u0), p(t0, u1), p(t1, u1), p(t1, u0)][::-1], "cord", smooth=True)
                for r0, y0, r1, y1 in ((0.224, -0.026, 0.202, -0.018), (0.202, -0.018, 0.202, 0.018), (0.202, 0.018, 0.224, 0.026)):      # the rim
                    p = lambda t, r, y: self.at(x + math.cos(t) * r, y, AXLE + math.sin(t) * r)
                    q = [p(t0, r0, y0), p(t0, r1, y1), p(t1, r1, y1), p(t1, r0, y0)]
                    self.b.face(q, "steel", smooth=True)
                    self.b.face([v for v in q[::-1]], "steel", smooth=True)
            for i in range(28):            # spokes, crossing
                t, s = TAU * i / 28, 1 if i % 2 else -1
                o = t + s * 0.55 * (1 if i % 4 < 2 else -1)
                self.b.tube(self.at(x + math.cos(o) * 0.058, s * 0.034, AXLE + math.sin(o) * 0.058), self.at(x + math.cos(t) * 0.204, 0, AXLE + math.sin(t) * 0.204), 0.0022, "steel", 4)
            self.disc(x, 0, AXLE, 0.066, 0.092, "steel")
            self.disc(x, 0, AXLE, 0.050, 0.120, "iron")
            self.disc(x, 0, AXLE, 0.012, 0.200, "steel", n=8)
        self.arc(WHEEL, 0.318, -8, 158, 0.058, self.paint)
        self.arc(-WHEEL, 0.330, 25, 188, 0.066, "cord")

    def engine(self):
        at, b = self.at, self.b
        self.loft([(-0.20, 0.31, 0.07, 0.07), (-0.10, 0.31, 0.10, 0.11), (0.04, 0.30, 0.10, 0.11), (0.13, 0.31, 0.065, 0.07)], "steel", box=0.6)
        for s, r in ((-1, 0.098), (1, 0.090)):                 # the round covers
            self.disc(-0.045, s * 0.105, 0.305, r, 0.03, "steel")
            self.disc(-0.045, s * 0.122, 0.305, r * 0.72, 0.012, "iron")
            self.disc(0.055, s * 0.100, 0.290, 0.052, 0.03, "steel")
        for i in range(8):                 # the cylinder lies forward, ribbed
            self.loft([(0.125 + i * 0.018, 0.325 + i * 0.002, 0.066, 0.060), (0.132 + i * 0.018, 0.325 + i * 0.002, 0.066, 0.060)], "steel" if i % 2 else "iron", n=12, sub=1, box=0.45)
        self.loft([(0.265, 0.342, 0.055, 0.052), (0.31, 0.346, 0.050, 0.046), (0.325, 0.346, 0.030, 0.030)], "steel", box=0.55)
        self.pipe([(0.28, -0.03, 0.30), (0.27, -0.07, 0.215), (0.12, -0.115, 0.150), (-0.16, -0.135, 0.165), (-0.30, -0.14, 0.205)], 0.0145, "steel")
        b.tube(at(-0.28, -0.142, 0.200), at(-0.40, -0.146, 0.225), 0.020, "steel", 14, r2=0.042)
        b.tube(at(-0.40, -0.146, 0.225), at(-0.88, -0.156, 0.325), 0.042, "steel", 14, 0.16, r2=0.046)
        b.tube(at(-0.88, -0.156, 0.325), at(-0.91, -0.157, 0.331), 0.046, "iron", 14, caps=True, r2=0.030)
        # the chain in its case, the arm of the rear wheel, two dampers with their springs
        self.loft([(-0.02, 0.315, 0.013, 0.052), (-0.12, 0.31, 0.015, 0.060), (-0.45, 0.292, 0.015, 0.052), (-0.60, 0.285, 0.015, 0.060), (-0.66, 0.285, 0.013, 0.035)], self.paint, n=12)
        for s in (-1, 1):
            self.pipe([(-0.16, s * 0.085, 0.33), (-0.62, s * 0.085, AXLE)], 0.016, "iron")
            top, low = at(-0.505, s * 0.118, 0.655), at(-0.60, s * 0.108, 0.300)
            b.tube(low, top, 0.010, "steel", 8)
            b.tube(low.lerp(top, 0.60), top, 0.027, self.paint, 12, caps=True)
            for i in range(9):
                p = low.lerp(top, 0.12 + i * 0.054)
                b.tube(p, p.lerp(top, 0.035), 0.025, "steel", 12, caps=True)
        # rests for the feet, a side stand, the lever of the gears
        for x, w, z in ((0.10, 0.27, 0.235), (-0.27, 0.24, 0.300)):
            for s in (-1, 1):
                self.pipe([(x, s * 0.08, z), (x, s * w, z)], 0.008, "iron")
                self.pipe([(x, s * (w - 0.09), z + 0.004), (x, s * w, z + 0.004)], 0.018, "cord")
        self.pipe([(0.20, 0.135, 0.245), (0.05, 0.135, 0.255), (-0.10, 0.135, 0.235)], 0.007, "steel")
        for x in (0.21, -0.11):
            b.box(at(x, 0.145, 0.247), (0.05, 0.05, 0.014), "cord", (at(1, 0, 0) - at(0, 0, 0)).to_track_quat("X", "Z").to_matrix())
        self.pipe([(-0.02, -0.09, 0.21), (-0.09, -0.21, 0.020)], 0.010, "iron")

    def body(self):
        # the spine that one steps over, and the frame down to the engine
        self.loft([(0.40, 0.700, 0.040, 0.070), (0.31, 0.595, 0.048, 0.062), (0.20, 0.515, 0.055, 0.055), (0.06, 0.485, 0.062, 0.060), (-0.08, 0.505, 0.075, 0.080)], self.paint)
        self.loft([(-0.02, 0.44, 0.045, 0.07), (-0.14, 0.41, 0.050, 0.09), (-0.24, 0.42, 0.045, 0.08)], "iron")
        # the tail, slender towards the lamp
        self.loft([(0.015, 0.560, 0.050, 0.050), (-0.05, 0.575, 0.090, 0.088), (-0.18, 0.590, 0.122, 0.098), (-0.38, 0.625, 0.130, 0.084), (-0.60, 0.665, 0.118, 0.064),
            (-0.80, 0.700, 0.088, 0.046), (-0.90, 0.712, 0.050, 0.030)], self.paint, n=18)
        for s in (-1, 1):                  # side covers, cream, with a line of steel over them
            rows = spline([(-0.05, 0.490, 0.020), (-0.12, 0.480, 0.070), (-0.26, 0.492, 0.082), (-0.38, 0.530, 0.052), (-0.44, 0.555, 0.012)], 3)
            for (x0, z0, h0), (x1, z1, h1) in zip(rows, rows[1:]):
                y = lambda x: s * (0.120 - 0.45 * (x + 0.24) ** 2)
                q = [self.at(x0, y(x0), z0 - h0), self.at(x1, y(x1), z1 - h1), self.at(x1, y(x1), z1 + h1), self.at(x0, y(x0), z0 + h0)]
                self.b.face(q if s > 0 else q[::-1], "cream", smooth=True)
                self.b.face([v + (self.at(0, -s * 0.006, 0) - self.at(0, 0, 0)) for v in (q[::-1] if s > 0 else q)], "iron", smooth=True)
        # the long seat: a cushion with a step for the one behind
        self.loft([(0.045, 0.668, 0.045, 0.018), (0.00, 0.690, 0.085, 0.036), (-0.10, 0.706, 0.112, 0.046), (-0.26, 0.710, 0.122, 0.046), (-0.40, 0.728, 0.122, 0.050), (-0.58, 0.752, 0.110, 0.046),
            (-0.70, 0.766, 0.080, 0.032), (-0.735, 0.768, 0.045, 0.014)], "cord", n=18, box=0.62)
        self.pipe([(-0.44, 0.128, 0.700), (-0.68, 0.125, 0.775), (-0.86, 0.085, 0.800), (-0.89, 0.0, 0.803), (-0.86, -0.085, 0.800), (-0.68, -0.125, 0.775), (-0.44, -0.128, 0.700)], 0.0095, "steel")
        # rear lamp, its two winkers, the plate
        self.loft([(-0.885, 0.690, 0.060, 0.034), (-0.915, 0.688, 0.056, 0.030), (-0.930, 0.688, 0.045, 0.022)], "red", box=0.5)
        for s in (-1, 1):
            self.pipe([(-0.84, s * 0.05, 0.655), (-0.84, s * 0.135, 0.655)], 0.008, "steel")
            self.b.tube(self.at(-0.815, s * 0.150, 0.655), self.at(-0.870, s * 0.150, 0.655), 0.026, "amber", 12, caps=True, r2=0.022)
        q = [self.at(-0.925, y, z) for y, z in ((-0.095, 0.455), (0.095, 0.455), (0.095, 0.595), (-0.095, 0.595))]
        self.b.face(q[::-1], "cream")
        self.b.face([v + (self.at(0.006, 0, 0) - self.at(0, 0, 0)) for v in q], "iron")

    def front(self):
        at, b = self.at, self.b
        # the leg shield: paint in front, cream behind, curling back at its sides
        rows = spline([(0.435, 0.860, 0.085), (0.420, 0.780, 0.135), (0.385, 0.660, 0.190), (0.345, 0.520, 0.222), (0.290, 0.390, 0.218), (0.215, 0.285, 0.175), (0.165, 0.245, 0.120)], 3)
        m = 12
        skin = lambda x, z, w, u, k: at(x - 0.105 * abs(u) ** 2.2 * (w / 0.22) - k, w * u, z)
        for p, q in zip(rows, rows[1:]):
            for i in range(m):
                u0, u1 = -1 + 2 * i / m, -1 + 2 * (i + 1) / m
                if p[1] < 0.42 and abs(u0 + u1) < 0.55:
                    continue               # open in the middle, for the engine
                f = [skin(*p, u0, 0), skin(*q, u0, 0), skin(*q, u1, 0), skin(*p, u1, 0)]
                b.face(f, self.paint, smooth=True)
                g = [skin(*p, u0, 0.007), skin(*q, u0, 0.007), skin(*q, u1, 0.007), skin(*p, u1, 0.007)]
                b.face(g[::-1], "cream", smooth=True)
            for u in (-1, 1):              # its edge
                b.tube(skin(*p, u, 0.003), skin(*q, u, 0.003), 0.006, "steel", 6)
        # the fork
        for s in (-1, 1):
            b.tube(at(WHEEL, s * 0.070, AXLE), at(0.505, s * 0.070, 0.550), 0.021, "steel", 12, caps=True)
            b.tube(at(0.505, s * 0.070, 0.550), at(0.435, s * 0.066, 0.745), 0.027, self.paint, 12, caps=True)
        self.loft([(0.500, 0.700, 0.080, 0.030), (0.440, 0.745, 0.090, 0.045), (0.385, 0.760, 0.060, 0.040)], self.paint)
        self.pipe([(0.44, 0, 0.74), (0.395, 0, 0.93)], 0.030, "iron")
        # the head: lamp, dial, bars
        self.loft([(0.505, 0.930, 0.080, 0.076), (0.480, 0.932, 0.093, 0.088), (0.420, 0.942, 0.098, 0.084), (0.355, 0.955, 0.082, 0.058), (0.310, 0.960, 0.045, 0.028)], self.paint, n=18, box=0.9)
        b.tube(at(0.500, 0, 0.930), at(0.520, 0, 0.930), 0.080, "steel", 24, caps=True, r2=0.074)
        b.tube(at(0.520, 0, 0.930), at(0.532, 0, 0.930), 0.068, "cream", 24, caps=True, r2=0.050)
        b.tube(at(0.385, 0, 1.020), at(0.372, 0, 1.040), 0.043, "iron", 18, caps=True)
        b.tube(at(0.372, 0, 1.040), at(0.371, 0, 1.042), 0.036, "cream", 18, caps=True)
        for s in (-1, 1):
            self.pipe([(0.390, s * 0.06, 0.965), (0.375, s * 0.18, 0.990), (0.320, s * 0.335, 0.985)], 0.011, "steel")
            self.pipe([(0.350, s * 0.245, 0.989), (0.320, s * 0.340, 0.985)], 0.0185, "cord", 10)
            self.pipe([(0.375, s * 0.200, 0.985), (0.400, s * 0.245, 0.975), (0.375, s * 0.340, 0.965)], 0.006, "steel", 6)
            self.pipe([(0.365, s * 0.205, 1.000), (0.370, s * 0.255, 1.110), (0.365, s * 0.285, 1.165)], 0.005, "steel", 6)
            b.tube(at(0.378, s * 0.295, 1.200), at(0.362, s * 0.295, 1.200), 0.050, "iron", 20, caps=True, r2=0.052)
            b.tube(at(0.362, s * 0.295, 1.200), at(0.360, s * 0.295, 1.200), 0.046, "steel", 20, caps=True)
            self.pipe([(0.450, s * 0.080, 0.850), (0.450, s * 0.135, 0.850)], 0.008, "steel")
            b.tube(at(0.425, s * 0.150, 0.850), at(0.478, s * 0.150, 0.850), 0.022, "amber", 12, caps=True, r2=0.027)


def helmet(bike, mat):
    """Left on the seat."""
    n, m = 20, 7
    p = lambda i, k: bike.at(-0.24 + math.cos(TAU * i / n) * 0.135 * math.cos(k / m * math.pi / 2), math.sin(TAU * i / n) * 0.112 * math.cos(k / m * math.pi / 2), 0.752 + 0.130 * math.sin(k / m * math.pi / 2))
    for k in range(m):
        for i in range(n):
            q = [p(i, k), p(i + 1, k), p(i + 1, k + 1), p(i, k + 1)]
            bike.b.face(q[:3] if k == m - 1 else q, mat if k else "cord", smooth=True)
    bike.loft([(-0.06, 0.758, 0.03, 0.006), (-0.10, 0.764, 0.085, 0.007), (-0.14, 0.768, 0.10, 0.007)], "cord")
