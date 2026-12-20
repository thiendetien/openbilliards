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

const BALL_COLORS := {
	0: Color(0.96, 0.95, 0.90), 1: Color(0.98, 0.78, 0.05), 2: Color(0.05, 0.20, 0.75),
	3: Color(0.85, 0.08, 0.06), 4: Color(0.35, 0.10, 0.55), 5: Color(0.98, 0.45, 0.05),
	6: Color(0.03, 0.45, 0.18), 7: Color(0.45, 0.06, 0.05), 8: Color(0.03, 0.03, 0.03),
	9: Color(0.98, 0.78, 0.05),
}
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
var cam_pitch := 1.12
var cam_dist := 3.5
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

	sim = PoolSim.new()
	sim.new_rack(int(args.get("seed", "1")))
	ball_r = sim.ball_radius()
	ball_ids = sim.ball_ids()

	kroot = Node3D.new()
	kroot.rotation = Vector3(-PI * 0.5, 0, 0)
	add_child(kroot)

	var table: Dictionary = JSON.parse_string(sim.table_json())
	table_len = table["length"]
	TableBuilder.build(kroot, table)
	_build_balls()
	_build_aim_line()
	_build_env()
	_build_hud()
	_apply_samples(sim.rest_samples())
	_update_aim_line()

	if args.has("autoshoot") or args.has("screenshot"):
		power = 8.0
		phi = PI * 0.5
		_shoot()


func _build_env() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.025)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.55, 0.6)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)

	var lamp := DirectionalLight3D.new()
	lamp.rotation = Vector3(-PI * 0.5 + 0.12, 0.3, 0)
	lamp.light_energy = 1.0
	lamp.shadow_enabled = true
	lamp.directional_shadow_max_distance = 6.0
	add_child(lamp)

	cam = Camera3D.new()
	cam.fov = 45
	add_child(cam)
	_update_camera()


func _build_balls() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = ball_r
	mesh.height = ball_r * 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	var dot_mesh := SphereMesh.new()   # a small spot so spin is visible
	dot_mesh.radius = ball_r * 0.28
	dot_mesh.height = ball_r * 0.56
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.97, 0.96, 0.92)
	white.roughness = 0.15
	for id in ball_ids:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = BALL_COLORS.get(id, Color.WHITE)
		m.roughness = 0.12
		m.metallic_specular = 0.6
		n.material_override = m
		for s in [-1.0, 1.0]:
			var dot := MeshInstance3D.new()
			dot.mesh = dot_mesh
			dot.material_override = (white if id != 0 else _red_mat())
			dot.position = Vector3(0, 0, s * ball_r * 0.82)
			n.add_child(dot)
		if id == 9:   # stripe ball: a white band
			var band := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = ball_r * 1.003
			cyl.bottom_radius = ball_r * 1.003
			cyl.height = ball_r * 0.9
			band.mesh = cyl
			band.material_override = white
			n.add_child(band)
			n.material_override = white
			var bm := StandardMaterial3D.new()
			bm.albedo_color = BALL_COLORS[9]
			bm.roughness = 0.12
			band.material_override = bm
		kroot.add_child(n)
		ball_nodes.append(n)


func _red_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.1, 0.1)
	return m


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
