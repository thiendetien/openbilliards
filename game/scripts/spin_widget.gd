# Copyright (c) 2026 Bida Sim fork authors.
#
# spin_widget.gd — the cue-ball face: drag the chalk mark to set the tip offset
# (a = right english, b = follow, units of R). The face is all the tip can
# use: at its red edge the cue would miscue, so there the spin is at its most.
# Double-click / double-tap centres it. The grey part is what a rail or a ball under
# the cue keeps the tip from.
class_name SpinWidget
extends Control

signal changed(a: float, b: float)

const MISCUE_R := 0.62          # commanded offset cap (R), inside the kernel's ≈0.686
const DOT := 10.0               # the mark [px]
var a := 0.0
var b := 0.0
var _tip := 0.0                 # height the tip is really at
var _floor := -1.0              # lowest it can be, -1: anywhere
var _drag := false


func _ready() -> void:
	custom_minimum_size = Vector2(150, 150)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_spin(na: float, nb: float) -> void:
	var v := Vector2(na, nb)
	if v.length() > MISCUE_R:
		v = v.normalized() * MISCUE_R
	a = v.x
	b = v.y
	_tip = b
	queue_redraw()
	changed.emit(a, b)


func show_tip(tip: float, lowest: float) -> void:
	if tip != _tip or lowest != _floor:
		_tip = tip
		_floor = lowest
		queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.double_click:
			set_spin(0, 0)
			_drag = false
		else:
			_drag = ev.pressed
			if _drag:
				_set_from(ev.position)
		accept_event()
	elif ev is InputEventMouseMotion and _drag:
		_set_from(ev.position)
		accept_event()


func _radius() -> float:
	return minf(size.x, size.y) * 0.5 - 4.0


## Pixels to one R of tip offset: the mark touches the edge at the miscue limit.
func _scale() -> float:
	return (_radius() - DOT) / MISCUE_R


func _set_from(p: Vector2) -> void:
	var v := (p - size * 0.5) / _scale()
	set_spin(v.x, -v.y)   # screen y down → follow up


func _draw() -> void:
	var c := size * 0.5
	var r := _radius()
	var k := _scale()
	draw_circle(c, r + 4, UiKit.PANEL, true, -1, true)
	draw_circle(c, r, UiKit.IVORY, true, -1, true)
	if _floor > -1.0:
		var from := asin(-_floor * k / r)   # screen angles: y down
		var cap := PackedVector2Array()
		for i in 33:
			cap.append(c + Vector2.from_angle(lerpf(from, PI - from, i / 32.0)) * r)
		draw_colored_polygon(cap, Color(UiKit.PANEL, 0.5))
	for part in [1.0 / 3.0, 2.0 / 3.0]:
		draw_arc(c, k * MISCUE_R * part, 0, TAU, 64, Color(UiKit.PANEL, 0.22), 1.0, true)
	var full := Vector2(a, _tip).length() > MISCUE_R * 0.985
	draw_arc(c, r - 1.0, 0, TAU, 96, Color(UiKit.RED, 1.0 if full else 0.55), 4.0 if full else 2.0, true)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(UiKit.PANEL, 0.22), 1.0)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(UiKit.PANEL, 0.22), 1.0)
	var dot := c + Vector2(a, -_tip) * k
	draw_circle(dot, DOT, Color("1f62a8"), true, -1, true)
	draw_circle(dot, 6.5, Color("4a90d0"), true, -1, true)
