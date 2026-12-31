# Copyright (c) 2026 Bida Sim fork authors.
#
# club.gd — the Nine Ball Club: a big pool room late at night, tan leather benches along a blue
# mural, racks of cues, a bar, three more tables under dimmed lamps. Everything in it, light
# included, is made by tools/blender/club.py; here it only gets its materials (film_hall.gdshader).
class_name Club
extends Hall

const DIR := "res://assets/club/"
const BRIGHT := {"floor": 0.05}                            # studio_pack.py
const HAZE := Vector3(0.0040, 0.0044, 0.0054)
const BACKDROP := Color(0.020, 0.022, 0.028)
const LOW := Vector3(-6.8, -0.72, -5.0)
const HIGH := Vector3(10.8, 2.43, 5.0)
const UNDER_LAMPS := 1.74          # as the game's own lamp: gone for a camera above it


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load(DIR + "club.glb") as PackedScene).instantiate()
	var things := _shown("")
	var ceiling := _shown("")
	ceiling.set_shader_parameter("dim", 1.2)
	var walls := _shown("")
	walls.set_shader_parameter("soft", 1.5)       # behind the table: neither sharp nor bright
	walls.set_shader_parameter("dim", 0.70)
	var tables := _shown("")
	tables.set_shader_parameter("dim", 0.75)
	var carpet := _shown("floor")
	carpet.set_shader_parameter("dim", 1.35)
	carpet.set_shader_parameter("grain", load(DIR + "carpet.webp"))
	carpet.set_shader_parameter("grain_scale", 0.5)
	wear(set_scene, {
		"floor": carpet, "walls": walls, "ceiling": ceiling, "furniture": things, "tables": tables, "lamps": things,
	}, {"ceiling": 3.1, "lamps": UNDER_LAMPS})


func _shown(picture: String) -> ShaderMaterial:
	return baked(DIR, picture, BRIGHT.get(picture, 1.0), HAZE, LOW, HIGH)
