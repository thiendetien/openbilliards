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

const SEGMENTS := [
	# [length m, radius at tip end, radius at butt end, colour, roughness, metallic]
	[0.012, 0.0062, 0.0062, Color(0.12, 0.30, 0.60), 0.9, 0.0],   # tip
	[0.021, 0.0065, 0.0065, Color(0.93, 0.92, 0.88), 0.3, 0.0],   # ferrule
	[0.70, 0.0065, 0.0105, Color(0.86, 0.74, 0.55), 0.35, 0.0],   # maple shaft
	[0.022, 0.0108, 0.0108, Color(0.75, 0.76, 0.78), 0.25, 0.9],  # joint
	[0.33, 0.0108, 0.0125, Color(0.10, 0.05, 0.03), 0.25, 0.0],   # forearm
	[0.25, 0.0125, 0.0135, Color(0.03, 0.03, 0.03), 0.8, 0.0],    # wrap
	[0.14, 0.0135, 0.0145, Color(0.10, 0.05, 0.03), 0.25, 0.0],   # butt sleeve
	[0.012, 0.0145, 0.0140, Color(0.02, 0.02, 0.02), 0.9, 0.0],   # bumper
]


func _ready() -> void:
	# built along local +Z, tip at z = 0, butt toward +Z
	var z := 0.0
	for s in SEGMENTS:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.height = s[0]
		cm.top_radius = s[1]       # CylinderMesh top = +Y end → rotated to −Z… see rotation below
		cm.bottom_radius = s[2]
		cm.radial_segments = 20
		cm.rings = 1
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = (s[3] as Color).darkened(0.3)   # the lamps are strong: avoid burn-out
		m.roughness = s[4]
		m.metallic = s[5]
		if s == SEGMENTS[2] or s == SEGMENTS[4] or s == SEGMENTS[6]:
			m.clearcoat_enabled = true
			m.clearcoat = 0.8
		mi.material_override = m
		# cylinder axis Y → local Z; rotating −90° about X sends +Y to −Z,
		# so the mesh's top (tip-end radius) faces z = 0 when centred at +h/2
		mi.rotation = Vector3(-PI * 0.5, 0, 0)
		mi.position = Vector3(0, 0, z + s[0] * 0.5)
		add_child(mi)
		z += s[0]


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
