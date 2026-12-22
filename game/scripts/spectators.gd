# Copyright (c) 2026 Bida Sim fork authors.
#
# spectators.gd — the people in the stands: a few sitting poses made of simple
# rounded shapes, each pose one MultiMesh per stand. room.gdshader paints them:
# UV.x says which part a vertex is, the instance colour is the shirt, the instance
# data (skin, hair, trousers, phase of the breathing).
class_name Spectators

enum { SHIRT, SKIN, HAIR, TROUSERS, SHOES, FOREARM }

const FILLED := 0.72               # of the seats
const SHIRTS := [Color(0.75, 0.75, 0.78), Color(0.10, 0.11, 0.14), Color(0.13, 0.20, 0.42), Color(0.45, 0.10, 0.11),
	Color(0.16, 0.32, 0.24), Color(0.52, 0.42, 0.28), Color(0.30, 0.31, 0.34), Color(0.42, 0.52, 0.66)]
# elbow and hand of the right arm (+x), then of the left; how far the body leans forward
const POSES := [
	[Vector3(0.25, 0.76, -0.04), Vector3(0.11, 0.63, 0.20), Vector3(-0.25, 0.76, -0.04), Vector3(-0.11, 0.63, 0.20), 0.0],   # hands on the lap
	[Vector3(0.25, 0.78, 0.04), Vector3(-0.10, 0.84, 0.13), Vector3(-0.25, 0.78, 0.04), Vector3(0.10, 0.80, 0.15), -0.04],   # arms crossed
	[Vector3(0.20, 0.66, 0.24), Vector3(0.03, 0.70, 0.40), Vector3(-0.20, 0.66, 0.24), Vector3(-0.03, 0.70, 0.41), 0.38],    # elbows on the knees
	[Vector3(0.19, 0.76, 0.12), Vector3(0.05, 1.05, 0.10), Vector3(-0.24, 0.76, 0.02), Vector3(0.12, 0.74, 0.14), 0.06],     # chin in the hand
]

static var _meshes: Array[ArrayMesh] = []


## People on some of `seats` (all of one stand), as children of `parent`.
static func seat(parent: Node3D, seats: Array[Transform3D], mat: Material, rng: RandomNumberGenerator) -> void:
	if _meshes.is_empty():
		for pose in POSES:
			_meshes.append(_person(pose))
	var by_pose: Array = [[], [], [], []]
	for s in seats:
		if rng.randf() < FILLED:
			var look := clampf(s.origin.dot(s.basis.x) * -0.05, -0.3, 0.3)      # towards the table
			var size := rng.randf_range(0.93, 1.05)
			var turn := Basis(Vector3.UP, look + rng.randf_range(-0.12, 0.12)).scaled(Vector3(size * rng.randf_range(0.94, 1.12), size, size))
			by_pose[rng.randi() % 4].append(Transform3D(s.basis * turn, s.origin))
	for k in 4:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _meshes[k]
		mm.instance_count = by_pose[k].size()
		for i in by_pose[k].size():
			mm.set_instance_transform(i, by_pose[k][i])
			mm.set_instance_color(i, SHIRTS[rng.randi() % SHIRTS.size()])
			mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


## Someone sitting on an ArenaRoom seat, facing +z, feet on y = 0.
static func _person(pose: Array) -> ArrayMesh:
	var a := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
	var hip := Vector3(0, 0.54, -0.06)
	var lean := Transform3D(Basis(Vector3.RIGHT, pose[4]), hip) * Transform3D(Basis(), -hip)
	var chest := CylinderMesh.new()
	chest.top_radius = 0.175
	chest.bottom_radius = 0.145
	chest.height = 0.46
	chest.radial_segments = 10
	chest.rings = 1
	_put(a, chest, lean * Transform3D(Basis.from_scale(Vector3(1, 1, 0.62)), Vector3(0, 0.77, -0.07)), SHIRT)
	_limb(a, lean * Vector3(-0.15, 1.0, -0.07), lean * Vector3(0.15, 1.0, -0.07), 0.068, SHIRT)
	_limb(a, lean * Vector3(0, 1.0, -0.06), lean * Vector3(0, 1.13, -0.045), 0.048, SKIN)
	_ball(a, lean * Vector3(0, 1.205, -0.03), Vector3(0.080, 0.108, 0.094), SKIN)
	_ball(a, lean * Vector3(0, 1.232, -0.050), Vector3(0.087, 0.100, 0.096), HAIR)
	_ball(a, Vector3(0, 0.55, -0.05), Vector3(0.175, 0.10, 0.15), TROUSERS)
	for s in [1, -1]:
		var elbow: Vector3 = pose[0 if s == 1 else 2]
		var hand: Vector3 = pose[1 if s == 1 else 3]
		_limb(a, lean * Vector3(s * 0.19, 0.99, -0.07), elbow, 0.050, SHIRT)
		_limb(a, elbow, hand, 0.037, FOREARM)
		_ball(a, hand, Vector3(0.043, 0.043, 0.043), SKIN)
		var knee := Vector3(s * 0.12, 0.53, 0.33)
		var heel := Vector3(s * 0.12, 0.09, 0.31)
		_limb(a, Vector3(s * 0.09, 0.545, -0.02), knee, 0.074, TROUSERS)
		_limb(a, knee, heel, 0.052, TROUSERS)
		_ball(a, heel + Vector3(0, -0.045, 0.05), Vector3(0.045, 0.045, 0.12), SHOES)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = a[0]
	arrays[Mesh.ARRAY_NORMAL] = a[1]
	arrays[Mesh.ARRAY_TEX_UV] = a[2]
	arrays[Mesh.ARRAY_INDEX] = a[3]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _limb(a: Array, from: Vector3, to: Vector3, r: float, part: int) -> void:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = from.distance_to(to) + r * 2.0
	c.radial_segments = 7
	c.rings = 1
	_put(a, c, Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(to))), (from + to) * 0.5), part)


static func _ball(a: Array, at: Vector3, size: Vector3, part: int) -> void:
	var b := SphereMesh.new()
	b.radius = 1.0
	b.height = 2.0
	b.radial_segments = 10
	b.rings = 5
	_put(a, b, Transform3D(Basis.from_scale(size), at), part)


static func _put(a: Array, mesh: PrimitiveMesh, xf: Transform3D, part: int) -> void:
	var src := mesh.get_mesh_arrays()
	var first: int = a[0].size()
	var nb := xf.basis.inverse().transposed()
	for v in src[Mesh.ARRAY_VERTEX]:
		a[0].append(xf * v)
		a[2].append(Vector2(part, 0))
	for v in src[Mesh.ARRAY_NORMAL]:
		a[1].append((nb * v).normalized())
	for i in src[Mesh.ARRAY_INDEX]:
		a[3].append(first + i)
