# Copyright (c) 2026 Bida Sim fork authors.
#
# theatre.gd — the second hall: a small red velvet theatre with walnut panels and brass.
# Everything in it, light included, is made by tools/blender/theatre.py; here it only
# gets its materials, as in studio.gd.
class_name Theatre
extends Node3D

const EXPOSURE := 1.5
const STANDS := 0.55                       # the rows of seats stay in the dark behind the table
const HAZE := Vector3(0.0120, 0.0050, 0.0032)
const BACKDROP := Color(0.0060, 0.0030, 0.0024)


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load("res://assets/theatre/theatre.glb") as PackedScene).instantiate()
	add_child(set_scene)
	var art := _shown("art", true, EXPOSURE)
	var carpet := _shown("floor", false, EXPOSURE * 0.8 / 6.0)
	carpet.set_shader_parameter("grain", ArenaRoom.weave())
	carpet.set_shader_parameter("grain_scale", 1.7)
	var dress := {
		"floor": carpet, "stands": _shown("stands", false, EXPOSURE * STANDS / 3.5), "curtains": _shown("curtains", false, EXPOSURE * 0.7 / 1.6),
		"panels": art, "rigging": art, "seats": _shown("art", true, EXPOSURE * STANDS),
		"lenses": Studio.lit(Color(2.6, 2.0, 1.2)), "beams": Studio.beam(),
	}
	for id: String in dress:
		var mi := set_scene.find_child(id, true, false) as MeshInstance3D
		mi.material_override = dress[id]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _shown(picture: String, per_vertex: bool, gain: float) -> ShaderMaterial:
	var m := Studio.shown("res://assets/theatre/%s.webp" % picture, per_vertex, gain)
	m.set_shader_parameter("haze", HAZE)
	return m
