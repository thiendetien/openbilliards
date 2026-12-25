# Copyright (c) 2026 Bida Sim fork authors.
#
# intro.gd — before the first rack of a match the camera comes down from the stands,
# passes the lamp and settles behind the table. Any tap, click or key ends it.
class_name Intro
extends CanvasLayer

signal over

const LONG := 5.2
const BARS := 0.085               # height of the black bars, of the picture's

# where the eye is and what it looks at (world, from the middle of the cloth); z of the
# first ones is times `far`, how deep the open end of the hall is
const EYES := [Vector3(4.3, 1.95, 1.0), Vector3(3.3, 1.45, 0.66), Vector3(1.9, 0.98, 0.41), Vector3(0.55, 0.66, 0.30), Vector3(0.0, 0.52, 0.262)]
const LOOKS := [Vector3(-0.9, 1.05, -1.2), Vector3(-0.6, 0.70, -0.9), Vector3(-0.35, 0.28, -0.4), Vector3(-0.1, 0.05, -0.2), Vector3(0.0, 0.0, -0.1)]
const LENSES := [40.0, 43.0, 46.0, 44.0, 42.0]

var _at := -1.0
var _far := 9.4
var _plate: PanelContainer
var _small: Label
var _big: Label
var _bars: Array[ColorRect] = []


func _ready() -> void:
	layer = 5
	visible = false
	for i in 2:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.anchor_right = 1.0
		add_child(b)
		_bars.append(b)
	_plate = PanelContainer.new()
	_plate.theme = UiKit.theme()
	_plate.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.PANEL, 0.86), 3, Color.TRANSPARENT, 18))
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UiKit.vbox(0)
	_small = UiKit.label("", 20, UiKit.GOLD, UiKit.HEAD)
	_big = UiKit.label("", 34, UiKit.IVORY, UiKit.TITLE)
	v.add_child(_small)
	v.add_child(_big)
	_plate.add_child(v)
	add_child(_plate)
	set_process_input(false)


func play(small: String, big: String, far: float) -> void:
	_at = 0.0
	_far = far
	_small.text = small
	_big.text = big
	visible = true
	set_process_input(true)
	advance(0.0)


func playing() -> bool:
	return _at >= 0.0


func stop() -> void:
	_at = -1.0
	visible = false
	set_process_input(false)


func advance(delta: float) -> void:
	_at += minf(delta, 0.05)       # a hitch while things load must not jump the camera
	if _at >= LONG:
		stop()
		over.emit()
		return
	var size := get_viewport().get_visible_rect().size
	var inset := UiKit.safe_inset()
	var shut := 1.0 - smoothstep(LONG - 0.7, LONG, _at)
	for i in 2:
		var h := size.y * BARS * shut
		_bars[i].position = Vector2(0, 0 if i == 0 else size.y - h)
		_bars[i].size = Vector2(size.x, h)
	var slide := smoothstep(0.5, 1.1, _at) * (1.0 - smoothstep(LONG - 1.2, LONG - 0.7, _at))
	_plate.modulate.a = slide
	_plate.position = Vector2(maxf(inset.x, 0.0) + 40.0 - 40.0 * (1.0 - slide), size.y * (1.0 - BARS) - _plate.size.y - 28.0)


func view() -> Transform3D:
	var eye := _along(EYES)
	eye.z *= _far
	return Transform3D.IDENTITY.translated(eye).looking_at(_along(LOOKS), Vector3.UP)


func lens() -> float:
	var u := _way() * (LENSES.size() - 1)
	var i := mini(int(u), LENSES.size() - 2)
	return lerpf(LENSES[i], LENSES[i + 1], u - i)


## Slow to start and to stop.
func _way() -> float:
	var x := clampf(_at / LONG, 0.0, 1.0)
	return lerpf(x, x * x * (3.0 - 2.0 * x), 0.8)


func _along(points: Array) -> Vector3:
	var last := points.size() - 1
	var u := _way() * last
	var i := mini(int(u), last - 1)
	return (points[i] as Vector3).cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], u - i)


func _input(ev: InputEvent) -> void:
	get_viewport().set_input_as_handled()     # nothing reaches the table meanwhile
	if (ev is InputEventScreenTouch or ev is InputEventMouseButton or ev is InputEventKey) and ev.is_pressed() and not ev.is_echo():
		stop()
		over.emit()
