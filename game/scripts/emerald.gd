# Copyright (c) 2026 Bida Sim fork authors.
#
# emerald.gd — the Emerald Arena: a ring of desks with green screens and white lines of
# light, two leather armchairs, two television cameras, rows of green seats in the dusk behind.
# Made by tools/blender/emerald.py, light included; here it only gets its materials
# (film_hall.gdshader), as in hanoi.gd.
class_name Emerald
extends Hall

const DIR := "res://assets/emerald/"
const BRIGHT := {"floor": 0.09, "stands": 0.020}            # studio_pack.py
const HAZE := Vector3(0.0068, 0.0072, 0.0068)
const BACKDROP := Color(0.046, 0.049, 0.046)
const LOW := Vector3(-6.4, -0.72, -8.0)                    # the seats, and the banks of lamps over it all
const HIGH := Vector3(6.4, 3.13, 8.0)


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load(DIR + "emerald.glb") as PackedScene).instantiate()
	var things := _shown("")
	var boards := _shown("")
	boards.set_shader_parameter("soft", 1.0)      # behind the table: not quite in focus
	var carpet := _shown("floor")
	carpet.set_shader_parameter("grain", _ribs())
	carpet.set_shader_parameter("grain_scale", 1.6)
	wear(set_scene, {
		"floor": carpet, "stands": _shown("stands"), "boards": boards, "furniture": things, "seats": things, "rigging": things,
		"panels": lit(Color(1.75, 1.68, 1.56)), "lenses": lit(Color(0.9, 0.88, 0.80)),
	}, {"rigging": OPEN, "panels": OPEN, "lenses": OPEN})


func _shown(picture: String) -> ShaderMaterial:
	return baked(DIR, picture, BRIGHT.get(picture, 1.0), HAZE, LOW, HIGH)


## The carpet: ribs along the table, each a row of loops, some lighter than others.
static func _ribs() -> ImageTexture:
	const N := 256
	const WIDE := 16           # a rib and the groove beside it [px]
	const LONG := 8            # a loop
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var loops := PackedFloat32Array()
	for i in (N / WIDE) * (N / LONG):
		loops.append(rng.randf_range(0.0, 0.34))
	var img := Image.create(N, N, false, Image.FORMAT_L8)
	for y in N:
		for x in N:
			var rib := x / WIDE
			var row := ((y + (rib % 2) * LONG / 2) % N) / LONG
			var across := absf((x % WIDE + 0.5) / WIDE * 2.0 - 1.0)      # 0 on the rib, 1 in the groove
			var v := 0.62 * smoothstep(0.92, 0.45, across) + loops[rib * (N / LONG) + row] * smoothstep(0.95, 0.5, across) + rng.randf_range(-0.07, 0.07)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
