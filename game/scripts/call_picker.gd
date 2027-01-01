# Copyright (c) 2026 Bida Sim fork authors.
#
# call_picker.gd — "Gọi lỗ": tap the pocket (10-ball and 3-6-9: the ball first, if it is not the lowest) that
# the coming shot is meant for. Only for banks, combinations and the like: a ball that goes
# straight in needs no call (PoolSim.obvious_pocket). It tells the referee and shows no way there.
# With a mouse it is one movement: hold the middle button (or K), which shows the table from above,
# move towards the pocket, let go. After a mere tap it stays open until a click.
class_name CallPicker
extends Control

const POCKET := 30.0     # how large the rings are, and how near a tap has to be [px]
const BALL := 24.0
const REACH := 64.0

var main: Node3D
var _ball := 0
var _pockets: Array = []
var _was_aim_view := true
var _swept := Vector2.ZERO       # the mouse since it opened, from the middle of the table [px]
var _meant := -1                 # the pocket it has gone towards
const ENOUGH := 45.0             # that far, or it has not been moved
const QUICK := 1.6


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
	elif main.state != main.State.AIM or main._stroking or flow == null or not flow.may_call():
		return
	elif not flow.called.is_empty():
		flow.called = {}
		main.ui.announce(Lang.t("Bỏ gọi lỗ"))
	else:
		_ball = flow.callable_balls()[0]
		_pockets = JSON.parse_string(main.sim.table_json())["pockets"]
		_swept = Vector2.ZERO
		_meant = -1
		_was_aim_view = main.aim_view
		if main.touch_ui:
			main._set_aim_view(false)
		else:
			main.lie_across()
			main._capture_mouse()
		visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	if main.touch_ui:
		main._set_aim_view(_was_aim_view)


## Open, with a mouse.
func sweeping() -> bool:
	return visible and not main.touch_ui


func sweep(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var half := Vector2.ZERO
		for k in _pockets.size():
			half = half.max(_lies(k).abs())
		_swept = (_swept + main.hand_of(ev) * QUICK).clamp(-half, half)
		_meant = -1
		if _swept.length() > ENOUGH:
			for k in _pockets.size():
				if _meant < 0 or _lies(k).distance_to(_swept) < _lies(_meant).distance_to(_swept):
					_meant = k
	elif ev is InputEventMouseButton:
		if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if ev.pressed:
				var all := _balls()
				_ball = all[posmod(all.find(_ball) + (1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), all.size())]
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			if ev.pressed:
				close()
		else:
			_let_go(ev.pressed, ev.button_index == MOUSE_BUTTON_LEFT)
	elif ev is InputEventKey and not ev.echo:
		if ev.keycode == KEY_K:
			_let_go(ev.pressed, false)
		elif ev.keycode == KEY_ESCAPE and ev.pressed:
			close()


## The button that opened it is let go: that calls, if the mouse has been anywhere. Pressed again,
## or a click: calls too, and without a pocket it closes.
func _let_go(pressed: bool, click: bool) -> void:
	if click and not pressed:
		return
	if _meant >= 0:
		_call(_meant)
	elif pressed and not click:
		close()


func _call(pocket: int) -> void:
	main.flow.called = {"ball": _ball, "pocket": pocket}
	main.ui.announce(Lang.t("Gọi bi %d") % _ball, Lang.t("Vào đúng lỗ vừa chọn mới tính"))
	close()


## Where a pocket is from the middle of the table, as seen from above [px, about]: also while the
## camera is still on its way up there.
func _lies(k: int) -> Vector2:
	var c: Dictionary = _pockets[k]["center"]
	var at: Vector3 = main.kroot.global_basis * Vector3(c["x"], c["y"], 0.0)
	var up := -Vector3(sin(main._top_yaw), 0, cos(main._top_yaw))
	return Vector2(at.dot(Vector3.DOWN.cross(up)), -at.dot(up)) * 400.0


func _middle() -> Vector2:
	return main.cam.unproject_position(main.kroot.global_position)


func hint() -> String:
	if sweeping():
		return Lang.t("Đưa chuột về phía lỗ rồi thả ra") + (Lang.t("\nLăn chuột: đổi bi") if _balls().size() > 1 else "") + Lang.t("\nChuột phải: thôi")
	return Lang.t("Chạm bi, rồi chạm lỗ định đánh vào") if main.flow.game != "eight" else Lang.t("Chạm lỗ định đánh bi 8 vào")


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
	return main.flow.callable_balls()


func _draw() -> void:
	if main.flow == null or (sweeping() and main.cam.global_basis.z.y < 0.8):      # not up there yet
		return
	for k in _pockets.size():
		draw_circle(_pocket_at(k), POCKET, Color(UiKit.GOLD, 0.8 if k == _meant else 0.22), true, -1, true)
		draw_arc(_pocket_at(k), POCKET, 0, TAU, 40, UiKit.GOLD, 3.0, true)
	if sweeping() and _meant < 0:
		draw_circle(_middle() + _swept, 7.0, UiKit.IVORY, true, -1, true)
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
		_call(pocket)
	elif ball > 0:
		_ball = ball
