# Copyright (c) 2027 Bida Sim fork authors.
#
# captcha.gd — five letters and digits on five balls, lying crooked and crossed by lines, to be
# typed before something that cannot be undone. It is there so that nobody does it by mistake;
# what the server allows does not depend on it.
class_name Captcha
extends Control

const LETTERS := "abcdefhkmnprstuvwxy34678"      # none that look like another
const LONG := 5
const COLORS := ["e3b21c", "2456b8", "c62f2b", "5b3590", "df6f1e", "1e7a4a", "7d2230"]

var code := ""
var _looks := []                   # of each ball: [colour, how far up, how it lies]
var _lines := []                   # [colour, points]


func _init() -> void:
	custom_minimum_size = Vector2(420, 120)
	resized.connect(anew)
	anew()


## Another one.
func anew() -> void:
	code = ""
	_looks.clear()
	_lines.clear()
	var colors := COLORS.duplicate()
	colors.shuffle()
	for i in LONG:
		code += LETTERS[randi() % LETTERS.length()]
		_looks.append([Color(colors[i]), randf_range(-12.0, 12.0), randf_range(-0.5, 0.5)])
	var wide := maxf(size.x, custom_minimum_size.x)
	for i in 4:
		var line := PackedVector2Array()
		var y := randf_range(30.0, 90.0)
		var turn := randf() * TAU
		for k in 41:
			line.append(Vector2(wide * k / 40.0, y + sin(turn + k * 0.17) * 20.0))
		_lines.append([Color(UiKit.IVORY if i % 2 else Color.BLACK, 0.55), line])
	queue_redraw()


func solved(typed: String) -> bool:
	return typed == code


func _draw() -> void:
	draw_style_box(Slant.Box.new(Color(0, 0, 0, 0.45)).flat(), Rect2(Vector2.ZERO, size))
	var step := size.x / LONG
	for i in LONG:
		draw_set_transform(Vector2(step * (i + 0.5), size.y * 0.5 + _looks[i][1]), _looks[i][2])
		draw_circle(Vector2.ZERO, 38.0, _looks[i][0], true, -1.0, true)
		draw_circle(Vector2.ZERO, 25.0, UiKit.IVORY, true, -1.0, true)
		draw_string(UiKit.HEAD, Vector2(-30, 13), code[i], HORIZONTAL_ALIGNMENT_CENTER, 60, 38, Color("15181a"))
	draw_set_transform(Vector2.ZERO)
	for l in _lines:
		draw_polyline(l[1], l[0], 2.0, true)
