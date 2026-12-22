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

const MAPLE := Color(0.86, 0.74, 0.55)
const CARBON := Color(0.075, 0.08, 0.09)
const STEEL := Color(0.75, 0.76, 0.78)
const BRASS := Color(0.86, 0.64, 0.28)
# id (saved), name shown, shaft, forearm and sleeve, wrap, rings
const DESIGNS := [
	["ebony", "Gỗ mun", MAPLE, Color(0.10, 0.05, 0.03), Color(0.03, 0.03, 0.03), STEEL],
	["mahogany", "Gụ đỏ", MAPLE, Color(0.34, 0.07, 0.035), Color(0.06, 0.03, 0.025), BRASS],
	["night", "Xanh đêm", MAPLE, Color(0.03, 0.09, 0.27), Color(0.03, 0.03, 0.04), STEEL],
	["ash", "Tro bạc", Color(0.80, 0.76, 0.68), Color(0.42, 0.42, 0.43), Color(0.05, 0.05, 0.055), STEEL],
	["jade", "Ngọc lục", CARBON, Color(0.02, 0.23, 0.15), Color(0.03, 0.03, 0.03), STEEL],
	["gold", "Hắc kim", CARBON, Color(0.02, 0.02, 0.022), Color(0.16, 0.11, 0.05), BRASS],
]

const GRAPHITE := Color(0.16, 0.165, 0.18)
const PHENOLIC := Color(0.62, 0.42, 0.24)
const RED := Color(0.62, 0.03, 0.03)
const ORANGE := Color(0.85, 0.30, 0.03)
const BLACK := Color(0.03, 0.03, 0.032)
const WHITE := Color(0.93, 0.92, 0.88)

# Lengths and thickness match cues.rs. From the tip back:
# [length m, radius at tip end, radius at butt end, roughness, metallic, colour]
const BREAK_CUE := [
	[0.014, 0.0065, 0.0066, 0.4, 0.0, PHENOLIC],
	[0.020, 0.0067, 0.0067, 0.3, 0.0, BLACK],
	[0.690, 0.0067, 0.0110, 0.35, 0.0, MAPLE],         # stiff: thicker all the way
	[0.030, 0.0113, 0.0113, 0.3, 0.0, BLACK],
	[0.006, 0.0114, 0.0114, 0.3, 0.0, RED],
	[0.200, 0.0113, 0.0124, 0.25, 0.0, CARBON],
	[0.006, 0.0125, 0.0125, 0.3, 0.0, RED],
	[0.030, 0.0125, 0.0126, 0.25, 0.0, CARBON],
	[0.006, 0.0127, 0.0127, 0.3, 0.0, RED],
	[0.310, 0.0129, 0.0139, 0.95, 0.0, BLACK],         # rubber grip
	[0.006, 0.0141, 0.0141, 0.3, 0.0, RED],
	[0.140, 0.0140, 0.0145, 0.25, 0.0, CARBON],
	[0.029, 0.0146, 0.0140, 0.9, 0.0, BLACK],
]
const JUMP_CUE := [
	[0.014, 0.0065, 0.0066, 0.4, 0.0, PHENOLIC],
	[0.012, 0.0067, 0.0067, 0.3, 0.0, WHITE],
	[0.560, 0.0067, 0.0108, 0.35, 0.0, MAPLE],
	[0.022, 0.0111, 0.0111, 0.25, 0.9, STEEL],
	[0.008, 0.0112, 0.0112, 0.3, 0.0, ORANGE],
	[0.110, 0.0112, 0.0120, 0.25, 0.0, GRAPHITE],
	[0.008, 0.0122, 0.0122, 0.3, 0.0, ORANGE],
	[0.200, 0.0121, 0.0134, 0.95, 0.0, BLACK],
	[0.008, 0.0136, 0.0136, 0.3, 0.0, ORANGE],
	[0.061, 0.0135, 0.0140, 0.25, 0.0, GRAPHITE],
	[0.020, 0.0141, 0.0134, 0.9, 0.0, BLACK],
]

static var _inlays := {}        # design id: texture of its forearm

var _cues := {}                 # play, break, jump (as in cues.rs): Node3D
var _design := ""
var _kind := "play"


func _ready() -> void:
	_cues["break"] = _turn(BREAK_CUE)
	_cues["jump"] = _turn(JUMP_CUE)
	dress(DESIGNS[0][0])


## The pieces along local +Z, tip at z = 0.
func _turn(pieces: Array) -> Node3D:
	var node := Node3D.new()
	var z := 0.0
	for s in pieces:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.height = s[0]
		cm.top_radius = s[1]       # CylinderMesh top = +Y end → rotated to −Z… see rotation below
		cm.bottom_radius = s[2]
		cm.radial_segments = 24
		cm.rings = 1
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.roughness = s[3]
		m.metallic = s[4]
		if s[0] > 0.02 and s[3] < 0.5 and s[4] == 0.0:   # lacquer
			m.clearcoat_enabled = true
			m.clearcoat = 0.8
		var paint: Color = Color.WHITE if s[5] is Texture2D else s[5]
		if s[5] is Texture2D:
			m.albedo_texture = s[5]
		m.albedo_color = paint.darkened(0.3)   # the lamps are strong: avoid burn-out
		mi.material_override = m
		# cylinder axis Y → local Z; rotating −90° about X sends +Y to −Z,
		# so the mesh's top (tip-end radius) faces z = 0 when centred at +h/2
		mi.rotation = Vector3(-PI * 0.5, 0, 0)
		mi.position.z = z + s[0] * 0.5
		node.add_child(mi)
		z += s[0]
	add_child(node)
	return node


static func _index_of(id: String) -> int:
	for i in DESIGNS.size():
		if DESIGNS[i][0] == id:
			return i
	return 0


static func name_of(id: String) -> String:
	return DESIGNS[_index_of(id)][1]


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
	if not _inlays.has(id):
		_inlays[id] = _points(d[2], wood, ring)
	_cues["play"] = _turn([
		[0.012, 0.0062, 0.0062, 0.9, 0.0, Color(0.12, 0.30, 0.60)],   # chalked leather
		[0.021, 0.0065, 0.0065, 0.3, 0.0, WHITE],
		[0.700, 0.0065, 0.0105, 0.35, 0.0, d[2]],
		[0.005, 0.0108, 0.0108, 0.25, 0.9, ring],
		[0.012, 0.0108, 0.0108, 0.3, 0.0, BLACK],
		[0.005, 0.0108, 0.0108, 0.25, 0.9, ring],
		[0.324, 0.0108, 0.0125, 0.25, 0.0, _inlays[id]],
		[0.006, 0.0126, 0.0126, 0.25, 0.9, ring],
		[0.250, 0.0125, 0.0135, 0.8, 0.0, d[4]],                       # wrap
		[0.006, 0.0136, 0.0136, 0.25, 0.9, ring],
		[0.040, 0.0135, 0.0138, 0.25, 0.0, wood],
		[0.004, 0.0139, 0.0139, 0.25, 0.9, ring],
		[0.012, 0.0138, 0.0139, 0.3, 0.0, WHITE],
		[0.004, 0.0140, 0.0140, 0.25, 0.9, ring],
		[0.068, 0.0139, 0.0145, 0.25, 0.0, wood],
		[0.006, 0.0146, 0.0146, 0.25, 0.9, ring],
		[0.012, 0.0145, 0.0140, 0.9, 0.0, BLACK],
	])
	take(_kind)


func take(kind: String) -> void:
	_kind = kind
	for k in _cues:
		_cues[k].visible = k == kind


## The forearm: four long points of the butt wood let into the front wood, edged
## with a veneer. A cylinder's side is the upper half of its texture, tip end first.
static func _points(front: Color, wood: Color, veneer: Color) -> ImageTexture:
	const W := 128
	const H := 512
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	img.fill(wood)
	for y in H / 2:
		var along := y / (H * 0.5)
		var half := clampf((along - 0.08) / 0.80, 0.0, 1.0) * W / 8.0   # half width of a point
		for x in W:
			var off := absf(fposmod(x + 0.5, W / 4.0) - W / 8.0)
			if off > half:
				img.set_pixel(x, y, front)
			elif off > half - 2.0 and along < 0.88:
				img.set_pixel(x, y, veneer)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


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
