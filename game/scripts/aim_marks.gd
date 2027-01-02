# Copyright (c) 2026 Bida Sim fork authors.
#
# aim_marks.gd — what practice may show and a match never does: the dead spot, a small
# sticker where the ball has to be hit to drop, and a laser line that cuts the same ball
# in two, straight at the pocket. The spot comes from the kernel
# (dead_spot.rs). Yellow instead of red: another ball is in the way, but there it is.
class_name AimMarks
extends Node3D

const RED := Color(1.0, 0.07, 0.05)
const BLOCKED := Color(1.0, 0.62, 0.05)
const SPOT := 0.0021           # radius of the sticker with its rim [m]
const SPOT_SEEN := 0.0028      # but never less than this share of the picture's height
const LASER := 0.00035         # half the width of the line [m]
const LASER_SEEN := 0.0010
const SETTLE := 0.12           # the kernel is asked once the aim has been this long on one ball [s]

var spot_on := false
var laser_on := false
var main: Node3D
var _line := MeshInstance3D.new()
var _dot := MeshInstance3D.new()
var _ring := MeshInstance3D.new()
var _pockets: Array = []
var _pocket := -1              # the one tapped, till the balls move; -1: the easiest
var _ball := -1
var _table := 0
var _asked := 0
var _since := 0.0
var _known := true
var _found := PackedFloat64Array()     # from the ball to the cue ball as they touch, the pocket, 1: something in the way


func _init(p_main: Node3D) -> void:
	main = p_main


func _ready() -> void:
	for m: MeshInstance3D in [_line, _dot, _ring]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
	_pockets = JSON.parse_string(main.sim.table_json())["pockets"]
	_line.mesh = _hoop(main.ball_r + 0.0003)
	_line.material_override = _paint(0)
	var sticker := QuadMesh.new()
	sticker.size = Vector2(2.0, 2.0)
	_dot.mesh = sticker
	_dot.material_override = _paint(1)
	_ring.mesh = sticker
	_ring.material_override = _paint(2)
	_ring.material_override.render_priority = 1


func _paint(what: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/aim_marks.gdshader")
	m.set_shader_parameter("what", what)
	m.set_shader_parameter("red", RED)
	return m


## A band once round the ball, upright; the shader gives it its width.
func _hoop(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in 65:
		var a := k * TAU / 64.0
		for side: float in [-1.0, 1.0]:
			st.set_uv(Vector2(side, 0.0))
			st.add_vertex(Vector3(cos(a) * r, side * 0.001, sin(a) * r))
	return st.commit()


## Whatever is under "Luyện tập" in the menu, a game alone too; never a match.
func allowed() -> bool:
	return main.flow == null or main.flow.solo


func flip(what: String) -> void:
	if not allowed():
		return
	GameSettings.write("practice/" + what, not GameSettings.read("practice/" + what))
	refresh()
	var title: String = {"spot": Lang.t("Điểm chết"), "laser": Lang.t("Tia laser")}[what]
	if spot_on if what == "spot" else laser_on:
		if main._racked:
			main._flash(Lang.t("%s: bật. %s") % [title, why()], 5.0)
		else:
			main._flash(Lang.t("%s: bật. %s để đổi lỗ") % [title, Lang.t("Chạm vào lỗ") if main.touch_ui else Lang.t("Bấm N")], 4.0)
	else:
		main._flash(title + Lang.t(": tắt"))


func refresh() -> void:
	spot_on = GameSettings.read("practice/spot")
	laser_on = GameSettings.read("practice/laser")


## Why there is nothing to see although it is switched on; "" when there is, or it is off.
func why() -> String:
	if not (allowed() and (spot_on or laser_on)) or main.state != main.State.AIM:
		return ""
	if not main.sim.has_method("dead_spot"):     # scripts of today with a kernel of yesterday
		return Lang.t("Lõi game là bản cũ: chạy lại build-native.sh rồi xuất lại")
	if main._racked:
		return Lang.t("Phá bi hoặc tự xếp bi đã, bi tản ra mới có điểm chết")
	if _ball < 0:
		return Lang.t("Chĩa cơ về phía một viên bi")
	if _known and _found.is_empty():
		return Lang.t("Bi %d cắt quá mỏng, không vào lỗ%s được") % [main.ball_ids[_ball], Lang.t(" đó") if _pocket >= 0 else Lang.t(" nào")]
	if _known and _found.size() > 3 and _found[3] > 0.0:
		return Lang.t("Màu vàng: có bi khác cản đường của bi %d") % main.ball_ids[_ball]
	return ""


## A tap near a pocket: that is the one meant. True when it was used.
func tap(at: Vector2) -> bool:
	if not ((spot_on or laser_on) and allowed()):
		return false
	var best := 90.0
	var k := -1
	for i in _pockets.size():
		var p := _mouth(i)
		if not main.cam.is_position_behind(p) and main.cam.unproject_position(p).distance_to(at) < best:
			best = main.cam.unproject_position(p).distance_to(at)
			k = i
	if k < 0:
		return false
	_pocket = k
	return true


## The keyboard goes round the pockets, and back to the easiest.
func next_pocket() -> void:
	if (spot_on or laser_on) and allowed():
		_pocket = _pocket + 1 if _pocket < _pockets.size() - 1 else -1
		if _pocket < 0:
			main._flash(Lang.t("Lỗ dễ nhất"))


func _mouth(k: int) -> Vector3:
	var c: Dictionary = _pockets[k]["center"]
	return main.kroot.to_global(Vector3(c["x"], c["y"], 0.02))


## Nothing of it: in a film they would stand where the last aim of a practice left them.
func clear() -> void:
	for m: MeshInstance3D in [_line, _dot, _ring]:
		m.visible = false


## To have them drawn once before they are needed; clear() or advance() puts that right.
func show_all() -> void:
	for m: MeshInstance3D in [_line, _dot, _ring]:
		m.visible = true


func advance(delta: float) -> void:
	var on: bool = allowed() and main.state == main.State.AIM and not main.ball_nodes.is_empty()
	clear()
	if not (on and (spot_on or laser_on)) or main._racked or not main.sim.has_method("dead_spot"):
		return
	var s: PackedFloat64Array = main.sim.rest_samples()
	if hash(s) != _table:      # the balls lie differently: a new shot
		_table = hash(s)
		_pocket = -1
	_ball = _aimed_at(s)
	if _ball < 0:
		return
	# (near a rail the cue rises by itself for a tip that was put there, a little more or less
	# with every move of the aim: asking again each time, the marks would never stand still)
	var raised: float = maxf(main.elev_deg, snappedf(main.min_elev, 5.0)) if main.tip_set() else main.elev_deg
	var ask := hash([_table, _ball, _pocket, main.spin_a, main.spin_b, raised, main.cue_id])
	if ask != _asked:
		_asked = ask
		_since = 0.0
		_known = false
		_found = PackedFloat64Array()
	_since += delta
	if not _known and _since > SETTLE:
		_known = true
		_found = main.sim.dead_spot(main.ball_ids[_ball], _pocket, main.spin_a, main.tip_b if main.tip_set() else main.spin_b, main._theta_deg() if main.tip_set() else main.elev_deg)
	if _found.is_empty():
		return
	var color := BLOCKED if _found.size() > 3 and _found[3] > 0.0 else RED
	for m: MeshInstance3D in [_line, _dot, _ring]:
		m.material_override.set_shader_parameter("red", color)
	var p: Dictionary = _pockets[int(_found[2])]
	var ball: Vector3 = main.ball_nodes[_ball].position
	_line.visible = laser_on
	_line.position = ball
	_line.rotation.z = (Vector2(p["center"]["x"], p["center"]["y"]) - Vector2(ball.x, ball.y)).angle()
	_line.material_override.set_shader_parameter("half_width", maxf(LASER, LASER_SEEN * _tall(_line)))
	# (a hair beside that line: the cue ball drags the other a little along as it cuts it)
	var way := Vector3(_found[0], _found[1], 0.0).normalized()
	_dot.position = ball + way * (main.ball_r + 0.0005)
	_dot.visible = spot_on
	_dot.basis = Basis(Vector3(-way.y, way.x, 0.0), Vector3(0, 0, 1), way).scaled_local(Vector3.ONE * clampf(SPOT_SEEN * _tall(_dot), SPOT, 0.006))
	_ring.position = Vector3(p["center"]["x"], p["center"]["y"], 0.047)
	_ring.basis = Basis.from_scale(Vector3.ONE * (float(p["radius"]) + 0.012))
	_ring.visible = true
	main.helped = true


## How much of the world the picture shows from top to bottom, as far off as `n` [m].
func _tall(n: Node3D) -> float:
	return 2.0 * main.cam.global_position.distance_to(n.global_position) * tan(deg_to_rad(main.cam.fov) * 0.5)


## Index of the ball the cue points at: the first one the cue ball would run into, else the one
## least beside the aim. (A ball next to the cue ball that it only just clears is not meant.)
func _aimed_at(s: PackedFloat64Array) -> int:
	var from := Vector2(s[0], s[1])
	var way := Vector2.from_angle(main.phi)
	var hit := -1
	var hit_at := INF
	var by := -1
	var by_at := 0.5           # [rad]
	for i in range(1, main.ball_ids.size()):
		if s[i * 8 + 7] == 4.0:
			continue
		var to := Vector2(s[i * 8], s[i * 8 + 1]) - from
		var along := to.dot(way)
		if along <= 0.0:
			continue
		if absf(to.cross(way)) < 2.0 * main.ball_r and along < hit_at:
			hit = i
			hit_at = along
		if absf(way.angle_to(to)) < by_at:
			by = i
			by_at = absf(way.angle_to(to))
	return hit if hit >= 0 else by
