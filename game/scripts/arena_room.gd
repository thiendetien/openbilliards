# Copyright (c) 2026 Bida Sim fork authors.
#
# arena_room.gd — the hall around the table: carpet, a low barrier with a truss on
# it, three tiers of seats with spectators, lit aisles, doors and panelled walls, all
# left in the dark so the table stays the brightest thing. Drawn unlit by room.gdshader; the seats are one MultiMesh.
class_name ArenaRoom
extends Node3D

const PIT := Vector2(6.5, 7.3)     # half size of the open floor (x, z): the camera stays inside [m]
const TIERS := 3
const TIER_DEPTH := 0.85
const TIER_RISE := 0.34
const WALL_HEIGHT := 6.5
const TRUSS_LOW := 0.86            # middles of its two tubes [m]
const TRUSS_HIGH := 1.10
const SEAT_PITCH := 0.56
const BLOCK := 9                   # seats between two aisles


func _ready() -> void:   # origin: the floor under the middle of the table
	var deep := TIERS * TIER_DEPTH + 0.25             # barrier to wall
	var half := PIT + Vector2(deep, deep)

	var carpet := _mat(Color(0.28, 0.37, 0.66), 1)
	carpet.set_shader_parameter("weave", _weave())
	var fm := PlaneMesh.new()
	fm.size = half * 2.0
	_add(fm, carpet, Vector3.ZERO)

	var wall := _mat(Color(0.42, 0.33, 0.27), 2)
	var tier := _mat(Color(0.25, 0.25, 0.27))
	var barrier := _mat(Color(0.10, 0.17, 0.50), 3)
	var trim := _mat(Color(0.62, 0.52, 0.36))
	var metal := _mat(Color(0.55, 0.56, 0.60), 4)
	var glow := _mat(Color(0.20, 0.22, 1.0), 5)
	var people := _mat(Color.WHITE, 6)
	var crowd := RandomNumberGenerator.new()
	crowd.seed = 21
	var struts: Array[Transform3D] = []
	var seats: Array[Transform3D] = []
	for side in 4:
		# in this side's own frame the table is towards +z, the wall towards -z
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		var long := side % 2 == 1                     # the walls at ±x run along z
		var reach := PIT.x if long else PIT.y         # table to barrier
		var width := PIT.y if long else PIT.x         # half length of the barrier
		var wm := QuadMesh.new()
		wm.size = Vector2((width + deep) * 2.0, WALL_HEIGHT)
		_add(wm, wall, turn * Vector3(0, WALL_HEIGHT * 0.5, -(reach + deep)), turn)
		_box(barrier, turn, Vector3(width * 2.0, 0.78, 0.06), Vector3(0, 0.39, -reach))
		_box(trim, turn, Vector3(width * 2.0 + 0.06, 0.03, 0.09), Vector3(0, 0.795, -reach))
		for y in [TRUSS_LOW, TRUSS_HIGH]:
			_tube(metal, turn, width * 2.0 + 0.05, Vector3(0, y, -reach))
		var bays := int(width * 2.0 / 0.42)
		for i in bays:
			var x0 := (float(i) / bays - 0.5) * width * 2.0
			var x1 := (float(i + 1) / bays - 0.5) * width * 2.0
			var from := Vector3(x0, TRUSS_LOW if i % 2 == 0 else TRUSS_HIGH, -reach)
			var to := Vector3(x1, TRUSS_HIGH if i % 2 == 0 else TRUSS_LOW, -reach)
			struts.append(Transform3D(turn * Basis(Quaternion(Vector3.UP, from.direction_to(to)))
				* Basis.from_scale(Vector3(1, from.distance_to(to), 1)), turn * (from + to) * 0.5))
		_door(turn, reach + deep, tier)
		var here: Array[Transform3D] = []
		for t in TIERS:
			var z := reach + 0.1 + t * TIER_DEPTH
			var w := width + 0.1 + t * TIER_DEPTH
			var h := 0.12 + t * TIER_RISE
			_box(tier, turn, Vector3((w + TIER_DEPTH) * 2.0, h, TIER_DEPTH), Vector3(0, h * 0.5, -(z + TIER_DEPTH * 0.5)))
			var count := int((w * 2.0 - 0.3) / SEAT_PITCH)
			for i in count:
				if i % (BLOCK + 1) == (count / 2) % (BLOCK + 1):
					# an aisle, one of them in the middle: a half step and two lit edges
					var ax := (i - count / 2) * SEAT_PITCH
					var up := 0.12 if t == 0 else TIER_RISE
					_box(glow, turn, Vector3(0.48, 0.022, 0.02), Vector3(ax, h - 0.012, -(z - 0.005)))
					if t > 0:
						_box(tier, turn, Vector3(0.50, up * 0.5, 0.28), Vector3(ax, h - up * 0.75, -(z - 0.14)))
						_box(glow, turn, Vector3(0.48, 0.022, 0.02), Vector3(ax, h - up * 0.5 - 0.012, -(z - 0.285)))
					continue
				var x := (i - count / 2) * SEAT_PITCH
				here.append(Transform3D(turn, turn * Vector3(x, h, -(z + 0.45))))
		Spectators.seat(self, here, people, crowd)
		seats.append_array(here)

	var rod := CylinderMesh.new()
	rod.top_radius = 0.012
	rod.bottom_radius = 0.012
	rod.height = 1.0
	rod.radial_segments = 6
	rod.rings = 0
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.mesh = rod
	sm.instance_count = struts.size()
	for i in struts.size():
		sm.set_instance_transform(i, struts[i])
	var si := MultiMeshInstance3D.new()
	si.multimesh = sm
	si.material_override = metal
	si.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(si)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _seat()
	mm.instance_count = seats.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in seats.size():
		mm.set_instance_transform(i, seats[i])
		var v := rng.randf_range(0.8, 1.15)
		mm.set_instance_color(i, Color(v, v, v))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat(Color(0.55, 0.20, 0.17))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _mat(paint: Color, kind := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/room.gdshader")
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("paint", paint)
	m.set_shader_parameter("floor_y", global_position.y)
	m.set_shader_parameter("lamp_h", TableBuilder.BED_HEIGHT + ArenaLamp.HEIGHT)
	m.set_shader_parameter("table_half", ArenaLamp.HALF)
	return m


func _add(mesh: Mesh, mat: Material, at: Vector3, turn := Basis()) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(turn, at)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _box(mat: Material, turn: Basis, size: Vector3, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	_add(b, mat, turn * at, turn)


func _tube(mat: Material, turn: Basis, long: float, at: Vector3) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.032
	c.bottom_radius = 0.032
	c.height = long
	c.radial_segments = 12
	c.rings = 0
	_add(c, mat, turn * at, turn * Basis(Vector3.BACK, PI * 0.5))


## The way out at the top of the middle aisle, with its lit sign.
func _door(turn: Basis, wall: float, frame: Material) -> void:
	var y := 0.12 + (TIERS - 1) * TIER_RISE
	_box(frame, turn, Vector3(1.16, 2.14, 0.04), Vector3(0, y + 1.07, -(wall - 0.02)))
	_box(_mat(Color(0.03, 0.03, 0.035)), turn, Vector3(1.04, 2.08, 0.05), Vector3(0, y + 1.04, -(wall - 0.025)))
	var sign_mat := _mat(Color(0.02, 0.42, 0.16), 5)
	_box(sign_mat, turn, Vector3(0.62, 0.22, 0.05), Vector3(0, y + 2.34, -(wall - 0.06)))
	var text := Label3D.new()
	text.text = "LỐI RA"
	text.font = UiKit.HEAD
	text.font_size = 64
	text.pixel_size = 0.0022
	text.outline_size = 0
	text.modulate = Color(0.92, 1.0, 0.94)
	text.transform = Transform3D(turn, turn * Vector3(0, y + 2.34, -(wall - 0.09)))
	add_child(text)


## A seat facing +z (the table), standing on y = 0.
static func _seat() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in [
		[Vector3(0.46, 0.50, 0.07), Vector3(0, 0.66, -0.20), -0.16],    # back
		[Vector3(0.46, 0.09, 0.42), Vector3(0, 0.42, 0.03), -0.06],     # cushion
		[Vector3(0.05, 0.60, 0.36), Vector3(-0.27, 0.30, -0.03), 0.0],  # arm
	]:
		var b := BoxMesh.new()
		b.size = part[0]
		st.append_from(b, 0, Transform3D(Basis(Vector3.RIGHT, part[2]), part[1]))
	return st.commit()


## Carpet pile: grey noise over a faint check, with mipmaps.
static func _weave() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y in 256:
		for x in 256:
			var v := 0.5 + rng.randf_range(-0.32, 0.32) + (0.08 if ((x >> 2) + (y >> 2)) % 2 == 0 else -0.08)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
