# Copyright (c) 2026 Bida Sim fork authors.
#
# splash.gd — takes the picture shown while the app loads, and how far everything in it is;
# splash.py then does what a lens does with that, the light, and the name:
#   godot --path . --script res://tools/splash.gd -- <folder>      -> <folder>/sharp.png, far.png
#   python tools/splash.py <folder>                                -> assets/splash.png
extends "res://tools/app_icon.gd"

const LIE := {9: Vector2(0, 0), 0: Vector2(-0.20, 0.36), 1: Vector2(0.12, 0.42), 3: Vector2(0.02, 0.75), 6: Vector2(0.34, 0.70), 5: Vector2(-0.10, 1.0)}
const FROM := Vector3(-0.030, 0.042, 0.25)


func _init() -> void:
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(2048, 1536)
	await build()
	film.visible = false
	await _fine()
	var s := PackedFloat64Array()
	for id in main.ball_ids:
		var at: Vector2 = LIE.get(id, Vector2(0.05 * id - 0.2, -1.2))
		s.append_array([at.x, at.y, main.ball_r, 1, 0, 0, 0, 0])
	main._apply_samples(s)
	for i in main.ball_ids.size():
		main.ball_nodes[i].visible = LIE.has(main.ball_ids[i])
		main.ball_shadows[i].visible = LIE.has(main.ball_ids[i])
	_face(9, FROM + Vector3(-0.02, 0.03, 0), -14)
	for id in [1, 3, 6, 5]:
		_face(id, FROM, id * 17)
	enter("red")
	cam.look_at_from_position(FROM, Vector3(0.042, 0.034, 0.0))
	cam.fov = 32
	var folder: String = OS.get_cmdline_user_args()[0]
	(await shot()).save_png(folder + "/sharp.png")
	top.add_child(_distance())
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	(await shot()).save_png(folder + "/far.png")
	main.free()
	quit()


## Covers the picture with 0.1 / metres.
func _distance() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var code := Shader.new()
	code.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, fog_disabled;
uniform sampler2D depth : hint_depth_texture;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	ALBEDO = vec3(clamp(0.1 / (-v.z / v.w), 0.0, 1.0));
	ALPHA = 1.0;
}"""
	var m := ShaderMaterial.new()
	m.shader = code
	m.render_priority = 127
	var n := MeshInstance3D.new()
	n.mesh = quad
	n.material_override = m
	n.extra_cull_margin = 16000
	return n
