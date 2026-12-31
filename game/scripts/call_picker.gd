# Copyright (c) 2026 Bida Sim fork authors.
#
# call_picker.gd — "Gọi lỗ": tap the pocket (10-ball: the ball first, if it is not the lowest) that
# the coming shot is meant for. Only for banks, combinations and the like: a ball that goes
# straight in needs no call (PoolSim.obvious_pocket). It tells the referee and shows no way there.
class_name CallPicker
extends Control

const POCKET := 30.0     # how large the rings are, and how near a tap has to be [px]
const BALL := 24.0
const REACH := 64.0

var main: Node3D
var _ball := 0
var _pockets: Array = []
var _was_aim_view := true


func _init(p_main: Node3D) -> void:
	main = p_main
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	visible = false


## The button: open, or take back what was called.
func toggle() -> void:
	var flow: MatchFlow = main.flow
	if visible:
		close()
	elif main.state != main.State.AIM or flow == null or not flow.may_call():
		return
	elif not flow.called.is_empty():
		flow.called = {}
		main.ui.announce(Lang.t("Bỏ gọi lỗ"))
	else:
		_ball = flow.on_ball() if flow.on_ball() > 0 else 8
		_pockets = JSON.parse_string(main.sim.table_json())["pockets"]
		_was_aim_view = main.aim_view
		main._set_aim_view(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	main._set_aim_view(_was_aim_view)
	main._capture_mouse()


func hint() -> String:
	return Lang.t("Chạm bi, rồi chạm lỗ định đánh vào") if main.flow.game == "ten" else Lang.t("Chạm lỗ định đánh bi 8 vào")


func _process(_delta: float) -> void:
	if not visible:
		return
	if main.state != main.State.AIM or main.flow == null or not main.flow.may_call():
		close()
	queue_redraw()


func _pocket_at(k: int) -> Vector2:
	var c: Dictionary = _pockets[k]["center"]
	return main.cam.unproject_position(main.kroot.to_global(Vector3(c["x"], c["y"], 0.0)))


func _ball_at(id: int) -> Vector2:
	return main.cam.unproject_position(main.ball_nodes[main.ball_ids.find(id)].global_position)


func _balls() -> Array:
	return main.flow.on_table().map(func(b): return int(b)) if main.flow.game == "ten" else [8]


func _draw() -> void:
	if main.flow == null:
		return
	for k in _pockets.size():
		draw_circle(_pocket_at(k), POCKET, Color(UiKit.GOLD, 0.22), true, -1, true)
		draw_arc(_pocket_at(k), POCKET, 0, TAU, 40, UiKit.GOLD, 3.0, true)
	for id: int in _balls():
		draw_arc(_ball_at(id), BALL, 0, TAU, 40, UiKit.GOLD if id == _ball else Color(UiKit.IVORY, 0.4), 4.0 if id == _ball else 1.5, true)


func _gui_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	var best := REACH
	var pocket := -1
	var ball := 0
	for k in _pockets.size():
		if _pocket_at(k).distance_to(ev.position) < best:
			best = _pocket_at(k).distance_to(ev.position)
			pocket = k
	for id: int in _balls():
		if _ball_at(id).distance_to(ev.position) < best:
			best = _ball_at(id).distance_to(ev.position)
			pocket = -1
			ball = id
	if pocket >= 0:
		main.flow.called = {"ball": _ball, "pocket": pocket}
		main.ui.announce(Lang.t("Gọi bi %d") % _ball, Lang.t("Vào đúng lỗ vừa chọn mới tính"))
		close()
	elif ball > 0:
		_ball = ball
