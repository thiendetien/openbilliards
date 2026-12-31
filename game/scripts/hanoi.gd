# Copyright (c) 2026 Bida Sim fork authors.
#
# hanoi.gd — the big hall: a red carpet in a rounded ring of printed boards, printed walls
# with white stairs, galleries, a red truss under a sky of small lights. Two banks of lamps
# light the table; the hall round it stays dim. Everything in it, light included, is made by
# tools/blender/hanoi.py; here it only gets its materials (film_hall.gdshader).
class_name Hanoi
extends Hall

const DIR := "res://assets/hanoi/"
const BRIGHT := {"floor": 0.13, "stands": 0.065}            # studio_pack.py
const HAZE := Vector3(0.0088, 0.0066, 0.0063)
const BACKDROP := Color(0.066, 0.046, 0.043)
const LOW := Vector3(-8.2, -0.72, -10.4)                   # the walls, and the banks of lamps over it all
const HIGH := Vector3(8.2, 3.13, 10.4)


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load(DIR + "hanoi.glb") as PackedScene).instantiate()
	var things := _shown("")
	var boards := _shown("")
	boards.set_shader_parameter("soft", 1.0)      # behind the table: not quite in focus
	var ends := _shown("")
	ends.set_shader_parameter("soft", 1.3)
	var carpet := _shown("floor")
	carpet.set_shader_parameter("grain", ArenaRoom.weave())
	carpet.set_shader_parameter("grain_scale", 1.7)
	wear(set_scene, {
		"floor": carpet, "stands": _shown("stands"), "boards": boards, "ends": ends, "rigging": things, "seats": things, "bowl": things,
		"panels": Studio.lit(Color(1.75, 1.70, 1.62)), "lenses": Studio.lit(Color(0.9, 0.84, 0.76)),
	}, {"rigging": OPEN, "panels": OPEN, "lenses": OPEN})


## A picture of the light, or without one: what has its light at its corners.
func _shown(picture: String) -> ShaderMaterial:
	var m := film(DIR, "res://shaders/film_hall.gdshader")
	m.set_shader_parameter("closed", true)
	m.set_shader_parameter("room_low", LOW)
	m.set_shader_parameter("room_high", HIGH)
	m.set_shader_parameter("haze", HAZE)
	if picture == "":
		m.set_shader_parameter("per_vertex", true)
		m.set_shader_parameter("art", load(DIR + "art.webp"))
	else:
		m.set_shader_parameter("picture", load(DIR + picture + ".webp"))
		m.set_shader_parameter("bright", BRIGHT[picture])
	return m
