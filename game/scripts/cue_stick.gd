# Copyright (c) 2026 Bida Sim fork authors.
#
# cue_stick.gd — the three cues, made of turned pieces: the playing cue as the player
# put it together (cue_parts.gd), the break cue and the short jump cue. Posed in KERNEL
# space (child of the kernel node, z-up).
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
const GRAPHITE := Color(0.16, 0.165, 0.18)
const PHENOLIC := Color(0.10, 0.10, 0.105)     # break and jump tips are black
const RED := Color(0.62, 0.03, 0.03)
const ORANGE := Color(0.85, 0.30, 0.03)
const BLACK := Color(0.03, 0.03, 0.032)
const WHITE := Color(0.93, 0.92, 0.88)

# what a piece is made of, see cue.gdshader
enum { PLAIN, WOOD, METAL, WEAVE, MATT, TIP, HARD_TIP, SHAFT, BUTT }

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
const JOINT := 0.744             # where the playing cue comes apart, from the tip [m]
const LONG := {"play": 1.487, "break": 1.487, "jump": 1.023}

static var _grain: NoiseTexture2D

var apart := false             # taken apart at the joint: "play" is then the shaft, "rest" the butt
var _cues := {}                 # play, break, jump (as in cues.rs): MeshInstance3D
var _dressed := ""
var _wardrobe := {}             # the last ones it was, by id, whole: a match goes from one to the other at every turn
const KEPT := 3
var _kind := "play"
var _round := {}
var _tint := Color(0.3, 0.3, 0.3)


func _ready() -> void:
	_cues["break"] = _turn(BREAK_CUE)
	_cues["jump"] = _turn(JUMP_CUE)
	dress(CueParts.PLAIN)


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


## One lathe-turned surface along local +Z, tip at z = 0; it begins at `from`.
func _turn(pieces: Array, from := 0.0) -> MeshInstance3D:
	const SIDES := 64
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := from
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
	rings.push_front([from, 0.0, 1e4, rings[0][3], rings[0][4], 0.0])
	rings.insert(1, [from, rings[1][1], 1e4, rings[1][3], rings[1][4], 0.0])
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
	m.render_priority = Look.FIRST["cue"]
	m.set_shader_parameter("grain", grain())
	m.set_shader_parameter("cloth_tint", _tint)
	mi.material_override = m
	_finish(m)
	add_child(mi)
	return mi


## Where the balls are in this picture. Only that: to finish the cues anew for every picture would be a waste.
func follow(balls: Dictionary) -> void:
	_round.merge(balls, true)
	for c: MeshInstance3D in _cues.values():
		for k: String in balls:
			c.material_override.set_shader_parameter(k, balls[k])


## What stands round it (mirrored where Look.bright()): hall, balls... as the balls have it.
func surround(what: Dictionary) -> void:
	_round.merge(what, true)
	for k in _cues:
		_finish(_cues[k].material_override)


func _finish(m: ShaderMaterial) -> void:
	m.shader = Look.shader("cue", Look.bright())
	if not Look.bright():
		return
	m.set_shader_parameter("timber", load(TableBuilder.FINE + "wood.webp"))
	m.set_shader_parameter("hide", load(TableBuilder.FINE + "leather.webp"))
	for k: String in _round:
		m.set_shader_parameter(k, _round[k])


## About the colour of its shaft, as a ball mirrors it.
func front() -> Vector3:
	return Vector3(0.05, 0.052, 0.058) if _kind == "play" and CueParts.cue(_dressed)["shaft"] in ["forged", "carbon"] else Vector3(0.62, 0.46, 0.28)


## The cloth shines up at the cue.
func set_cloth(tint: Color) -> void:
	_tint = tint
	for k in _cues:
		(_cues[k].material_override as ShaderMaterial).set_shader_parameter("cloth_tint", tint)


## Tip and butt in world space, for the shadow on the cloth.
func ends() -> Array[Vector3]:
	return [global_position, to_global(Vector3(0, 0, LONG[_kind]))]


## The playing cue looks like this one of CueParts.CUES.
func dress(id: String) -> void:
	if id == _dressed:
		return
	var off := {}
	for k in ["play", "rest"]:
		if _cues.has(k):
			_cues[k].visible = false
			off[k] = _cues[k]
			_cues.erase(k)
	if _dressed != "":
		_wardrobe[_dressed] = off
	_dressed = id
	if _wardrobe.has(id):
		for k in _wardrobe[id]:
			_cues[k] = _wardrobe[id][k]
			_finish(_cues[k].material_override)
			_cues[k].material_override.set_shader_parameter("cloth_tint", _tint)
		_wardrobe.erase(id)
		take(_kind)
		return
	if _wardrobe.size() >= KEPT:
		var oldest: String = _wardrobe.keys()[0]
		for c: Node in _wardrobe[oldest].values():
			c.queue_free()
		_wardrobe.erase(oldest)
	var tip := Color(0.40, 0.29, 0.21)
	var ring: Color = CueParts.cue(id)["metal"]
	var shaft: String = CueParts.cue(id)["shaft"]
	var front := [
		[0.0019, 0.0, 0.0061, TIP, tip],
		[0.0051, 0.0061, 0.0063, TIP, tip],
		[0.0008, 0.0063, 0.0063, MATT, BLACK],                         # fibre pad
		[0.0210, 0.0063, 0.0063, PLAIN, WHITE],
		[0.0008, 0.0063, 0.0063, PLAIN, BLACK],
		# one straight cone: along the cue the eye sees any change of taper as a bend
		[0.7034, 0.0063, 0.0105, SHAFT, WHITE],
		[0.005, 0.0106, 0.0106, METAL, ring],
		[0.006, 0.0106, 0.0106, PLAIN, BLACK],                         # the joint
	]
	var back := [
		[0.006, 0.0106, 0.0106, PLAIN, BLACK],
		[0.005, 0.0106, 0.0106, METAL, ring],
		[0.720, 0.0106, 0.0146, BUTT, WHITE],
		[0.008, 0.0144, 0.0142, MATT, BLACK],
		[0.004, 0.0142, 0.0122, MATT, BLACK],
	]
	if apart:                          # with the pin that screws into the shaft
		_cues["play"] = _turn(front)
		_cues["rest"] = _turn([[0.001, 0.0024, 0.0036, METAL, BRASS], [0.0209, 0.0036, 0.0036, METAL, BRASS],
			[0.0001, 0.0036, 0.0106, PLAIN, BLACK]] + back, JOINT - 0.022)
	else:
		_cues["play"] = _turn(front + back)
	for k in ["play", "rest"]:
		if not _cues.has(k):
			continue
		var m := _cues[k].material_override as ShaderMaterial
		for part in ["shaft", "fore", "wrap", "sleeve", "ring"]:
			m.set_shader_parameter(part + "_art", load(CueParts.picture(part, shaft if part == "shaft" else id)))
		m.set_shader_parameter("shaft_gloss", 0.8 if shaft in ["forged", "carbon"] else 0.55)
		m.set_shader_parameter("wooden", 0.0 if shaft in ["forged", "carbon"] else 1.0)
		m.set_shader_parameter("thread", 1.0 if id in CueParts.WOUND else 0.0)
	take(_kind)


func take(kind: String) -> void:
	_kind = kind
	for k in _cues:
		_cues[k].visible = k == kind or (k == "rest" and kind == "play")


## All of them at once, to have each drawn before it is needed; take() puts that right.
func show_all() -> void:
	for c: MeshInstance3D in _cues.values() + _wardrobe.values().reduce(func(all, w): return all + w.values(), []):
		c.visible = true


## Taken apart: the shaft lies beside the butt, `gap` from it, their thick ends level. Both are
## turned by `angle` about themselves.
func lay_apart(gap: Vector3, angle: float) -> void:
	_cues["play"].position = gap * 0.5 + Vector3(0, 0, LONG["play"] - JOINT)
	_cues["rest"].position = -gap * 0.5
	for k in ["play", "rest"]:
		_cues[k].rotation.z = angle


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
