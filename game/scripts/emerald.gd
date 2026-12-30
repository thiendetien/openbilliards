# Copyright (c) 2026 Bida Sim fork authors.
#
# emerald.gd — the Emerald Arena: a ring of desks with green screens and white lines of
# light, two leather armchairs, two television cameras, everything behind it in the dark.
# Made by tools/blender/emerald.py, light included; here it only gets its materials, as in
# studio.gd.
class_name Emerald
extends Hall

const EXPOSURE := 1.5
const PRINTS := 0.62                       # of that: the desks stay behind the table
const STANDS := 0.80
const HAZE := Vector3(0.0032, 0.0044, 0.0042)
const BACKDROP := Color(0.0026, 0.0036, 0.0036)


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load("res://assets/emerald/emerald.glb") as PackedScene).instantiate()
	var carpet := _shown("floor", false, EXPOSURE * 0.36 / 3.0)
	carpet.set_shader_parameter("grain", _ribs())
	carpet.set_shader_parameter("grain_scale", 1.6)
	carpet.set_shader_parameter("grain_depth", 0.42)
	var dress := {
		"floor": carpet, "stands": _shown("stands", false, EXPOSURE * STANDS / 3.5), "boards": _shown("art", true, EXPOSURE * PRINTS),
		"furniture": _shown("art", true, EXPOSURE * 0.75), "seats": _shown("art", true, EXPOSURE * STANDS), "rigging": _shown("art", true, EXPOSURE),
		"panels": Studio.lit(Color(1.75, 1.68, 1.56)), "lenses": Studio.lit(Color(2.4, 2.4, 2.2)), "beams": Studio.beam(),
	}
	(dress["beams"] as ShaderMaterial).set_shader_parameter("strength", 0.05)
	(dress["beams"] as ShaderMaterial).set_shader_parameter("warm", Color(0.62, 0.90, 0.80))
	wear(set_scene, dress, {"rigging": OPEN, "panels": OPEN, "lenses": OPEN, "beams": OPEN})


func _shown(picture: String, per_vertex: bool, gain: float) -> ShaderMaterial:
	var m := Studio.shown("res://assets/emerald/%s.webp" % picture, per_vertex, gain)
	m.set_shader_parameter("haze", HAZE)
	return m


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
