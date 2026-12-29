# Copyright (c) 2026 Bida Sim fork authors.
#
# cue_stick.gd — the three cues, made of turned pieces: the playing cue in the
# player's design, the break cue and the short jump cue. Posed in KERNEL space
# (child of the kernel node, z-up).
#
# pose(): the tip sits on the cue ball's surface at the tip offset (a, b)
# (units of R, a = right english, b = follow) along the strike direction
# t = (cosθ cosφ, cosθ sinφ, −sinθ), backed off by `pull` metres.
class_name CueStick
extends Node3D

const MAPLE := Color(0.93, 0.80, 0.63)
const CARBON := Color(0.075, 0.08, 0.09)
const STEEL := Color(0.75, 0.76, 0.78)
const BRASS := Color(0.86, 0.64, 0.28)
# id (saved), name shown, shaft, forearm and sleeve, wrap, rings; `true`: its butt is a
# picture instead, assets/cues/<id>.webp (tools/cues.py)
const DESIGNS := [
	["ebony", "Gỗ mun", MAPLE, Color(0.10, 0.05, 0.03), Color(0.03, 0.03, 0.03), STEEL],
	["mahogany", "Gụ đỏ", MAPLE, Color(0.34, 0.07, 0.035), Color(0.06, 0.03, 0.025), BRASS],
	["night", "Xanh đêm", MAPLE, Color(0.03, 0.09, 0.27), Color(0.03, 0.03, 0.04), STEEL],
	["ash", "Tro bạc", Color(0.80, 0.76, 0.68), Color(0.42, 0.42, 0.43), Color(0.05, 0.05, 0.055), STEEL],
	["jade", "Ngọc lục", CARBON, Color(0.02, 0.23, 0.15), Color(0.03, 0.03, 0.03), STEEL],
	["gold", "Hắc kim", CARBON, Color(0.02, 0.02, 0.022), Color(0.16, 0.11, 0.05), BRASS],
	["dragon", "Rồng lửa", MAPLE, BLACK, BLACK, BRASS, true],
	["carved", "Rồng khắc", MAPLE, MAPLE, MAPLE, STEEL, true],
	["bronze_drum", "Trống đồng", MAPLE, BLACK, BLACK, BRASS, true],
	["lotus", "Sen vàng", MAPLE, BLACK, BLACK, BRASS, true],
	["abalone", "Lông vũ xà cừ", CARBON, BLACK, BLACK, STEEL, true],
	["royal", "Hoàng gia", MAPLE, BLACK, BLACK, BRASS, true],
	["lagoon", "Lam ngọc", MAPLE, BLACK, BLACK, STEEL, true],
	["amethyst", "Thạch anh tím", CARBON, BLACK, BLACK, BRASS, true],
	["lava", "Dung nham", CARBON, BLACK, BLACK, STEEL, true],
	["azure", "Mũi lam", MAPLE, BLACK, BLACK, STEEL, true],
	["emerald", "Mũi lục", MAPLE, BLACK, BLACK, BRASS, true],
	["brocade", "Thổ cẩm", MAPLE, BLACK, BLACK, STEEL, true],
]

const GRAPHITE := Color(0.16, 0.165, 0.18)
const PHENOLIC := Color(0.10, 0.10, 0.105)     # break and jump tips are black
const LEATHER := Color(0.40, 0.29, 0.21)
const RED := Color(0.62, 0.03, 0.03)
const ORANGE := Color(0.85, 0.30, 0.03)
const BLACK := Color(0.03, 0.03, 0.032)
const WHITE := Color(0.93, 0.92, 0.88)

# what a piece is made of, see cue.gdshader
enum { PLAIN, WOOD, DARK, POINTS, WRAP, METAL, WEAVE, MATT, TIP, HARD_TIP, ART }

# Lengths match cues.rs, no piece is thicker than there. From the tip back:
# [length m, radius at tip end, radius at butt end, made of, colour]
# A piece that starts from radius 0 is a dome: tips are ground to the curve of a coin.
const BREAK_CUE := [
	[0.0020, 0.0, 0.0064, HARD_TIP, PHENOLIC],
	[0.0060, 0.0064, 0.0066, HARD_TIP, PHENOLIC],
	[0.0220, 0.0067, 0.0067, PLAIN, WHITE],
	[0.0010, 0.0067, 0.0067, PLAIN, BLACK],
	[0.693, 0.0067, 0.0112, WOOD, MAPLE],         # stiff: thicker all the way
	[0.030, 0.0113, 0.0113, PLAIN, BLACK],
	[0.006, 0.0114, 0.0114, PLAIN, RED],
	[0.200, 0.0113, 0.0124, WEAVE, CARBON],
	[0.006, 0.0125, 0.0125, PLAIN, RED],
	[0.030, 0.0125, 0.0126, WEAVE, CARBON],
	[0.006, 0.0127, 0.0127, PLAIN, RED],
	[0.310, 0.0129, 0.0139, MATT, BLACK],         # rubber grip
	[0.006, 0.0141, 0.0141, PLAIN, RED],
	[0.140, 0.0140, 0.0145, WEAVE, CARBON],
	[0.029, 0.0146, 0.0140, MATT, BLACK],
]
const JUMP_CUE := [
	[0.0020, 0.0, 0.0064, HARD_TIP, PHENOLIC],
	[0.0060, 0.0064, 0.0066, HARD_TIP, PHENOLIC],
	[0.0120, 0.0067, 0.0067, PLAIN, WHITE],
	[0.0010, 0.0067, 0.0067, PLAIN, BLACK],
	[0.565, 0.0067, 0.0110, WOOD, MAPLE],
	[0.022, 0.0111, 0.0111, METAL, STEEL],
	[0.008, 0.0112, 0.0112, PLAIN, ORANGE],
	[0.110, 0.0112, 0.0120, WEAVE, GRAPHITE],
	[0.008, 0.0122, 0.0122, PLAIN, ORANGE],
	[0.200, 0.0121, 0.0134, MATT, BLACK],
	[0.008, 0.0136, 0.0136, PLAIN, ORANGE],
	[0.061, 0.0135, 0.0140, WEAVE, GRAPHITE],
	[0.020, 0.0141, 0.0134, MATT, BLACK],
]
const LONG := {"play": 1.487, "break": 1.487, "jump": 1.023}

static var _grain: NoiseTexture2D

var _cues := {}                 # play, break, jump (as in cues.rs): MeshInstance3D
var _design := ""
var _kind := "play"
var _tint := Color(0.3, 0.3, 0.3)


func _ready() -> void:
	_cues["break"] = _turn(BREAK_CUE)
	_cues["jump"] = _turn(JUMP_CUE)
	dress(DESIGNS[0][0])


## Streaks for every wooden thing: x across the grain, y along it.
static func grain() -> NoiseTexture2D:
	if _grain == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.035
		noise.fractal_octaves = 4
		_grain = NoiseTexture2D.new()
		_grain.noise = noise
		_grain.seamless = true
		_grain.generate_mipmaps = true
		_grain.width = 512                 # across the grain
		_grain.height = 64                 # along it: drawn out into streaks
	return _grain


## One lathe-turned surface along local +Z, tip at z = 0.
func _turn(pieces: Array, front := MAPLE, veneer := STEEL) -> MeshInstance3D:
	const SIDES := 32
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 0.0
	var first := 0
	var rings: Array = []          # [z, radius, slope, made of, colour, along]
	for s in pieces:
		if s[1] == 0.0:            # a dome: part of a sphere, its slope on every ring
			const STEPS := 7
			var ball: float = (s[2] * s[2] + s[0] * s[0]) / (2.0 * s[0])
			for k in STEPS + 1:
				var r: float = s[2] * k / STEPS
				var deep := ball - sqrt(ball * ball - r * r)
				rings.append([z + deep, r, (ball - deep) / maxf(r, 1e-6), s[3], s[4], float(k) / STEPS])
			z += s[0]
			continue
		var slope: float = (s[2] - s[1]) / s[0]
		rings.append([z, s[1], slope, s[3], s[4], 0.0])
		z += s[0]
		rings.append([z, s[2], slope, s[3], s[4], 1.0])
	# flat ends
	rings.push_front([0.0, 0.0, 1e4, rings[0][3], rings[0][4], 0.0])
	rings.insert(1, [0.0, rings[1][1], 1e4, rings[1][3], rings[1][4], 0.0])
	var last: Array = rings[rings.size() - 1]
	rings.append([z, last[1], -1e4, last[3], last[4], 1.0])
	rings.append([z, 0.0, -1e4, last[3], last[4], 1.0])
	for g in rings:
		for i in SIDES + 1:
			var out := Vector2.from_angle(TAU * i / SIDES)
			st.set_normal(Vector3(out.x, out.y, -g[2]).normalized())
			st.set_uv(Vector2(float(i) / SIDES, g[0]))
			st.set_uv2(Vector2(g[3], g[5]))
			st.set_color(g[4])
			st.add_vertex(Vector3(out.x * g[1], out.y * g[1], g[0]))
	for k in rings.size() - 1:
		for i in SIDES:
			var a := first + k * (SIDES + 1) + i
			var b := a + SIDES + 1
			for q in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(q)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/cue.gdshader")
	m.set_shader_parameter("grain", grain())
	m.set_shader_parameter("front", front)
	m.set_shader_parameter("veneer", veneer)
	m.set_shader_parameter("cloth_tint", _tint)
	mi.material_override = m
	add_child(mi)
	return mi


## The cloth shines up at the cue.
func set_cloth(tint: Color) -> void:
	_tint = tint
	for k in _cues:
		(_cues[k].material_override as ShaderMaterial).set_shader_parameter("cloth_tint", tint)


## Tip and butt in world space, for the shadow on the cloth.
func ends() -> Array[Vector3]:
	return [global_position, to_global(Vector3(0, 0, LONG[_kind]))]


static func _index_of(id: String) -> int:
	for i in DESIGNS.size():
		if DESIGNS[i][0] == id:
			return i
	return 0


static func name_of(id: String) -> String:
	return DESIGNS[_index_of(id)][1]


## The one picked in the settings; the plain one if that has become a prize not won yet.
static func chosen() -> String:
	var id: String = GameSettings.read("table/cue")
	return id if Cup.owned("cue", id) else "ebony"


## The playing cue in one of the DESIGNS.
func dress(id: String) -> void:
	if id == _design:
		return
	_design = id
	if _cues.has("play"):
		_cues["play"].queue_free()
	var d: Array = DESIGNS[_index_of(id)]
	var wood: Color = d[3]
	var ring: Color = d[5]
	var shaft := WEAVE if d[2] == CARBON else WOOD
	var art := d.size() > 6
	var butt := [[0.720, 0.0106, 0.0146, ART, BLACK]] if art else [
		[0.324, 0.0106, 0.0124, POINTS, wood],
		[0.006, 0.0125, 0.0125, METAL, ring],
		[0.250, 0.0125, 0.0135, WRAP, d[4]],
		[0.006, 0.0136, 0.0136, METAL, ring],
		[0.040, 0.0135, 0.0138, DARK, wood],
		[0.004, 0.0139, 0.0139, METAL, ring],
		[0.012, 0.0138, 0.0139, PLAIN, WHITE],
		[0.004, 0.0140, 0.0140, METAL, ring],
		[0.068, 0.0139, 0.0145, DARK, wood],
		[0.006, 0.0146, 0.0146, METAL, ring],
	]
	_cues["play"] = _turn([
		[0.0019, 0.0, 0.0061, TIP, LEATHER],
		[0.0051, 0.0061, 0.0063, TIP, LEATHER],
		[0.0008, 0.0063, 0.0063, MATT, BLACK],                         # fibre pad
		[0.0210, 0.0063, 0.0063, PLAIN, WHITE],
		[0.0008, 0.0063, 0.0063, PLAIN, BLACK],
		# one straight cone: along the cue the eye sees any change of taper as a bend
		[0.7034, 0.0063, 0.0105, shaft, d[2]],
		[0.005, 0.0106, 0.0106, METAL, ring],
		[0.012, 0.0106, 0.0106, PLAIN, BLACK],
		[0.005, 0.0106, 0.0106, METAL, ring],
	] + butt + [[0.012, 0.0145, 0.0140, MATT, BLACK]], d[2], ring)
	if art:
		(_cues["play"].material_override as ShaderMaterial).set_shader_parameter("art", load("res://assets/cues/%s.webp" % d[0]))
	take(_kind)


func take(kind: String) -> void:
	_kind = kind
	for k in _cues:
		_cues[k].visible = k == kind


static func strike_dir(phi: float, theta: float) -> Vector3:
	return Vector3(cos(theta) * cos(phi), cos(theta) * sin(phi), -sin(theta))


## Tip contact point on the ball (kernel space) for tip offset (a, b).
static func contact_point(center: Vector3, r: float, phi: float, theta: float, a: float, b: float) -> Vector3:
	var t := strike_dir(phi, theta)
	var right := t.cross(Vector3(0, 0, 1)).normalized()
	var up := right.cross(t).normalized()
	var aa: float = clamp(a, -0.98, 0.98)
	var bb: float = clamp(b, -0.98, 0.98)
	var depth := sqrt(max(0.0, 1.0 - aa * aa - bb * bb))
	return center + (right * aa + up * bb - t * depth) * r


## How far past the contact point the tip can go before it digs into the cloth or
## runs into a rail. `half`: half the playing area.
static func room_ahead(center: Vector3, r: float, phi: float, theta: float, a: float, b: float, half: Vector2) -> float:
	const TIP := 0.0072             # its radius and a hair of air
	const RAIL := 0.0445            # top of the pocket castings
	var t := strike_dir(phi, theta)
	var tip := contact_point(center, r, phi, theta, a, b)
	var room := INF
	if t.z < -0.001:
		room = (tip.z - TIP) / -t.z
	for i in 2:
		if absf(t[i]) > 0.001:
			var nose := (half[i] - TIP - tip[i] * signf(t[i])) / absf(t[i])
			if tip.z + t.z * (nose + 0.15) < RAIL + TIP:   # too low to pass over it
				room = minf(room, nose)
	return maxf(room, 0.0)


func pose(center: Vector3, r: float, phi: float, theta: float, a: float, b: float, pull: float) -> void:
	var t := strike_dir(phi, theta)
	var tip := contact_point(center, r, phi, theta, a, b) - t * (pull + 0.002)
	position = tip
	# local −Z must point along t (toward the ball): looking_at gives −Z → target
	basis = Basis.looking_at(t, Vector3(0, 0, 1) if abs(t.z) < 0.99 else Vector3(1, 0, 0))
