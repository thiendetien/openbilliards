# Copyright (c) 2026 Bida Sim fork authors.
#
# arena_room.gd — the hall around the table: carpet, a low barrier, three tiers
# of empty seats and panelled walls, all left in the dark so the table stays the
# brightest thing. Drawn unlit by room.gdshader; the seats are one MultiMesh.
class_name ArenaRoom
extends Node3D

const PIT := Vector2(6.5, 7.3)     # half size of the open floor (x, z): the camera stays inside [m]
const TIERS := 3
const TIER_DEPTH := 0.85
const TIER_RISE := 0.34
const WALL_HEIGHT := 6.5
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
		for t in TIERS:
			var z := reach + 0.1 + t * TIER_DEPTH
			var w := width + 0.1 + t * TIER_DEPTH
			var h := 0.12 + t * TIER_RISE
			_box(tier, turn, Vector3((w + TIER_DEPTH) * 2.0, h, TIER_DEPTH), Vector3(0, h * 0.5, -(z + TIER_DEPTH * 0.5)))
			var count := int((w * 2.0 - 0.3) / SEAT_PITCH)
			for i in count:
				if i % (BLOCK + 1) == (count / 2) % (BLOCK + 1):
					continue   # an aisle, one of them in the middle
				var x := (i - count / 2) * SEAT_PITCH
				seats.append(Transform3D(turn, turn * Vector3(x, h, -(z + 0.45))))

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
