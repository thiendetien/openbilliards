# Copyright (c) 2026 Bida Sim fork authors.
#
# theatre.gd — the second hall: a small red velvet theatre with walnut panels and brass.
# Everything in it, light included, is made by tools/blender/theatre.py; here it only
# gets its materials (film_hall.gdshader).
class_name Theatre
extends Hall

const DIR := "res://assets/theatre/"
const BRIGHT := {"floor": 0.10, "stands": 0.10, "curtains": 0.30}            # studio_pack.py
const STANDS := 0.55                       # the rows of seats stay in the dusk behind the table
const HAZE := Vector3(0.0110, 0.0070, 0.0050)
const BACKDROP := Color(0.058, 0.035, 0.024)
const LOW := Vector3(-5.6, -0.72, -6.6)                    # the rail and the first rows, and the hoop of lamps
const HIGH := Vector3(5.6, 4.0, 6.6)


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load(DIR + "theatre.glb") as PackedScene).instantiate()
	var things := _shown("")
	things.set_shader_parameter("dim", 0.75)      # so many lamps behind the table
	var carpet := _shown("floor")
	carpet.set_shader_parameter("grain", ArenaRoom.weave())
	carpet.set_shader_parameter("grain_scale", 1.7)
	var seats := _shown("")
	var stands := _shown("stands")
	for m: ShaderMaterial in [seats, stands]:
		m.set_shader_parameter("dim", STANDS)
	wear(set_scene, {
		"floor": carpet, "stands": stands, "curtains": _shown("curtains"), "panels": things, "rigging": things, "seats": seats,
		"lenses": lit(Color(1.1, 0.88, 0.58)),
	}, {"rigging": OPEN, "lenses": OPEN})


func _shown(picture: String) -> ShaderMaterial:
	return baked(DIR, picture, BRIGHT.get(picture, 1.0), HAZE, LOW, HIGH)
