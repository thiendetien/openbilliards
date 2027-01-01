# Copyright (c) 2026 Bida Sim fork authors.
#
# hall_pictures.gd — takes the picture of each hall for the "Chọn bàn" screen:
#   godot --path . --script res://tools/hall_pictures.gd [-- hall ...]      -> assets/halls/*.webp
extends SceneTree

const SHOTS := {   # eye, what it looks at, fov
	"studio": [Vector3(3.1, 0.62, 3.0), Vector3(-0.35, 0.36, -0.3), 46.0],
	"hanoi": [Vector3(3.3, 0.95, 3.6), Vector3(-0.45, 0.62, -0.6), 52.0],
	"emerald": [Vector3(2.5, 1.00, 4.3), Vector3(-0.30, 0.10, -0.9), 54.0],
	"street": [Vector3(1.55, 0.92, 4.45), Vector3(-0.22, 0.30, -1.6), 54.0],
	"red": [Vector3(3.1, 0.75, 3.0), Vector3(-0.35, 0.40, -0.3), 46.0],
	"club": [Vector3(-2.2, 0.90, 3.7), Vector3(0.75, 0.22, -0.9), 58.0],
}

var top := Node3D.new()
var main: Node3D
var lamp := ArenaLamp.new()
var env := Environment.new()
var cam := Camera3D.new()
var hall: Node3D
var model: Node3D
var film := RackFilm.new()


func _init() -> void:
	await process_frame
	root.size = Vector2i(960, 540)
	await build()
	DirAccess.make_dir_recursive_absolute("res://assets/halls")
	for id: String in wanted():
		enter(id)
		cam.look_at_from_position(SHOTS[id][0], SHOTS[id][1])
		cam.fov = SHOTS[id][2]
		var img := await shot()
		img.resize(480, 270, Image.INTERPOLATE_LANCZOS)
		img.save_webp("res://assets/halls/%s.webp" % id, true, 0.88)
	main.free()
	quit()


## The halls named on the command line, or all of them.
static func wanted() -> Array:
	return Array(OS.get_cmdline_user_args()) if OS.get_cmdline_user_args() else SHOTS.keys()


func shot() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func enter(id: String) -> void:
	if hall:
		hall.free()
	hall = {"studio": Studio, "hanoi": Hanoi, "emerald": Emerald, "street": Street, "red": Theatre, "club": Club}[id].new()
	hall.position.y = -TableBuilder.BED_HEIGHT
	top.add_child(hall)
	lamp.set_shell_visible(not id in main.OWN_LAMP)
	env.background_color = hall.BACKDROP
	if hall.has_method("seen_from"):
		hall.seen_from(0.0)
	if model:
		model.free()
	model = main._lit_table(id)
	TableBuilder.use_lit(model != null)
	if model:
		top.add_child(model)
	else:
		model = load(main.TABLES.get(id, main.TABLE_MODEL)).instantiate()
		top.add_child(model)
		main._restyle(model)
	main.hall = hall
	main._mirror_hall(id)
	dress("light_grey" if id == "studio" else "tournament_blue")


func dress(id: String) -> void:
	var cloth: Color = ClothPicker.COLORS[ClothPicker.index_of(id)][2]
	TableBuilder.set_cloth_color(cloth)
	BallTextures.shadow().set_shader_parameter("cloth_tint", cloth)
	mirror(cloth)


## The table, the balls and the light as main.gd sets them up, without the game.
func build() -> void:
	root.add_child(top)
	main = load("res://scripts/main.gd").new()
	var k := Node3D.new()
	k.rotation.x = -PI * 0.5
	top.add_child(k)
	var sim := PoolSim.new()
	sim.new_rack_on(main.TABLE_ID, 1)
	var cloth: Color = ClothPicker.COLORS[ClothPicker.index_of("tournament_blue")][2]
	TableBuilder.build(k, JSON.parse_string(sim.table_json()), cloth, false)
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.83, 0.81)
	env.ambient_light_energy = 0.42
	var sky := ShaderMaterial.new()
	sky.shader = load("res://shaders/room_sky.gdshader")
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_hdr_threshold = 1.4
	var w := WorldEnvironment.new()
	w.environment = env
	top.add_child(w)
	root.msaa_3d = Viewport.MSAA_4X
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-PI * 0.5 + 0.25, 0.4, 0.0)
	fill.light_energy = 0.3
	top.add_child(fill)
	k.add_child(lamp)
	main.sim = sim
	main.kroot = k
	main.lamp = lamp
	main.ball_r = sim.ball_radius()
	main.ball_ids = sim.ball_ids()
	main._build_balls(await BallTextures.make(top, PackedInt32Array(range(16))))
	main._reset_orientation()
	main._apply_samples(sim.rest_samples())
	k.add_child(film)
	film.lay(main.ball_nodes[main.ball_ids.find(1)].position, main.ball_nodes[main.ball_ids.find(2)].position)
	cam.near = 0.02
	top.add_child(cam)


## What each ball shows of the others.
func mirror(cloth: Color) -> void:
	var at := PackedVector4Array()
	var lies := PackedVector4Array()
	for n: Node3D in main.ball_nodes:
		at.append(Vector4(n.global_position.x, n.global_position.y, n.global_position.z, 1))
		var q: Quaternion = main.kroot.quaternion * n.quaternion
		lies.append(Vector4(q.x, q.y, q.z, q.w))
	for n: Node3D in main.ball_nodes:
		var m: ShaderMaterial = n.material_override
		m.set_shader_parameter("balls", at)
		m.set_shader_parameter("lies", lies)
		m.set_shader_parameter("paint", main.ball_ids)
		m.set_shader_parameter("count", at.size())
		m.set_shader_parameter("cloth_tint", cloth)
