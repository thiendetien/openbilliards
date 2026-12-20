# Copyright (c) 2026 Bida Sim fork authors.
#
# table_builder.gd — builds the table meshes from the KERNEL's own Table
# JSON (PoolSim.table_json()), in kernel coordinates (metres, z-up, origin
# at the table centre). The parent node is rotated -90° about X, so z here is
# "up" on screen. Cushion noses sit exactly on the kernel's segments: a ball
# visibly touches the rail where the physics says it does.
class_name TableBuilder
extends RefCounted

const CLOTH_COLOR := Color(0.05, 0.26, 0.42)
const CUSHION_COLOR := Color(0.04, 0.22, 0.36)
const WOOD_COLOR := Color(0.30, 0.13, 0.06)
const RAIL_WIDTH := 0.13        # wood rail, outside the cushion [m]
const CUSHION_DEPTH := 0.05     # cushion rubber, nose to rail [m]


static func _mat(color: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, rot_z: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = Vector3(0, 0, rot_z)
	parent.add_child(mi)
	return mi


static func build(parent: Node3D, table: Dictionary) -> void:
	var w: float = table["width"]
	var l: float = table["length"]
	var cloth := _mat(CLOTH_COLOR, 0.95)
	var cushion := _mat(CUSHION_COLOR, 0.9)
	var wood := _mat(WOOD_COLOR, 0.45)
	var pocket_mat := _mat(Color(0.01, 0.01, 0.01), 1.0)

	# bed: extends under the cushions so no gap shows
	var bed_w := w + 2.0 * CUSHION_DEPTH
	var bed_l := l + 2.0 * CUSHION_DEPTH
	_box(parent, Vector3(bed_w, bed_l, 0.04), Vector3(0, 0, -0.02), 0.0, cloth)

	# cushions: one box per kernel linear segment, nose on the segment line
	var nose_h := 0.0
	for seg in table["linear"]:
		var p1 := Vector2(seg["p1"]["x"], seg["p1"]["y"])
		var p2 := Vector2(seg["p2"]["x"], seg["p2"]["y"])
		var h: float = seg["height"]
		nose_h = max(nose_h, h)
		var d := p2 - p1
		var n := Vector2(-d.y, d.x).normalized()   # into the playing area
		var mid := (p1 + p2) * 0.5 - n * (CUSHION_DEPTH * 0.5)
		_box(parent, Vector3(d.length(), CUSHION_DEPTH, h * 1.15), Vector3(mid.x, mid.y, h * 1.15 * 0.5), d.angle(), cushion)

	# jaw arcs (pocket points): short cylinders at the kernel's arc centres
	for arc in table.get("circular", []):
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = arc["radius"]
		cm.bottom_radius = arc["radius"]
		cm.height = float(arc["height"]) * 1.15
		c.mesh = cm
		c.material_override = cushion
		c.position = Vector3(arc["center"]["x"], arc["center"]["y"], cm.height * 0.5)
		c.rotation = Vector3(PI * 0.5, 0, 0)   # cylinder axis Y → kernel Z
		parent.add_child(c)

	# wood rails around everything
	var top := nose_h * 1.15 + 0.004
	var outer_w := w + 2.0 * (CUSHION_DEPTH + RAIL_WIDTH)
	var outer_l := l + 2.0 * (CUSHION_DEPTH + RAIL_WIDTH)
	var rail_off_x := w * 0.5 + CUSHION_DEPTH + RAIL_WIDTH * 0.5
	var rail_off_y := l * 0.5 + CUSHION_DEPTH + RAIL_WIDTH * 0.5
	_box(parent, Vector3(RAIL_WIDTH, outer_l, top + 0.08), Vector3(-rail_off_x, 0, top * 0.5 - 0.04), 0.0, wood)
	_box(parent, Vector3(RAIL_WIDTH, outer_l, top + 0.08), Vector3(rail_off_x, 0, top * 0.5 - 0.04), 0.0, wood)
	_box(parent, Vector3(outer_w, RAIL_WIDTH, top + 0.08), Vector3(0, -rail_off_y, top * 0.5 - 0.04), 0.0, wood)
	_box(parent, Vector3(outer_w, RAIL_WIDTH, top + 0.08), Vector3(0, rail_off_y, top * 0.5 - 0.04), 0.0, wood)
	# table body under the bed
	_box(parent, Vector3(outer_w, outer_l, 0.2), Vector3(0, 0, -0.14), 0.0, wood)

	# pockets: black discs drawn just above everything they overlap
	for p in table["pockets"]:
		var pm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = p["radius"]
		cyl.bottom_radius = p["radius"]
		cyl.height = top + 0.01
		pm.mesh = cyl
		pm.material_override = pocket_mat
		pm.position = Vector3(p["center"]["x"], p["center"]["y"], cyl.height * 0.5 - 0.004)
		pm.rotation = Vector3(PI * 0.5, 0, 0)
		parent.add_child(pm)

	# diamonds (sights) on the rails: 3 per short side, 7 per long side
	var dmat := _mat(Color(0.95, 0.93, 0.85), 0.3)
	for i in range(1, 8):
		var y := -l * 0.5 + l * i / 8.0
		for sx in [-1.0, 1.0]:
			_box(parent, Vector3(0.012, 0.012, 0.002), Vector3(sx * rail_off_x, y, top + 0.04), PI * 0.25, dmat)
	for i in range(1, 4):
		var x := -w * 0.5 + w * i / 4.0
		for sy in [-1.0, 1.0]:
			_box(parent, Vector3(0.012, 0.012, 0.002), Vector3(x, sy * rail_off_y, top + 0.04), PI * 0.25, dmat)
