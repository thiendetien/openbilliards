# Copyright (c) 2026 Bida Sim fork authors.
#
# aim_dial.gd — touch screens: a ribbed wheel under the table for fine aiming.
class_name AimDial
extends Control

signal turned(pixels: float)

const RIB := 13.0

var _drag := false
var _at := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(360, 58)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_drag = ev.pressed
		queue_redraw()
		accept_event()
	elif ev is InputEventMouseMotion and _drag:
		_at += ev.relative.x
		turned.emit(ev.relative.x)
		queue_redraw()
		accept_event()


func _draw() -> void:
	draw_style_box(UiKit.plate(), Rect2(Vector2.ZERO, size))
	var half := size.x * 0.5 - 12.0
	# ribs on a cylinder: they crowd and fade towards the ends
	for i in range(-24, 25):
		var a := (i * RIB + fposmod(_at, RIB)) / half
		if absf(a) < PI * 0.5:
			var x := size.x * 0.5 + sin(a) * half
			draw_line(Vector2(x, 14), Vector2(x, size.y - 14), Color(UiKit.DIM, cos(a) * 0.9), 2.0)
	draw_line(Vector2(size.x * 0.5, 8), Vector2(size.x * 0.5, size.y - 8), UiKit.GOLD if _drag else UiKit.IVORY, 3.0)
