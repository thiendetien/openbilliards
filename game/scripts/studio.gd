# Copyright (c) 2026 Bida Sim fork authors.
#
# studio.gd — the first hall: a dark television studio. Everything in it, light
# included, is made by tools/blender/studio.py; here it only gets its materials
# (film_hall.gdshader).
class_name Studio
extends Hall

const HIDE_RIG := 1.79                     # the underside of its lamp above the floor: from higher up it hides the table
const DIR := "res://assets/studio/"
const BRIGHT := {"floor": 0.10, "stands": 0.10, "curtains": 0.30}            # studio_pack.py
const STANDS := 0.50                       # the rows of seats stay in the dusk behind the table
const HAZE := Vector3(0.0050, 0.0056, 0.0072)
const BACKDROP := Color(0.034, 0.038, 0.049)
const LOW := Vector3(-6.2, -0.72, -7.0)                    # the first rows, and the truss
const HIGH := Vector3(6.2, 4.5, 7.0)


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load(DIR + "studio.glb") as PackedScene).instantiate()
	var things := _shown("")
	var prints := _shown("")
	prints.set_shader_parameter("soft", 0.8)      # behind the table: not quite in focus
	var stage := _shown("floor")
	stage.set_shader_parameter("grain", ArenaRoom.weave())
	stage.set_shader_parameter("grain_scale", 1.7)
	stage.set_shader_parameter("dado", -0.70)      # rubber tiles, smooth enough to shine
	var seats := _shown("")
	var stands := _shown("stands")
	for m: ShaderMaterial in [seats, stands]:
		m.set_shader_parameter("dim", STANDS)
	wear(set_scene, {
		"floor": stage, "stands": stands, "curtains": _shown("curtains"),
		"rigging": things, "furniture": prints, "rig": things, "seats": seats,
		"panels": lit(Color(1.75, 1.70, 1.62)), "lenses": lit(Color(1.1, 0.95, 0.70)),
	}, {"rig": HIDE_RIG, "panels": HIDE_RIG, "rigging": OPEN, "lenses": OPEN})


func _shown(picture: String) -> ShaderMaterial:
	return baked(DIR, picture, BRIGHT.get(picture, 1.0), HAZE, LOW, HIGH)
