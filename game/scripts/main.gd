# Copyright (c) 2026 Bida Sim fork authors.
#
# main.gd — step 1 prototype: a 9-ball rack from the native pool-core kernel,
# aim with the mouse/finger, pick power, shoot, and play back the kernel's
# shot record in real time. Everything physical comes from PoolSim (Rust);
# this script only draws and handles input.
#
# Kernel space: metres, z-up, origin at the table centre, +y toward the rack.
# `kroot` is rotated -90° about X, so kernel positions/quaternions are used
# verbatim inside it.
#
# Command-line (after `--`): --autoshoot  break automatically,
#   --screenshot=PATH  save a frame to PATH ~1.5 s after the break and quit.
extends Node3D

enum State { AIM, PLAYBACK }

const V_MIN := 0.5
const V_MAX := 9.0

var sim: PoolSim
var kroot: Node3D
var ball_nodes: Array[Node3D] = []
var ball_ids: PackedInt32Array
var ball_r := 0.028575
var table_len := 2.54
var state := State.AIM
var t := 0.0
var phi := PI * 0.5          # aim azimuth, kernel frame (+y = toward rack)
var power := 6.0             # cue speed m/s
var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := 0.72
var cam_dist := 3.45
var aim_line: MeshInstance3D
var hud: Label
var power_slider: HSlider
var shoot_btn: Button
var args := {}
var shot_count := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"

	cam_yaw = float(args.get("yaw", str(cam_yaw)))
	cam_pitch = float(args.get("pitch", str(cam_pitch)))
	cam_dist = float(args.get("dist", str(cam_dist)))
	sim = PoolSim.new()
	sim.new_rack(int(args.get("seed", "1")))
	ball_r = sim.ball_radius()
	ball_ids = sim.ball_ids()

	kroot = Node3D.new()
	kroot.rotation = Vector3(-PI * 0.5, 0, 0)
	add_child(kroot)

	var table: Dictionary = JSON.parse_string(sim.table_json())
	table_len = table["length"]
	var model := _load_table_model()
	TableBuilder.build(kroot, table, Color(0.035, 0.20, 0.36), model == null)
	_build_env()
	var tex: Dictionary = await BallTextures.make(self, ball_ids)
	_build_balls(tex)
	_build_aim_line()
	_build_hud()
	_apply_samples(sim.rest_samples())
	_update_aim_line()

	if args.has("autoshoot") or args.has("screenshot"):
		power = 8.0
		phi = PI * 0.5
		_shoot()


const TABLE_MODEL := "res://assets/table/table_modern.glb"


## The decorative table shell built in Blender (tools/blender/build_table_modern.py)
## around the kernel geometry. glTF is Y-up, which already matches the world
## mapping of `kroot`, so it sits at the scene root untransformed.
func _load_table_model() -> Node3D:
	if args.has("nomodel") or not ResourceLoader.exists(TABLE_MODEL):
		return null
	var scene: PackedScene = load(TABLE_MODEL)
	var inst := scene.instantiate() as Node3D
	add_child(inst)
	_restyle(inst)
	for n in String(args.get("hide", "")).split(",", false):   # debug: --hide=Body,Pockets
		var h := inst.find_child(n, true, false)
		if h:
			h.visible = false
	return inst


## Replace the exported flat colours with richer Godot materials, by name.
func _restyle(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			var repl := _material_for(m.resource_name if m else "")
			if repl:
				mi.set_surface_override_material(i, repl)
	for c in node.get_children():
		_restyle(c)


func _material_for(name: String) -> Material:
	match name:
		"BS_Rail":
			var noise := FastNoiseLite.new()
			noise.frequency = 0.02
			var tex := NoiseTexture2D.new()
			tex.width = 1024
			tex.height = 32          # stretched: brushed grain
			tex.seamless = true
			tex.noise = noise
			var g := Gradient.new()
			g.set_color(0, Color(0.035, 0.035, 0.04))
			g.set_color(1, Color(0.11, 0.11, 0.12))
			tex.color_ramp = g
			var m := StandardMaterial3D.new()
			m.albedo_texture = tex
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(1.5, 1.5, 1.5)
			m.metallic = 0.35
			m.roughness = 0.42
			return m
		"BS_Casting":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.78, 0.79, 0.81)
			m.metallic = 0.9
			m.roughness = 0.3
			return m
		"BS_Pocket":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.012, 0.012, 0.012)
			m.roughness = 0.7
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"BS_Diamond":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.92, 0.92, 0.95)
			m.roughness = 0.2
			m.metallic = 0.3
			return m
		"BS_Body", "BS_Pedestal":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.9, 0.9, 0.89)
			m.roughness = 0.3
			m.clearcoat_enabled = true
			m.clearcoat = 0.7
			return m
	return null


func _build_env() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.011, 0.01)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.7, 0.62)
	e.ambient_light_energy = 0.18
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	e.glow_enabled = true
	e.glow_intensity = 0.25
	e.glow_hdr_threshold = 1.2
	env.environment = e
	add_child(env)

	# pool-hall lamp (the shade model comes later from Blender): three spots shining down
	# (built in kernel space: -z is down, a SpotLight3D shines along its -z)
	for y in [-table_len * 0.25, 0.0, table_len * 0.25]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(0, y, 0.95)
		spot.spot_range = 2.6
		spot.spot_angle = 58.0
		spot.spot_angle_attenuation = 0.7
		spot.spot_attenuation = 0.5
		spot.light_energy = 1.25
		spot.shadow_bias = 0.05
		spot.light_color = Color(1.0, 0.96, 0.88)
		spot.shadow_enabled = true
		spot.shadow_blur = 1.5
		kroot.add_child(spot)

	cam = Camera3D.new()
	cam.fov = 42
	add_child(cam)
	_update_camera()


func _build_balls(tex: Dictionary) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = ball_r
	mesh.height = ball_r * 2.0
	mesh.radial_segments = 48
	mesh.rings = 24
	for id in ball_ids:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex[id]
		m.roughness = 0.08
		m.metallic_specular = 0.7
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		m.clearcoat_roughness = 0.03
		n.material_override = m
		kroot.add_child(n)
		ball_nodes.append(n)


func _build_aim_line() -> void:
	aim_line = MeshInstance3D.new()
	aim_line.mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aim_line.material_override = m
	kroot.add_child(aim_line)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(16, 12)
	hud.add_theme_font_size_override("font_size", 20)
	layer.add_child(hud)

	var box := HBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = -330
	box.offset_right = 330
	box.offset_top = -84
	box.offset_bottom = -20
	box.add_theme_constant_override("separation", 16)
	layer.add_child(box)

	var lbl := Label.new()
	lbl.text = "Lực"
	lbl.add_theme_font_size_override("font_size", 22)
	box.add_child(lbl)
	power_slider = HSlider.new()
	power_slider.min_value = V_MIN
	power_slider.max_value = V_MAX
	power_slider.step = 0.1
	power_slider.value = power
	power_slider.custom_minimum_size = Vector2(360, 56)
	power_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	power_slider.value_changed.connect(func(v): power = v)
	box.add_child(power_slider)
	shoot_btn = Button.new()
	shoot_btn.text = "ĐÁNH"
	shoot_btn.custom_minimum_size = Vector2(150, 64)
	shoot_btn.add_theme_font_size_override("font_size", 26)
	shoot_btn.pressed.connect(_shoot)
	box.add_child(shoot_btn)

	var rerack := Button.new()
	rerack.text = "Xếp lại"
	rerack.custom_minimum_size = Vector2(110, 64)
	rerack.add_theme_font_size_override("font_size", 20)
	rerack.pressed.connect(_rerack)
	box.add_child(rerack)


func _rerack() -> void:
	if state != State.AIM:
		return
	sim.new_rack(randi())
	_apply_samples(sim.rest_samples())
	phi = PI * 0.5
	_update_aim_line()


func _shoot() -> void:
	if state != State.AIM:
		return
	var err: String = sim.shoot(power, phi, 0.0, 0.0, 0.0)
	if err != "":
		push_warning("shot rejected: " + err)
		return
	t = 0.0
	state = State.PLAYBACK
	shot_count += 1
	aim_line.visible = false
	shoot_btn.disabled = true


func _process(delta: float) -> void:
	if hud == null:
		return
	if state == State.PLAYBACK:
		t += delta
		var dur: float = sim.duration()
		_apply_samples(sim.sample(min(t, dur)))
		if t >= dur + 0.25:
			sim.commit_shot()
			var rest := sim.rest_samples()
			if rest[7] == 4.0:   # cue ball pocketed → back to the head spot
				sim.place_cue_ball(0.0, -table_len * 0.25)
				rest = sim.rest_samples()
			_apply_samples(rest)
			state = State.AIM
			aim_line.visible = true
			shoot_btn.disabled = false
			_update_aim_line()
		if args.has("screenshot") and t > float(args.get("shot_at", "1.2")):
			_save_screenshot(args["screenshot"])
	hud.text = "Bida Sim — bước 1   |   %d fps   |   %s   |   lực %.1f m/s" % [
		Engine.get_frames_per_second(),
		"ĐANG CHẠY" if state == State.PLAYBACK else "NGẮM: kéo trên bàn",
		power,
	]


func _save_screenshot(path: String) -> void:
	args.erase("screenshot")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("screenshot saved: ", path)
	get_tree().quit()


func _apply_samples(s: PackedFloat64Array) -> void:
	for i in ball_nodes.size():
		var o := i * 8
		var n := ball_nodes[i]
		if s[o + 7] == 4.0:   # pocketed
			n.visible = false
			continue
		n.visible = true
		n.position = Vector3(s[o], s[o + 1], s[o + 2])
		n.quaternion = Quaternion(s[o + 4], s[o + 5], s[o + 6], s[o + 3]).normalized()


func _cue_pos() -> Vector2:
	var p := ball_nodes[0].position
	return Vector2(p.x, p.y)


func _update_aim_line() -> void:
	var im := aim_line.mesh as ImmediateMesh
	im.clear_surfaces()
	var c := _cue_pos()
	var dir := Vector2(cos(phi), sin(phi))
	var z := ball_r
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_add_vertex(Vector3(c.x, c.y, z))
	var e := c + dir * 2.0
	im.surface_add_vertex(Vector3(e.x, e.y, z))
	# the cue stick, behind the ball
	var b0 := c - dir * (ball_r * 1.6)
	var b1 := c - dir * (ball_r * 1.6 + 0.2 + power * 0.03)
	im.surface_add_vertex(Vector3(b0.x, b0.y, z * 1.4))
	im.surface_add_vertex(Vector3(b1.x, b1.y, z * 2.6))
	im.surface_end()


# ---- input: left-drag aims, right-drag orbits, wheel zooms
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = max(1.0, cam_dist * 0.92)
			_update_camera()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = min(6.0, cam_dist * 1.08)
			_update_camera()
		elif ev.button_index == MOUSE_BUTTON_LEFT and state == State.AIM:
			_aim_at(ev.position)
	elif ev is InputEventMouseMotion:
		if ev.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			cam_yaw -= ev.relative.x * 0.006
			cam_pitch = clamp(cam_pitch + ev.relative.y * 0.004, 0.15, 1.5)
			_update_camera()
		elif ev.button_mask & MOUSE_BUTTON_MASK_LEFT and state == State.AIM:
			_aim_at(ev.position)
	elif ev is InputEventKey and ev.pressed and ev.keycode == KEY_SPACE:
		_shoot()


func _aim_at(screen: Vector2) -> void:
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	var plane := Plane(Vector3.UP, ball_r)   # world: the ball-centre plane
	var hit = plane.intersects_ray(from, dir)
	if hit == null:
		return
	var k := kroot.to_local(hit)
	var c := _cue_pos()
	if Vector2(k.x, k.y).distance_to(c) < ball_r * 1.5:
		return
	phi = atan2(k.y - c.y, k.x - c.x)
	_update_aim_line()


func _update_camera() -> void:
	# orbit around the table centre; yaw 0 = looking from the head end
	var target := Vector3(0, 0, 0)
	var off := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * cam_dist
	cam.position = target + off
	cam.look_at(target, Vector3.UP)
