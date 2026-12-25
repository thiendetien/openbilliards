# Copyright (c) 2026 Bida Sim fork authors.
#
# red_arena.gd — the second hall: an eight-sided red floor with bands round the
# table, a padded blue barrier lit at its foot, score screens, two armchairs, a
# trophy, a truss rig over the lamp and steep empty stands with tunnels.
# Built side by side: side 0 looks along +x, then on round by 45°. In a side's own
# frame s runs along it, d outwards from the barrier line or the front of the stands.
class_name RedArena
extends Node3D

const RING := Vector3(4.4, 5.4, 2.2)       # barrier: half size x, z, corner cut [m]
const STANDS := Vector3(7.5, 8.5, 3.4)     # front of the stands
const GATE := 1.1                          # half width of the way in through the barrier (+z)
const WAY_IN := 2                          # the side it is in
const TUNNEL := 0.95                       # half width of the tunnels under the stands
const TIERS := 6
const TUNNEL_TIERS := 4                    # tiers the tunnel cuts through
const TIER_DEPTH := 0.80
const TIER_RISE := 0.42
const FIRST := 0.35                        # floor of the first tier
const FRONT := 0.95                        # wall in front of it
const SEAT_PITCH := 0.56
const WALL_TOP := 6.8
const RIG := 3.25                          # bottom of the truss above the floor
const HIDE_RIG := 2.75                     # a camera higher than this looks through it

const NAVY := Color(0.10, 0.22, 0.38)
const CREAM := Color(0.80, 0.78, 0.76)
const DARK := Color(0.22, 0.21, 0.22)
const ORANGE := Color(0.62, 0.34, 0.24)
# across the barrier, from its inner foot over the padded top to the outer foot: d, height, paint of the piece up to the next
const PROFILE := [
	[0.02, 0.0, Color(1.0, 0.98, 0.94)], [0.02, 0.05, CREAM], [0.02, 0.52, NAVY], [-0.05, 0.54, NAVY],
	[-0.05, 0.68, NAVY], [0.02, 0.80, NAVY], [0.12, 0.85, NAVY], [0.40, 0.85, NAVY], [0.47, 0.80, NAVY],
	[0.47, 0.34, Color(0.30, 0.13, 0.12)], [0.45, 0.32, Color(0.30, 0.13, 0.12)], [0.45, 0.0, CREAM],
]
const BALLS := ["f2b90f", "1c4fa8", "c8202a", "e87fa0", "e8671b", "0d6b45", "7a3b1e", "3c3c42", "d8d6d0"]

var _st := {}                              # kind → SurfaceTool
var _rods: Array[Transform3D] = []
var _rig: Node3D


func _ready() -> void:   # origin: the floor under the middle of the table
	_floor()
	for side in 8:
		_barrier(side)
		_stand(side)
	for s in [-2.2, 2.2]:
		_screen(4, s)
		_screen(6, s)
	_armchair(7)
	_armchair(1)
	_trophy(Edge.new(RING, 5).at(0, 0, -0.32))
	_finish(self)
	_rig = Node3D.new()
	add_child(_rig)
	_truss()
	_finish(_rig)


## From above, the rig would hide the table. `height` above the floor.
func seen_from(height: float) -> void:
	_rig.visible = height < HIDE_RIG


# ---- the pieces -----------------------------------------------------------------
func _floor() -> void:
	var h := Vector2(STANDS.x, STANDS.y) + Vector2(4, 4)
	_quad(1, Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(h.x, 0, h.y), Vector3(-h.x, 0, h.y), Color(0.66, 0.25, 0.21))


func _barrier(side: int) -> void:
	var f := Edge.new(RING, side)
	for i in PROFILE.size() - 1:
		var a: Array = PROFILE[i]
		var b: Array = PROFILE[i + 1]
		var kind := 5 if i == 0 else 3         # the strip of light at the foot
		if side == WAY_IN:
			for e in [-1.0, 1.0]:
				_quad(kind, f.at(e * f.half(a[0]), a[1], a[0]), f.at(e * GATE, a[1], a[0]),
					f.at(e * GATE, b[1], b[0]), f.at(e * f.half(b[0]), b[1], b[0]), a[2], e > 0.0)
		else:
			_quad(kind, f.at(f.half(a[0]), a[1], a[0]), f.at(-f.half(a[0]), a[1], a[0]),
				f.at(-f.half(b[0]), b[1], b[0]), f.at(f.half(b[0]), b[1], b[0]), a[2], true)
	if side == WAY_IN:
		for e in [-1.0, 1.0]:                  # close the two ends
			for i in range(1, PROFILE.size() - 2):
				var tri := [PROFILE[0], PROFILE[i], PROFILE[i + 1]]
				_tri(3, f.at(e * GATE, tri[0][1], tri[0][0]), f.at(e * GATE, tri[1][1], tri[1][0]),
					f.at(e * GATE, tri[2][1], tri[2][0]), NAVY, -f.u * e)
	elif side % 2 == 0:
		for s in ([0.0] if side == 6 else [-1.9, 1.9]):
			_text(f, "GIẢI BIDA 9 BI", Vector3(s, 0.31, 0.012), 0.0020, Color(0.30, 0.10, 0.10))


func _stand(side: int) -> void:
	var f := Edge.new(STANDS, side)
	var tunnel := side % 2 == 0
	var deep := TIERS * TIER_DEPTH
	for piece in ([[-1.0, 1], [1.0, 1]] if tunnel else [[0.0, 0]]):
		var e: float = piece[0]
		var cut: bool = piece[1] == 1
		# front wall: panels framed in orange, a rail on top
		_run(f, e, cut, 0.0, 0.0, 0.0, FRONT, Color(0.30, 0.09, 0.09))
		_run(f, e, cut, 0.0, FRONT, 0.07, FRONT, DARK)
		var from := TUNNEL if cut else -f.half(0.0)
		var to := f.half(0.0)
		var panels := int((to - from) / 1.1)
		for i in panels:
			var c := lerpf(from, to, (i + 0.5) / panels) * (e if cut else 1.0)
			var w := (to - from) / panels - 0.14
			for y in [0.24, 0.82]:
				_box(0, f, Vector3(c, y, -0.006), Vector3(w, 0.022, 0.012), ORANGE)
			for x in [-0.5, 0.5]:
				_box(0, f, Vector3(c + w * x, 0.53, -0.006), Vector3(0.022, 0.58, 0.012), ORANGE)
		var a := f.at(from * (e if cut else 1.0), FRONT + 0.16, 0.035)
		var b := f.at(to * (e if cut else 1.0), FRONT + 0.16, 0.035)
		_rod(a, b, 0.022)
		for i in panels + 1:
			var q := a.lerp(b, float(i) / panels)
			_rod(q, q - Vector3(0, 0.17, 0), 0.014)
	for t in TIERS:
		var y := FIRST + t * TIER_RISE
		var d := t * TIER_DEPTH + (0.07 if t == 0 else 0.0)
		var cut := tunnel and t < TUNNEL_TIERS
		for e in ([-1.0, 1.0] if cut else [0.0]):
			_run(f, e, cut, d, y - TIER_RISE if t > 0 else y, d, y, DARK)
			_run(f, e, cut, d, y, (t + 1) * TIER_DEPTH, y, DARK)
		_seats(f, t, y, cut)
	# the aisles run up where two sides meet: half steps with a lit edge
	for t in range(1, TIERS):
		var y := FIRST + t * TIER_RISE
		var d := t * TIER_DEPTH
		var out := Edge.new(STANDS, side)
		var mid := out.at(out.half(d), 0, d)
		var dir := (out.n + Edge.new(STANDS, side + 1).n).normalized()
		var g := Edge.new(STANDS, side)
		g.n = dir
		g.u = dir.cross(Vector3.DOWN)
		g.middle = mid
		_box(0, g, Vector3(0, y - TIER_RISE * 0.75, -0.14), Vector3(0.80, TIER_RISE * 0.5, 0.30), DARK)
		_box(5, g, Vector3(0, y - TIER_RISE * 0.5, -0.29), Vector3(0.80, 0.02, 0.02), Color(0.34, 0.12, 0.05))
		_box(5, g, Vector3(0, y, -0.005), Vector3(0.80, 0.02, 0.02), Color(0.34, 0.12, 0.05))
	var low := f.at(f.half(0.4), FIRST + 0.9, 0.4)
	var high := f.at(f.half(deep - 0.4), FIRST + 0.9 + (deep - 0.8) / TIER_DEPTH * TIER_RISE, deep - 0.4)
	_rod(low, high, 0.02)
	for i in TIERS:
		var q := low.lerp(high, i / float(TIERS - 1))
		_rod(q, q - Vector3(0, 0.9, 0), 0.014)
	_run(f, 0.0, false, deep, FIRST + (TIERS - 1) * TIER_RISE, deep, WALL_TOP, Color(0.34, 0.16, 0.15), 2)
	if tunnel:
		_tunnel(f)


## The way out under the stands, a green sign over it.
func _tunnel(f: Edge) -> void:
	var back := TUNNEL_TIERS * TIER_DEPTH
	var top := FIRST + TUNNEL_TIERS * TIER_RISE
	for e in [-1.0, 1.0]:
		var s: float = e * TUNNEL
		_quad(0, f.at(s, 0, 0), f.at(s, 0, back), f.at(s, top + 0.75, back), f.at(s, FRONT + 0.16, 0), Color(0.10, 0.09, 0.10), e < 0.0)
		_rod(f.at(s, FRONT + 0.18, 0), f.at(s, top + 0.77, back), 0.022)
	_quad(0, f.at(-TUNNEL, top - 0.12, back), f.at(TUNNEL, top - 0.12, back), f.at(TUNNEL, top + 0.75, back),
		f.at(-TUNNEL, top + 0.75, back), Color(0.16, 0.13, 0.14))
	# a lit passage behind, brighter towards its floor
	var glow := Color(0.115, 0.105, 0.10)
	_quad(5, f.at(-TUNNEL, 0, back), f.at(TUNNEL, 0, back), f.at(TUNNEL, top - 0.12, back), f.at(-TUNNEL, top - 0.12, back), glow)
	for s in [-0.45, 0.45]:
		_box(5, f, Vector3(s, 0.93, back - 0.02), Vector3(0.84, 1.84, 0.03), Color(0.035, 0.05, 0.075))
		_box(5, f, Vector3(s, 1.35, back - 0.04), Vector3(0.34, 0.5, 0.01), glow * 1.6)
	_box(5, f, Vector3(0, top + 0.32, back - 0.05), Vector3(0.62, 0.22, 0.06), Color(0.02, 0.42, 0.16))
	_text(f, "LỐI RA", Vector3(0, top + 0.32, back - 0.09), 0.0022, Color(0.92, 1.0, 0.94))


func _seats(f: Edge, tier: int, y: float, cut: bool) -> void:
	var d := tier * TIER_DEPTH + 0.47
	var room := f.half(d - 0.3) - 0.45         # the aisles at both ends
	var from := TUNNEL + 0.08 if cut else -room
	var count := int((room - from) / SEAT_PITCH)
	for e in ([-1.0, 1.0] if cut else [1.0]):
		for i in count:
			var s := (from + room + (i * 2 - count + 1) * SEAT_PITCH) * 0.5
			_seats_at.append(Transform3D(Basis(-f.u, Vector3.UP, -f.n), f.at(s * e, y, d)))

var _seats_at: Array[Transform3D] = []


## A score screen on a post in front of the stands, further out than the camera ever goes.
func _screen(side: int, s: float) -> void:
	const K := 1.35
	const W := 1.28 * K
	const H := 0.72 * K
	var f := Edge.new(STANDS, side)
	var y := 1.62
	var d := -0.35
	_rod(f.at(s, 0, d + 0.05), f.at(s, y, d + 0.05), 0.04)
	_box(0, f, Vector3(s, y, d), Vector3(W + 0.10, H + 0.10, 0.07), Color(0.05, 0.05, 0.06))
	_box(5, f, Vector3(s, y, d - 0.037), Vector3(W, H, 0.004), Color(0.006, 0.007, 0.010))
	for e in [-0.31, 0.31]:
		_box(5, f, Vector3(s, y + e * K, d - 0.041), Vector3(W, 0.07 * K, 0.004), Color(0.04, 0.20, 0.42))
	_text(f, "BIDA 9 BI", Vector3(s, y + 0.07 * K, d - 0.047), 0.0042 * K, Color(1.0, 0.16, 0.10))
	for i in 9:
		var x := s + (4 - i) * 0.122 * K
		_disc(f.at(x, y - 0.17 * K, d - 0.045), f, 0.047 * K, Color(BALLS[i]).srgb_to_linear())
		if i == 8:                             # the 9 has a stripe
			_box(5, f, Vector3(x, y - 0.17 * K, d - 0.047), Vector3(0.084, 0.044, 0.002) * K, Color(BALLS[0]).srgb_to_linear())


func _armchair(side: int) -> void:         # its back to the middle of that side
	var f := Edge.new(RING, side)
	f.middle -= f.n * 0.60
	var c := Color(0.24, 0.34, 0.54)
	_pad(f, Vector3(0, 0.30, 0.02), Vector3(0.62, 0.26, 0.66), 0.07, c)
	_pad(f, Vector3(0, 0.62, 0.33), Vector3(0.86, 0.80, 0.22), 0.10, c)
	for e in [-1.0, 1.0]:
		_pad(f, Vector3(e * 0.39, 0.35, 0.03), Vector3(0.20, 0.56, 0.74), 0.09, c)
		for z in [-0.26, 0.32]:
			_box(0, f, Vector3(e * 0.36, 0.05, z), Vector3(0.05, 0.10, 0.05), Color(0.05, 0.04, 0.04))


## A gold cup on a blue and white column in the corner.
func _trophy(at: Vector3) -> void:
	_lathe(3, at, [[0.24, 0.0], [0.24, 0.09], [0.20, 0.10], [0.20, 0.74]], CREAM)
	_lathe(3, at, [[0.20, 0.74], [0.25, 0.76], [0.25, 0.88], [0.0, 0.88]], NAVY)
	var gold := Color(0.95, 0.74, 0.36)
	_lathe(4, at, [[0.10, 0.88], [0.10, 0.93], [0.045, 0.96], [0.022, 1.02], [0.030, 1.08], [0.022, 1.12], [0.075, 1.17],
		[0.115, 1.27], [0.130, 1.42], [0.118, 1.42], [0.10, 1.28], [0.0, 1.20]], gold)
	for e in [-1.0, 1.0]:
		var last := Vector3.INF
		for i in 7:
			var a := lerpf(-1.3, 1.5, i / 6.0)
			var q := at + Vector3(e * (0.115 + 0.065 * cos(a)), 1.30 + 0.075 * sin(a), 0)
			if last != Vector3.INF:
				_rod(last, q, 0.009, gold)
			last = q


## Two box trusses, a big frame that carries the lamp and a small one over it.
func _truss() -> void:
	_frame(Vector2(1.55, 2.55), RIG)
	_frame(Vector2(0.95, 1.75), RIG + 0.95)
	for x in [-0.95, 0.95]:
		for z in [-1.75, 1.75]:
			_rod(Vector3(x, RIG + 0.3, z), Vector3(x, RIG + 0.95, z), 0.016)
			_rod(Vector3(x, RIG + 1.25, z), Vector3(x, WALL_TOP, z), 0.012)
	for z in [-1.07, 0.0, 1.07]:               # bars across, the lamp's cables end on them
		for x in [-0.12, 0.12]:
			_rod(Vector3(-1.5, RIG + 0.03, z + x), Vector3(1.5, RIG + 0.03, z + x), 0.02)
	# stage lamps under the corners and the middles, aimed at the stands
	for q in [Vector3(1.7, 0, 2.7), Vector3(-1.7, 0, 2.7), Vector3(1.7, 0, -2.7), Vector3(-1.7, 0, -2.7), Vector3(1.75, 0, 0), Vector3(-1.75, 0, 0)]:
		var f := Edge.new(RING, 0)
		f.n = Vector3(q.x, -1.2, q.z * 0.8).normalized()
		f.u = Vector3.UP.cross(f.n).normalized()
		f.up = f.n.cross(f.u)
		f.middle = q + Vector3(0, RIG - 0.12, 0)
		_box(0, f, Vector3.ZERO, Vector3(0.20, 0.20, 0.30), Color(0.05, 0.05, 0.055))
		_box(5, f, Vector3(0, 0, 0.152), Vector3(0.16, 0.16, 0.004), Color(0.85, 0.30, 0.22))


func _frame(h: Vector2, y: float) -> void:
	const W := 0.30
	var c := [Vector3(h.x, y, h.y), Vector3(-h.x, y, h.y), Vector3(-h.x, y, -h.y), Vector3(h.x, y, -h.y)]
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var along := a.direction_to(b)
		var out := along.cross(Vector3.UP) * W
		if out.dot(a + b) < 0.0:
			out = -out
		var up := Vector3(0, W, 0)
		for o in [Vector3.ZERO, out, up, out + up]:
			_rod(a + o, b + o, 0.022)
		var bays := int(a.distance_to(b) / 0.42)
		for k in bays:
			var p0 := a.lerp(b, float(k) / bays)
			var p1 := a.lerp(b, float(k + 1) / bays)
			var flip := k % 2 == 0
			_rod(p0 + (Vector3.ZERO if flip else up), p1 + (up if flip else Vector3.ZERO), 0.011)
			_rod(p0 + out + (up if flip else Vector3.ZERO), p1 + out + (Vector3.ZERO if flip else up), 0.011)
			_rod(p0 + (Vector3.ZERO if flip else out), p1 + (out if flip else Vector3.ZERO), 0.011)
			_rod(p0 + up + (out if flip else Vector3.ZERO), p1 + up + (Vector3.ZERO if flip else out), 0.011)


# ---- building -------------------------------------------------------------------
## One side of an eight-sided ring.
class Edge:
	var n: Vector3                         # outwards
	var u: Vector3                         # along it
	var up := Vector3.UP
	var middle: Vector3
	var _half: float

	func _init(o: Vector3, side: int) -> void:
		n = Vector3(cos(side * PI / 4.0), 0, sin(side * PI / 4.0)).snappedf(0.0000001).normalized()
		u = n.cross(Vector3.DOWN)
		if side % 2 == 1:
			middle = Vector3(signf(n.x) * (o.x - o.z * 0.5), 0, signf(n.z) * (o.y - o.z * 0.5))
			_half = o.z * 0.5 * sqrt(2.0)
		else:
			middle = n * (o.x if absf(n.x) > 0.5 else o.y)
			_half = (o.y if absf(n.x) > 0.5 else o.x) - o.z

	## Half its length `d` further out, so that neighbours meet.
	func half(d: float) -> float:
		return _half + d * tan(PI / 8.0)

	func at(s: float, y: float, d: float) -> Vector3:
		return middle + u * s + up * y + n * d


## A strip along a side between two lines; with `cut` only from the tunnel to the end `e`.
func _run(f: Edge, e: float, cut: bool, d0: float, y0: float, d1: float, y1: float, paint: Color, kind := 0) -> void:
	if cut:
		_quad(kind, f.at(e * TUNNEL, y0, d0), f.at(e * f.half(d0), y0, d0), f.at(e * f.half(d1), y1, d1), f.at(e * TUNNEL, y1, d1), paint, e < 0.0)
	else:
		_quad(kind, f.at(-f.half(d0), y0, d0), f.at(f.half(d0), y0, d0), f.at(f.half(d1), y1, d1), f.at(-f.half(d1), y1, d1), paint)


func _tool(kind: int) -> SurfaceTool:
	if not _st.has(kind):
		_st[kind] = SurfaceTool.new()
		_st[kind].begin(Mesh.PRIMITIVE_TRIANGLES)
	return _st[kind]


## Paint is given as seen (sRGB) except for lit things, which are given as light.
func _tri(kind: int, a: Vector3, b: Vector3, c: Vector3, paint: Color, normal: Vector3) -> void:
	var st := _tool(kind)
	if (b - a).cross(c - a).dot(normal) > 0.0:   # Godot's front faces wind clockwise
		var x := b
		b = c
		c = x
	st.set_color(paint if kind == 5 else paint.srgb_to_linear())
	st.set_normal(normal)
	for v in [a, b, c]:
		st.add_vertex(v)


func _quad(kind: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, paint: Color, turned := false) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if kind == 1 or turned:
		normal = -normal
	if kind == 1:
		normal = Vector3.UP
	_tri(kind, a, b, c, paint, normal)
	_tri(kind, a, c, d, paint, normal)


func _box(kind: int, f: Edge, at: Vector3, size: Vector3, paint: Color) -> void:
	var c := f.at(at.x, at.y, at.z)
	var ax := [f.u * size.x * 0.5, f.up * size.y * 0.5, f.n * size.z * 0.5]
	for i in 3:
		var a: Vector3 = ax[(i + 1) % 3]
		var b: Vector3 = ax[(i + 2) % 3]
		for e in [-1.0, 1.0]:
			var m: Vector3 = c + ax[i] * e
			var out: Vector3 = ax[i].normalized() * e
			_tri(kind, m - a - b, m + a - b, m + a + b, paint, out)
			_tri(kind, m - a - b, m + a + b, m - a + b, paint, out)


## A cushion: a ball pulled apart to a box with soft edges.
func _pad(f: Edge, at: Vector3, size: Vector3, r: float, paint: Color) -> void:
	var st := _tool(0)
	st.set_color(paint.srgb_to_linear())
	var c := f.at(at.x, at.y, at.z)
	var place := func(i: int, j: int) -> void:
		var th := PI * i / 8.0
		var ph := TAU * j / 16.0
		var q := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)).snappedf(0.00001)
		var v := q * r + q.sign() * (size * 0.5 - Vector3(r, r, r))
		st.set_normal((f.u * q.x + f.up * q.y + f.n * q.z).normalized())
		st.add_vertex(c + f.u * v.x + f.up * v.y + f.n * v.z)
	for i in 8:
		for j in 16:
			for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				place.call(i + k[0], j + k[1])


func _lathe(kind: int, at: Vector3, line: Array, paint: Color) -> void:
	var st := _tool(kind)
	st.set_color(paint.srgb_to_linear())
	for i in line.size() - 1:
		var a := Vector2(line[i][0], line[i][1])
		var b := Vector2(line[i + 1][0], line[i + 1][1])
		var out := Vector2(b.y - a.y, a.x - b.x).normalized()
		for j in 20:
			var p := func(q: Vector2, k: int) -> Vector3:
				var dir := Vector2.from_angle(TAU * k / 20.0)
				st.set_normal(Vector3(dir.x * out.x, out.y, dir.y * out.x))
				return at + Vector3(dir.x * q.x, q.y, dir.y * q.x)
			for v in [[a, j], [b, j + 1], [b, j], [a, j], [a, j + 1], [b, j + 1]]:
				st.add_vertex(p.call(v[0], v[1]))


func _disc(c: Vector3, f: Edge, r: float, light: Color) -> void:
	for i in 14:
		var a := Vector2.from_angle(TAU * i / 14.0) * r
		var b := Vector2.from_angle(TAU * (i + 1) / 14.0) * r
		_tri(5, c, c + f.u * a.x + f.up * a.y, c + f.u * b.x + f.up * b.y, light, -f.n)


func _rod(a: Vector3, b: Vector3, r: float, paint := Color(0.52, 0.52, 0.55)) -> void:
	var dir := a.direction_to(b)
	var turn := Basis(Quaternion(Vector3.UP, dir)) if absf(dir.y) < 0.9999 else Basis()
	_rods.append(Transform3D(turn * Basis.from_scale(Vector3(r, a.distance_to(b), r)), (a + b) * 0.5))
	_rod_paint.append(paint.srgb_to_linear())

var _rod_paint: Array[Color] = []


func _text(f: Edge, words: String, at: Vector3, size: float, ink: Color) -> void:
	var t := Label3D.new()
	t.text = words
	t.font = UiKit.HEAD
	t.font_size = 64
	t.pixel_size = size
	t.outline_size = 0
	t.modulate = ink
	t.transform = Transform3D(Basis(-f.u, Vector3.UP, -f.n), f.at(at.x, at.y, at.z))
	add_child(t)


## Hand what was built since the last time to the graphics card.
func _finish(to: Node3D) -> void:
	for kind: int in _st:
		var mi := MeshInstance3D.new()
		mi.mesh = _st[kind].commit()
		_dress(mi, _mat(kind), to)
	_st.clear()
	var rod := CylinderMesh.new()
	rod.top_radius = 1.0
	rod.bottom_radius = 1.0
	rod.height = 1.0
	rod.radial_segments = 6
	rod.rings = 0
	_many(rod, _rods, _rod_paint, _mat(4), to)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var seat_paint: Array[Color] = []
	for i in _seats_at.size():
		seat_paint.append(Color(0.36, 0.21, 0.20).srgb_to_linear() * rng.randf_range(0.8, 1.2))
	_many(ArenaRoom.seat(), _seats_at, seat_paint, _mat(0), to)
	_rods.clear()
	_rod_paint.clear()
	_seats_at.clear()


func _many(mesh: Mesh, at: Array[Transform3D], paint: Array[Color], mat: Material, to: Node3D) -> void:
	if at.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
		mm.set_instance_color(i, paint[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	_dress(mi, mat, to)


func _dress(mi: GeometryInstance3D, mat: Material, to: Node3D) -> void:
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(mi)


func _mat(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/red_arena.gdshader")
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("floor_y", global_position.y)
	m.set_shader_parameter("lamp_h", TableBuilder.BED_HEIGHT + ArenaLamp.HEIGHT)
	m.set_shader_parameter("table_half", ArenaLamp.HALF)
	m.set_shader_parameter("ring", RING)
	m.set_shader_parameter("gate", GATE)
	if kind == 1:
		m.set_shader_parameter("weave", ArenaRoom.weave())
	return m
