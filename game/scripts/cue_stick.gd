# Copyright (c) 2026 Bida Sim fork authors.
#
# cue_stick.gd — a procedural cue (tip, ferrule, maple shaft, joint, forearm,
# wrap, butt) posed in KERNEL space (child of the kernel node, z-up).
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

# the jump cue is the same cue without its forearm and butt sleeve: 1.02 m
const JUMP_LEAVES_OUT := [4, 5, 8, 9]

var _parts: Array[StandardMaterial3D] = []
var _design := ""
var _kind := "play"             # play, break or jump, as in cues.rs


func _ready() -> void:
	# built along local +Z, tip at z = 0, butt toward +Z
	# [length m, radius at tip end, radius at butt end, roughness, metallic]
	for s in [
		[0.012, 0.0062, 0.0062, 0.9, 0.0],     # tip
		[0.021, 0.0065, 0.0065, 0.3, 0.0],     # ferrule
		[0.70, 0.0065, 0.0105, 0.35, 0.0],     # shaft
		[0.022, 0.0108, 0.0108, 0.25, 0.9],    # joint
		[0.324, 0.0108, 0.0125, 0.25, 0.0],    # forearm
		[0.006, 0.0126, 0.0126, 0.25, 0.9],    # ring
		[0.25, 0.0125, 0.0135, 0.8, 0.0],      # wrap
		[0.006, 0.0136, 0.0136, 0.25, 0.9],    # ring
		[0.128, 0.0135, 0.0145, 0.25, 0.0],    # butt sleeve
		[0.006, 0.0146, 0.0146, 0.25, 0.9],    # ring
		[0.012, 0.0145, 0.0140, 0.9, 0.0],     # bumper
	]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.height = s[0]
		cm.top_radius = s[1]       # CylinderMesh top = +Y end → rotated to −Z… see rotation below
		cm.bottom_radius = s[2]
		cm.radial_segments = 20
		cm.rings = 1
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.roughness = s[3]
		m.metallic = s[4]
		if s[0] > 0.1 and s[3] < 0.5:   # lacquered wood
			m.clearcoat_enabled = true
			m.clearcoat = 0.8
		mi.material_override = m
		_parts.append(m)
		# cylinder axis Y → local Z; rotating −90° about X sends +Y to −Z,
		# so the mesh's top (tip-end radius) faces z = 0 when centred at +h/2
		mi.rotation = Vector3(-PI * 0.5, 0, 0)
		add_child(mi)
	dress(DESIGNS[0][0])


static func _index_of(id: String) -> int:
	for i in DESIGNS.size():
		if DESIGNS[i][0] == id:
			return i
	return 0


static func name_of(id: String) -> String:
	return DESIGNS[_index_of(id)][1]


func dress(id: String) -> void:
	_design = id
	_build()


func take(kind: String) -> void:
	if kind != _kind:
		_kind = kind
		_build()


func _build() -> void:
	var d: Array = DESIGNS[_index_of(_design)]
	var wood: Color = d[3] if _kind != "break" else Color(0.05, 0.052, 0.06)
	var ring: Color = d[5]
	var colors := [
		Color(0.12, 0.30, 0.60) if _kind == "play" else Color(0.62, 0.42, 0.24),   # leather, or hard phenolic
		Color(0.93, 0.92, 0.88), d[2], ring, wood, ring, d[4], ring, wood, ring,
		Color(0.02, 0.02, 0.02),
	]
	var z := 0.0
	for i in _parts.size():
		var mi := get_child(i) as MeshInstance3D
		mi.visible = _kind != "jump" or not i in JUMP_LEAVES_OUT
		if mi.visible:
			var h: float = (mi.mesh as CylinderMesh).height
			mi.position.z = z + h * 0.5
			z += h
		_parts[i].albedo_color = (colors[i] as Color).darkened(0.3)   # the lamps are strong: avoid burn-out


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


func pose(center: Vector3, r: float, phi: float, theta: float, a: float, b: float, pull: float) -> void:
	var t := strike_dir(phi, theta)
	var tip := contact_point(center, r, phi, theta, a, b) - t * (pull + 0.002)
	position = tip
	# local −Z must point along t (toward the ball): looking_at gives −Z → target
	basis = Basis.looking_at(t, Vector3(0, 0, 1) if abs(t.z) < 0.99 else Vector3(1, 0, 0))
