# Copyright (c) 2026 Bida Sim fork authors.
#
# layout_editor.gd — free practice: drag any ball anywhere, drag it off the table
# to take it away, tap it in the tray to bring it back.
class_name LayoutEditor
extends PanelContainer

signal done

const OFF_TABLE := 0.09   # this far past the cushion a ball is let go off the table [m]

var main: Node3D
var _held := -1           # index into main.ball_nodes
var _out := false
var _tray: HBoxContainer


class TrayBall extends Control:
	signal picked
	var id := 1

	func _init(p_id: int) -> void:
		id = p_id
		custom_minimum_size = Vector2(52, 52)

	func _draw() -> void:
		Scoreboard.draw_ball(self, get_theme_default_font(), size * 0.5, 21.0, id)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			picked.emit()


func _init(p_main: Node3D) -> void:
	main = p_main
	theme = UiKit.theme()
	add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14, Color(1, 1, 1, 0.08), 18))
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -14
	var h := UiKit.hbox(14)
	add_child(h)
	_tray = UiKit.hbox(4)
	h.add_child(_tray)
	h.add_child(UiKit.button("Bỏ hết", _clear, 100, 52))
	var ok := UiKit.primary("Xong", func(): done.emit(), 110)
	ok.custom_minimum_size.y = 52
	h.add_child(ok)
	visible = false


func open() -> void:
	visible = true
	_held = -1
	_refresh()


func _refresh() -> void:
	for c in _tray.get_children():
		_tray.remove_child(c)
		c.queue_free()
	var s: PackedFloat64Array = main.sim.rest_samples()
	main._apply_samples(s)
	for i in main.ball_ids.size():
		if s[i * 8 + 7] == 4.0:
			var b := TrayBall.new(main.ball_ids[i])
			b.picked.connect(func():
				main.sim.spot_ball(b.id)
				_refresh())
			_tray.add_child(b)
	if _tray.get_child_count() == 0:
		_tray.add_child(UiKit.label("Kéo bi để xếp, kéo ra ngoài bàn để bỏ", 18, UiKit.DIM))


func _clear() -> void:
	for id in main.ball_ids:
		if id > 0:
			main.sim.remove_ball(id)
	_refresh()


## Pointer input on the table while editing.
func input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_pick(main._on_cloth(ev.position))
		elif _held >= 0:
			if _out:
				main.sim.remove_ball(main.ball_ids[_held])
			_held = -1
			_out = false
			_refresh()
	elif ev is InputEventMouseMotion and _held >= 0:
		_drag(main._on_cloth(ev.position))


func _pick(p: Vector2) -> void:
	_held = -1
	if p == Vector2.INF:
		return
	var near: float = main.ball_r * (3.0 if main.touch_ui else 1.7)
	for i in main.ball_nodes.size():
		var n: Node3D = main.ball_nodes[i]
		var d := Vector2(n.position.x, n.position.y).distance_to(p)
		if n.visible and d < near:
			near = d
			_held = i


func _drag(p: Vector2) -> void:
	if p == Vector2.INF:
		return
	var id: int = main.ball_ids[_held]
	var lim: Vector2 = Vector2(main.table_len * 0.25, main.table_len * 0.5) - Vector2.ONE * (main.ball_r + 0.0005)
	var q := p.clamp(-lim, lim)
	_out = id > 0 and p.distance_to(q) > OFF_TABLE
	if main.sim.spot_free(id, q.x, q.y):
		main.sim.place_ball(id, q.x, q.y)
	main._apply_samples(main.sim.rest_samples())
	if _out:
		main.ball_nodes[_held].visible = false
		main.ball_shadows[_held].visible = false
