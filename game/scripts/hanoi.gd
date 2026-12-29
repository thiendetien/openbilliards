# Copyright (c) 2026 Bida Sim fork authors.
#
# hanoi.gd — the big hall: a red carpet in a rounded ring of printed boards, printed walls
# with white stairs, galleries, a red truss under a sky of small lights. Everything in it,
# light included, is made by tools/blender/hanoi.py; here it only gets its materials, as
# in studio.gd.
class_name Hanoi
extends Node3D

const EXPOSURE := 1.5
const PRINTS := 0.54                       # of that: the boards and walls stay behind the table
const STANDS := 1.10                       # the rows of seats
const HAZE := Vector3(0.0050, 0.0036, 0.0062)
const BACKDROP := Color(0.0040, 0.0036, 0.0060)


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load("res://assets/hanoi/hanoi.glb") as PackedScene).instantiate()
	add_child(set_scene)
	var art := _shown("art", true, EXPOSURE * PRINTS)
	var carpet := _shown("floor", false, EXPOSURE * 0.30 / 1.7)
	carpet.set_shader_parameter("grain", ArenaRoom.weave())
	carpet.set_shader_parameter("grain_scale", 1.7)
	var dress := {
		"floor": carpet, "stands": _shown("stands", false, EXPOSURE * STANDS / 3.5), "boards": art, "ends": art, "rigging": _shown("art", true, EXPOSURE),
		"seats": _shown("art", true, EXPOSURE * STANDS), "bowl": _shown("art", true, EXPOSURE * 0.8), "panels": Studio.lit(Color(1.75, 1.70, 1.62)),
		"lenses": Studio.lit(Color(3.0, 2.8, 2.6)), "beams": Studio.beam(),
	}
	for id: String in dress:
		var mi := set_scene.find_child(id, true, false) as MeshInstance3D
		mi.material_override = dress[id]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _shown(picture: String, per_vertex: bool, gain: float) -> ShaderMaterial:
	var m := Studio.shown("res://assets/hanoi/%s.webp" % picture, per_vertex, gain)
	m.set_shader_parameter("haze", HAZE)
	return m
